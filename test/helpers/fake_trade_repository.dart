import 'dart:async';
import 'dart:typed_data';

import 'package:utrade/data/repositories/trade_repository.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/admin_records.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/plan.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/quote.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/usage.dart';
import 'package:utrade/models/user_profile.dart';

/// In-memory [TradeRepository] mirroring the Firestore implementation's
/// behaviour (merging conversations, pending verification, sorting).
class FakeTradeRepository implements TradeRepository {
  FakeTradeRepository({this.uploadsAvailable = true});

  /// Simulates a slow network for profile writes.
  Duration profileSaveDelay = Duration.zero;

  /// Simulates a project without a Storage bucket when false.
  final bool uploadsAvailable;

  final profiles = <String, UserProfile>{};
  final suppliers = <String, Supplier>{};
  final products = <String, Product>{};
  final requests = <String, BuyingRequest>{};
  final quotes = <String, Quote>{};
  final conversations = <String, Conversation>{};
  final messages = <String, List<ChatMessage>>{};
  final uploads = <String>[];
  final plans = <String, Plan>{};
  final planRequests = <String, PlanRequest>{};
  final admins = <String, AdminMember>{};
  final logs = <AdminLogEntry>[];

  final _changes = StreamController<void>.broadcast();
  int _seq = 0;
  DateTime _clock = DateTime.utc(2026, 11, 23, 9);

  DateTime _now() => _clock = _clock.add(const Duration(minutes: 1));
  String _id(String prefix) => '$prefix-${++_seq}';
  void _changed() => _changes.add(null);

  /// For [FakeAdminRepository], which shares this store.
  void notifyChanged() => _changed();
  DateTime now() => _now();
  String nextId(String prefix) => _id(prefix);
  Stream<T> watch<T>(T Function() read) => _watch(read);

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  // Profiles ----------------------------------------------------------------
  @override
  Stream<UserProfile?> watchProfile(String uid) => _watch(() => profiles[uid]);

  @override
  Future<void> saveProfile(UserProfile profile) async {
    if (profileSaveDelay > Duration.zero) {
      await Future<void>.delayed(profileSaveDelay);
    }
    profiles[profile.uid] = profile;
    _changed();
  }

  // Suppliers ---------------------------------------------------------------
  @override
  Stream<Supplier?> watchSupplier(String id) => _watch(() => suppliers[id]);

  @override
  Future<List<Supplier>> fetchSuppliers() async => suppliers.values.toList();

  @override
  Future<void> saveSupplier(Supplier supplier) async {
    final existing = suppliers[supplier.id];
    suppliers[supplier.id] = Supplier(
      id: supplier.id,
      name: supplier.name,
      country: supplier.country,
      // Clients can never change verification, as in the Firestore rules.
      verificationStatus:
          existing?.verificationStatus ?? VerificationStatus.unverified,
      businessType: supplier.businessType,
      city: supplier.city,
      description: supplier.description,
      categoryIds: supplier.categoryIds,
      website: supplier.website,
      yearEstablished: supplier.yearEstablished,
      createdAt: existing?.createdAt ?? _now(),
    );
    _changed();
  }

  // Products ----------------------------------------------------------------
  List<Product> _sorted(Iterable<Product> items) =>
      items.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<List<Product>> fetchLiveProducts() async =>
      _sorted(products.values.where((p) => p.isActive));

  @override
  Stream<List<Product>> watchSupplierProducts(String supplierId) => _watch(
    () => _sorted(products.values.where((p) => p.supplierId == supplierId)),
  );

  @override
  String newProductId() => _id('prd');

