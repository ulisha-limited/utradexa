import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../models/buying_request.dart';
import '../../models/conversation.dart';
import '../../models/plan.dart';
import '../../models/product.dart';
import '../../models/quote.dart';
import '../../models/supplier.dart';
import '../../models/usage.dart';
import '../../models/user_profile.dart';
import 'trade_repository.dart';

/// [TradeRepository] backed by Cloud Firestore and Firebase Storage.
///
/// Collections (field names are snake_case, matching the models' JSON):
///   users/{uid}                  private profile (owner only)
///   suppliers/{uid}              public company profile
///   products/{id}                listings (public when is_active)
///   rfqs/{id}                    buying requests (public when open)
///   quotes/{rfqId_supplierId}    visible to that buyer and supplier
///   conversations/{uidA_uidB}    + /messages/{id}, participants only
///
/// Queries use equality filters only and sort on the client, so no composite
/// indexes are required.
class FirestoreTradeRepository implements TradeRepository {
  FirestoreTradeRepository({FirebaseFirestore? db, FirebaseStorage? storage})
    : _db = db ?? FirebaseFirestore.instance,
      _storageOverride = storage;

  final FirebaseFirestore _db;
  final FirebaseStorage? _storageOverride;

  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _suppliers =>
      _db.collection('suppliers');
  CollectionReference<Map<String, dynamic>> get _products =>
      _db.collection('products');
  CollectionReference<Map<String, dynamic>> get _rfqs => _db.collection('rfqs');
  CollectionReference<Map<String, dynamic>> get _quotes =>
      _db.collection('quotes');
  CollectionReference<Map<String, dynamic>> get _conversations =>
      _db.collection('conversations');

  // Profiles ----------------------------------------------------------------

  @override
  Stream<UserProfile?> watchProfile(String uid) => _users
      .doc(uid)
      .snapshots()
      .map(
        (doc) =>
            doc.exists ? UserProfile.fromJson(uid, _plain(doc.data()!)) : null,
      )
      .handleError(_rethrow);