  @override
  Future<String> saveProduct(Product product) async {
    if (!suppliers.containsKey(product.supplierId)) {
      throw const TradeException('You don\'t have permission to do that.');
    }
    final id = product.id.isEmpty ? newProductId() : product.id;
    final existing = products[id];
    if (existing == null) _bump(product.supplierId, products: true);
    products[id] = Product(
      id: id,
      name: product.name,
      description: product.description,
      categoryId: product.categoryId,
      supplierId: product.supplierId,
      country: product.country,
      unit: product.unit,
      imageUrl: product.imageUrl,
      isVerified: existing?.isVerified ?? false,
      createdAt: existing?.createdAt ?? _now(),
      minOrder: product.minOrder,
      isActive: product.isActive,
    );
    _changed();
    return id;
  }

  @override
  Future<void> deleteProduct(String productId) async {
    products.remove(productId);
    _changed();
  }

  @override
  Future<String> uploadProductImage({
    required String supplierId,
    required String productId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (!uploadsAvailable) {
      throw const TradeException('Photo uploads aren\'t available yet.');
    }
    final url = 'https://example.test/$supplierId/$productId.jpg';
    uploads.add(url);
    return url;
  }

  // Requests ----------------------------------------------------------------
  List<BuyingRequest> _sortedRequests(Iterable<BuyingRequest> items) =>
      items.toList()..sort((a, b) => b.postedAt.compareTo(a.postedAt));

  @override
  Future<List<BuyingRequest>> fetchOpenRequests() async =>
      _sortedRequests(requests.values.where((r) => r.isOpen));

  @override
  Stream<List<BuyingRequest>> watchBuyerRequests(String buyerId) => _watch(
    () => _sortedRequests(requests.values.where((r) => r.buyerId == buyerId)),
  );

  @override
  Future<String> createRequest(BuyingRequest request) async {
    final id = _id('rfq');
    requests[id] = BuyingRequest(
      id: id,
      productName: request.productName,
      quantity: request.quantity,
      destination: request.destination,
      buyerLocation: request.buyerLocation,
      postedAt: _now(),
      categoryId: request.categoryId,
      details: request.details,
      buyerId: request.buyerId,
      buyerName: request.buyerName,
    );
    _changed();
    return id;
  }

  @override
  Future<void> setRequestStatus(String requestId, RequestStatus status) async {
    requests[requestId] = requests[requestId]!.copyWith(status: status);
    _changed();
  }

  // Quotes ------------------------------------------------------------------
  List<Quote> _sortedQuotes(Iterable<Quote> items) =>
      items.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Stream<List<Quote>> watchQuotesForBuyer(String buyerId) => _watch(
    () => _sortedQuotes(quotes.values.where((q) => q.buyerId == buyerId)),
  );

  @override
  Stream<List<Quote>> watchQuotesBySupplier(String supplierId) => _watch(
    () => _sortedQuotes(quotes.values.where((q) => q.supplierId == supplierId)),
  );

  @override
  Future<void> submitQuote(Quote quote, {required String buyerName}) async {
    final id = Quote.idFor(quote.rfqId, quote.supplierId);
    quotes[id] = Quote(
      id: id,
      rfqId: quote.rfqId,
      rfqTitle: quote.rfqTitle,
      buyerId: quote.buyerId,
      supplierId: quote.supplierId,
      supplierName: quote.supplierName,
      supplierCountry: quote.supplierCountry,
      price: quote.price,
      leadTime: quote.leadTime,
      message: quote.message,
      createdAt: _now(),
    );
    await sendMessage(
      from: ChatParty(uid: quote.supplierId, name: quote.supplierName),
      to: ChatParty(uid: quote.buyerId, name: buyerName),
      text: quote.message.isEmpty
          ? 'Quotation for ${quote.rfqTitle}'
          : quote.message,
      kind: MessageKind.quote,
      meta: {'Price': quote.price, 'Lead time': quote.leadTime},
      subject: quote.rfqTitle,
    );
  }

  @override
  Future<void> setQuoteStatus(String quoteId, QuoteStatus status) async {
    quotes[quoteId] = quotes[quoteId]!.copyWith(status: status);
    _changed();
  }

  // Messaging ---------------------------------------------------------------
  @override
  Stream<List<Conversation>> watchConversations(String uid) => _watch(
    () =>
        conversations.values
            .where((c) => c.participantIds.contains(uid))
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)),
  );

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) =>
      _watch(() => List.of(messages[conversationId] ?? const []));

  @override
  Future<String> sendMessage({
    required ChatParty from,
    required ChatParty to,
    required String text,
    MessageKind kind = MessageKind.text,
    Map<String, String> meta = const {},
    String? subject,
  }) async {
    final id = Conversation.idFor(from.uid, to.uid);
    final now = _now();
    final existing = conversations[id];
    if (existing == null && suppliers.containsKey(to.uid)) {
      _bump(from.uid, products: false);
    }
    conversations[id] = Conversation(
      id: id,
      participantIds: [from.uid, to.uid]..sort(),
      names: {...?existing?.names, from.uid: from.name, to.uid: to.name},
      subject: subject ?? existing?.subject,
      lastMessage: text,
      lastSenderId: from.uid,
      updatedAt: now,
      lastReadAt: {...?existing?.lastReadAt, from.uid: now},
      typing: {...?existing?.typing}..remove(from.uid),
    );
    (messages[id] ??= []).add(
      ChatMessage(
        id: _id('msg'),
        senderId: from.uid,
        text: text,
        kind: kind,
        meta: meta,
        createdAt: now,
      ),
    );
    _changed();
    return id;
  }

  @override
  Future<void> markConversationRead(String conversationId, String uid) async {
    final c = conversations[conversationId];
    if (c == null) return;
    conversations[conversationId] = Conversation(
      id: c.id,
      participantIds: c.participantIds,
      names: c.names,
      subject: c.subject,
      lastMessage: c.lastMessage,
      lastSenderId: c.lastSenderId,
      updatedAt: c.updatedAt,
      lastReadAt: {...c.lastReadAt, uid: _now()},
      typing: c.typing,
    );
    _changed();
  }

  /// Plan allowance counters per member (see [UsageCounters]).
  final usage = <String, UsageCounters>{};

  /// The real clock (the fake's message clock is fixed in the past).
  DateTime Function() usageClock = DateTime.now;

  void _bump(String uid, {required bool products}) {
    final now = usageClock();
    final u = usage[uid] ?? const UsageCounters();
    final next = {
      'product_month': u.productMonth,
      'products_this_month': u.productsThisMonth,
      'contact_week': u.contactWeek,
      'contacts_this_week': u.contactsThisWeek,
      ...(products ? u.bumpProducts(now) : u.bumpContacts(now)),
    };
    usage[uid] = UsageCounters.fromJson(next);
  }

  @override
  Stream<UsageCounters> watchUsage(String uid) =>
      _watch(() => usage[uid] ?? const UsageCounters());

  /// Conversations whose typing signal was sent, in order.
  final typingSignals = <String>[];

  @override
  Future<void> setTyping(String conversationId, String uid) async {
    typingSignals.add('$conversationId:$uid');
  }

  @override
  Future<String> uploadChatImage({
    required String conversationId,
    required String uid,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (!uploadsAvailable) {
      throw const TradeException('Photo uploads aren\'t available yet.');
    }
    final url =
        'https://example.test/chat/$conversationId/${uploads.length}.jpg';
    uploads.add(url);
    return url;
  }

  // Plans -------------------------------------------------------------------
  @override
  Stream<List<Plan>> watchPlans() => _watch(
    () =>
        plans.values.toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
  );

  @override
  Stream<PlanRequest?> watchPlanRequest(String uid) =>
      _watch(() => planRequests[uid]);

  @override
  Future<void> requestPlan(PlanRequest request) async {
    planRequests[request.uid] = PlanRequest(
      uid: request.uid,
      memberName: request.memberName,
      email: request.email,
      currentPlanId: request.currentPlanId,
      requestedPlanId: request.requestedPlanId,
      createdAt: _now(),
    );
    _changed();
  }
}