  @override
  Future<void> saveProfile(UserProfile profile) => _guard(() async {
    final ref = _users.doc(profile.uid);
    final exists = (await ref.get()).exists;
    await ref.set({
      ...profile.toJson(),
      'updated_at': FieldValue.serverTimestamp(),
      if (!exists) 'created_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  });

  // Suppliers ---------------------------------------------------------------

  @override
  Stream<Supplier?> watchSupplier(String id) => _suppliers
      .doc(id)
      .snapshots()
      .map(
        (doc) => doc.exists
            ? Supplier.fromJson({..._plain(doc.data()!), 'id': doc.id})
            : null,
      )
      .handleError(_rethrow);

  @override
  Future<List<Supplier>> fetchSuppliers() => _guard(() async {
    final snap = await _suppliers.limit(500).get();
    return [
      for (final doc in snap.docs)
        Supplier.fromJson({..._plain(doc.data()), 'id': doc.id}),
    ];
  });

  @override
  Future<void> saveSupplier(Supplier supplier) => _guard(() async {
    final ref = _suppliers.doc(supplier.id);
    final exists = (await ref.get()).exists;
    final data = supplier.toJson()
      ..remove('id')
      ..remove('created_at')
      // Owners never write their own verification status (rules enforce it).
      ..remove('verification_status');
    await ref.set({
      ...data,
      'owner_id': supplier.id,
      'updated_at': FieldValue.serverTimestamp(),
      if (!exists) ...{
        // Pending once verification documents are submitted.
        'verification_status': VerificationStatus.unverified.name,
        'created_at': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));
  });

  // Products ----------------------------------------------------------------

  @override
  Future<List<Product>> fetchLiveProducts() => _guard(() async {
    final snap = await _products
        .where('is_active', isEqualTo: true)
        .limit(300)
        .get();
    return _sortedProducts(snap.docs);
  });

  @override
  Stream<List<Product>> watchSupplierProducts(String supplierId) => _products
      .where('supplier_id', isEqualTo: supplierId)
      .snapshots()
      .map((snap) => _sortedProducts(snap.docs))
      .handleError(_rethrow);

  @override
  String newProductId() => _products.doc().id;

  @override
  Future<String> saveProduct(Product product) => _guard(() async {
    final ref = product.id.isEmpty
        ? _products.doc()
        : _products.doc(product.id);
    final exists = product.id.isNotEmpty && (await ref.get()).exists;
    if (!exists) return _createProduct(ref, product);
    final data = product.toJson()
      ..remove('id')
      ..remove('created_at')
      // Denormalised from the supplier record; staff-controlled.
      ..remove('is_verified');
    await ref.set({
      ...data,
      'updated_at': FieldValue.serverTimestamp(),
      // Only verified suppliers can create listings (rules enforce it).
      if (!exists) ...{
        'is_verified': true,
        'created_at': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));
    return ref.id;
  });

  /// New listings count towards the plan's monthly uploads (the counter and
  /// the product are written together; the rules check the allowance).
  Future<String> _createProduct(
    DocumentReference<Map<String, dynamic>> ref,
    Product product,
  ) => _db.runTransaction((tx) async {
    final usageRef = _db.collection('usage').doc(product.supplierId);
    final usage = await tx.get(usageRef);
    final counters = UsageCounters.fromJson(usage.data() ?? const {});
    final data = product.toJson()
      ..remove('id')
      ..remove('created_at')
      ..remove('is_verified');
    tx
      ..set(ref, {
        ...data,
        // Only verified suppliers can create listings (rules enforce it).
        'is_verified': true,
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      })
      ..set(
        usageRef,
        counters.bumpProducts(DateTime.now()),
        SetOptions(merge: true),
      );
    return ref.id;
  });

  @override
  Future<void> deleteProduct(String productId) =>
      _guard(() => _products.doc(productId).delete());

  @override
  Future<String> uploadProductImage({
    required String supplierId,
    required String productId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final ext = contentType.endsWith('png') ? 'png' : 'jpg';
    final ref = _storage.ref(
      'product_images/$supplierId/$productId/'
      '${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    try {
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await ref.getDownloadURL();
    } on FirebaseException catch (e) {
      throw TradeException(_storageMessage(e.code), e);
    }
  }

  // Buying requests ---------------------------------------------------------

  @override
  Future<List<BuyingRequest>> fetchOpenRequests() => _guard(() async {
    final snap = await _rfqs
        .where('status', isEqualTo: RequestStatus.open.name)
        .limit(200)
        .get();
    return _sortedRequests(snap.docs);
  });

  @override
  Stream<List<BuyingRequest>> watchBuyerRequests(String buyerId) => _rfqs
      .where('buyer_id', isEqualTo: buyerId)
      .snapshots()
      .map((snap) => _sortedRequests(snap.docs))
      .handleError(_rethrow);

  @override
  Future<String> createRequest(BuyingRequest request) => _guard(() async {
    final data = request.toJson()
      ..remove('id')
      ..remove('is_sample')
      ..remove('posted_at');
    final ref = await _rfqs.add({
      ...data,
      'status': RequestStatus.open.name,
      // Required by the security rules (legacy flag; always false).
      'is_sample': false,
      'posted_at': FieldValue.serverTimestamp(),
    });
    return ref.id;
  });

  @override
  Future<void> setRequestStatus(String requestId, RequestStatus status) =>
      _guard(() => _rfqs.doc(requestId).update({'status': status.name}));

  // Quotes ------------------------------------------------------------------

  @override
  Stream<List<Quote>> watchQuotesForBuyer(String buyerId) => _quotes
      .where('buyer_id', isEqualTo: buyerId)
      .snapshots()
      .map(_sortedQuotes)
      .handleError(_rethrow);

  @override
  Stream<List<Quote>> watchQuotesBySupplier(String supplierId) => _quotes
      .where('supplier_id', isEqualTo: supplierId)
      .snapshots()
      .map(_sortedQuotes)
      .handleError(_rethrow);

  @override
  Future<void> submitQuote(Quote quote, {required String buyerName}) =>
      _guard(() async {
        final id = Quote.idFor(quote.rfqId, quote.supplierId);
        final batch = _db.batch()
          ..set(_quotes.doc(id), {
            ...quote.toJson(),
            'status': QuoteStatus.submitted.name,
            'created_at': FieldValue.serverTimestamp(),
          });
        _addMessage(
          batch,
          from: ChatParty(uid: quote.supplierId, name: quote.supplierName),
          to: ChatParty(uid: quote.buyerId, name: buyerName),
          text: quote.message.isEmpty
              ? 'Quotation for ${quote.rfqTitle}'
              : quote.message,
          kind: MessageKind.quote,
          meta: {
            'Request': quote.rfqTitle,
            'Price': quote.price,
            'Lead time': quote.leadTime,
          },
          subject: quote.rfqTitle,
        );
        await batch.commit();
      });

  @override
  Future<void> setQuoteStatus(String quoteId, QuoteStatus status) =>
      _guard(() => _quotes.doc(quoteId).update({'status': status.name}));

  // Messaging ---------------------------------------------------------------

  @override
  Stream<List<Conversation>> watchConversations(String uid) => _conversations
      .where('participant_ids', arrayContains: uid)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            Conversation.fromJson(doc.id, _plain(doc.data())),
        ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
      )
      .handleError(_rethrow);

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) =>
      _conversations
          .doc(conversationId)
          .collection('messages')
          .orderBy('created_at')
          .limitToLast(300)
          .snapshots()
          .map(
            (snap) => [
              // Pending local writes have no server time yet; the model
              // falls back to "now" so they appear at the end immediately.
              for (final doc in snap.docs)
                ChatMessage.fromJson(doc.id, _plain(doc.data())),
            ],
          )
          .handleError(_rethrow);

  @override
  Future<String> sendMessage({
    required ChatParty from,
    required ChatParty to,
    required String text,
    MessageKind kind = MessageKind.text,
    Map<String, String> meta = const {},
    String? subject,
  }) => _guard(
    () => _db.runTransaction((tx) async {
      // Starting a conversation with a seller uses one of this week's new
      // contacts (the rules enforce the plan's weekly allowance).
      final id = Conversation.idFor(from.uid, to.uid);
      final existing = await tx.get(_conversations.doc(id));
      if (!existing.exists) {
        final seller = await tx.get(_suppliers.doc(to.uid));
        if (seller.exists) {
          final usageRef = _db.collection('usage').doc(from.uid);
          final usage = await tx.get(usageRef);
          final counters = UsageCounters.fromJson(usage.data() ?? const {});
          tx.set(
            usageRef,
            counters.bumpContacts(DateTime.now()),
            SetOptions(merge: true),
          );
        }
      }
      return writeChatMessageWith(
        _db,
        transactionWriter(tx),
        from: from,
        to: to,
        text: text,
        kind: kind,
        meta: meta,
        subject: subject,
      );
    }),
  );

  @override
  Stream<UsageCounters> watchUsage(String uid) => _db
      .collection('usage')
      .doc(uid)
      .snapshots()
      .map((d) => UsageCounters.fromJson(d.data() ?? const {}))
      .handleError(_rethrow);

  @override
  Future<void> markConversationRead(String conversationId, String uid) =>
      _guard(
        () => _conversations.doc(conversationId).update({
          'last_read_at.$uid': FieldValue.serverTimestamp(),
        }),
      );

  // Plans -------------------------------------------------------------------

  @override
  Stream<List<Plan>> watchPlans() => _db
      .collection('plans')
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            Plan.fromJson(doc.id, _plain(doc.data())),
        ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
      )
      .handleError(_rethrow);

  @override
  Stream<PlanRequest?> watchPlanRequest(String uid) => _db
      .collection('plan_requests')
      .doc(uid)
      .snapshots()
      .map(
        (doc) =>
            doc.exists ? PlanRequest.fromJson(uid, _plain(doc.data()!)) : null,
      )
      .handleError(_rethrow);

  @override
  Future<void> requestPlan(PlanRequest request) => _guard(
    () => _db.collection('plan_requests').doc(request.uid).set({
      ...request.toJson(),
      'status': PlanRequestStatus.pending.name,
      'created_at': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> setTyping(String conversationId, String uid) => _guard(
    () => _conversations.doc(conversationId).update({
      'typing.$uid': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<String> uploadChatImage({
    required String conversationId,
    required String uid,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final ext = contentType.endsWith('png') ? 'png' : 'jpg';
    final ref = _storage.ref(
      'chat_images/$conversationId/$uid/'
      '${DateTime.now().millisecondsSinceEpoch}.$ext',
    );
    try {
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await ref.getDownloadURL();
    } on FirebaseException catch (e) {
      throw TradeException(_storageMessage(e.code), e);
    }
  }

  /// Upserts the conversation and appends a message in [batch].
  String _addMessage(
    WriteBatch batch, {
    required ChatParty from,
    required ChatParty to,
    required String text,
    required MessageKind kind,
    required Map<String, String> meta,
    String? subject,
  }) => writeChatMessage(
    _db,
    batch,
    from: from,
    to: to,
    text: text,
    kind: kind,
    meta: meta,
    subject: subject,
  );
  // Helpers -----------------------------------------------------------------

  static List<Product> _sortedProducts(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) => [
    for (final doc in docs)
      Product.fromJson({..._plain(doc.data()), 'id': doc.id}),
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  static List<BuyingRequest> _sortedRequests(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) => [
    for (final doc in docs)
      BuyingRequest.fromJson({..._plain(doc.data()), 'id': doc.id}),
  ]..sort((a, b) => b.postedAt.compareTo(a.postedAt));

  static List<Quote> _sortedQuotes(QuerySnapshot<Map<String, dynamic>> snap) =>
      [for (final doc in snap.docs) Quote.fromJson(doc.id, _plain(doc.data()))]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// Converts Firestore [Timestamp]s (at any depth) to [DateTime].
  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    for (final e in data.entries) e.key: _convert(e.value),
  };

  static Object? _convert(Object? value) => switch (value) {
    final Timestamp t => t.toDate(),
    final Map<String, dynamic> m => {
      for (final e in m.entries) e.key: _convert(e.value),
    },
    final List<dynamic> l => [for (final v in l) _convert(v)],
    _ => value,
  };

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw TradeException(_firestoreMessage(e.code), e);
    }
  }

  static Never _rethrow(Object error, StackTrace stack) {
    if (error is FirebaseException) {
      throw TradeException(_firestoreMessage(error.code), error);
    }
    throw error;
  }

  static String _firestoreMessage(String code) => switch (code) {
    'permission-denied' => 'You don\'t have permission to do that.',
    'unavailable' =>
      'U-TRADE can\'t be reached right now. Check your connection.',
    'not-found' => 'That item no longer exists.',
    'failed-precondition' => 'This action isn\'t available yet.',
    'unauthenticated' => 'Please sign in again to continue.',
    _ => 'Something went wrong. Please try again.',
  };

  static String _storageMessage(String code) => switch (code) {
    'unauthorized' => 'You don\'t have permission to upload this photo.',
    'canceled' => 'Upload cancelled.',
    'retry-limit-exceeded' =>
      'The upload timed out. Check your connection and try again.',
    // A missing bucket surfaces as bucket/object-not-found or unknown.
    _ =>
      'Photo uploads aren\'t available yet. You can save the product without '
          'a photo and add one later.',
  };
}

/// Writes a document (`merge` for set-with-merge): a [WriteBatch] or a
/// [Transaction] adapter.
typedef DocWrite =
    void Function(
      DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data, {
      bool merge,
    });

DocWrite batchWriter(WriteBatch batch) =>
    (ref, data, {merge = false}) =>
        batch.set(ref, data, merge ? SetOptions(merge: true) : null);

DocWrite transactionWriter(Transaction tx) =>
    (ref, data, {merge = false}) =>
        tx.set(ref, data, merge ? SetOptions(merge: true) : null);

/// Upserts the two-person conversation and appends a message in [batch].
/// Shared by the trade and deal repositories. Returns the conversation id.
String writeChatMessage(
  FirebaseFirestore db,
  WriteBatch batch, {
  required ChatParty from,
  required ChatParty to,
  required String text,
  required MessageKind kind,
  required Map<String, String> meta,
  String? subject,
}) => writeChatMessageWith(
  db,
  batchWriter(batch),
  from: from,
  to: to,
  text: text,
  kind: kind,
  meta: meta,
  subject: subject,
);

/// [writeChatMessage] through any [DocWrite].
String writeChatMessageWith(
  FirebaseFirestore db,
  DocWrite write, {
  required ChatParty from,
  required ChatParty to,
  required String text,
  required MessageKind kind,
  required Map<String, String> meta,
  String? subject,
}) {
  final id = Conversation.idFor(from.uid, to.uid);
  final conversation = db.collection('conversations').doc(id);
  write(conversation, {
    'participant_ids': [from.uid, to.uid]..sort(),
    'names': {from.uid: from.name, to.uid: to.name},
    'subject': ?subject,
    'last_message': chatPreview(text, kind),
    'last_sender_id': from.uid,
    'updated_at': FieldValue.serverTimestamp(),
    'last_read_at': {from.uid: FieldValue.serverTimestamp()},
    // Sending ends "typing…" straight away.
    'typing': {from.uid: FieldValue.delete()},
  }, merge: true);
  write(conversation.collection('messages').doc(), {
    'sender_id': from.uid,
    'text': text,
    'kind': kind.name,
    'meta': meta,
    'created_at': FieldValue.serverTimestamp(),
  });
  return id;
}

/// The conversation-list preview for a message.
String chatPreview(String text, MessageKind kind) => switch (kind) {
  MessageKind.quote => 'Quotation: $text',
  MessageKind.inquiry => 'Enquiry: $text',
  MessageKind.image => '📷 $text',
  MessageKind.deal => '🤝 $text',
  MessageKind.text => text,
};
