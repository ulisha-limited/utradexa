import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/conversation.dart';
import '../../models/deal.dart';
import '../../models/quote.dart';
import 'firestore_trade_repository.dart' show writeChatMessage;
import 'trade_repository.dart' show TradeException;

/// Deal rooms: what happens after a buyer accepts a quotation.
///
/// Every change also posts a short update into the buyer–supplier chat, so
/// the other side is notified through the usual message notifications.
abstract interface class DealRepository {
  /// Deals [uid] is part of, most recently updated first.
  Stream<List<Deal>> watchDeals(String uid);

  /// Every deal (admins only).
  Stream<List<Deal>> watchAllDeals();

  Stream<List<DealDocument>> watchDocuments(String dealId);

  /// Accepts [quote] for its buyer and opens the deal room. Returns its id.
  Future<String> acceptQuote(Quote quote, {required ChatParty buyer});

  /// Confirms the deal's next stage. [note] is an optional reference such as
  /// an invoice or tracking number.
  Future<void> advance(Deal deal, {required ChatParty by, String note = ''});

  Future<void> cancel(
    Deal deal, {
    required ChatParty by,
    required String reason,
  });

  /// Uploads a file for [deal] and returns its download URL.
  Future<String> uploadDocument({
    required Deal deal,
    required String uid,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  });

  /// Records an uploaded file in the deal room.
  Future<void> addDocument(
    Deal deal, {
    required ChatParty by,
    required String name,
    required String url,
    required DealDocumentKind kind,
    required String contentType,
  });
}

/// Who is on the other side of [deal] from [by].
ChatParty dealCounterpart(Deal deal, String by) => by == deal.buyerId
    ? ChatParty(uid: deal.supplierId, name: deal.supplierName)
    : ChatParty(uid: deal.buyerId, name: deal.buyerName);

/// The chat text posted when [stage] is confirmed.
String dealUpdateText(DealStage stage, String note) {
  final base = switch (stage) {
    DealStage.accepted => 'Quotation accepted. Deal room opened.',
    DealStage.proforma => 'Proforma invoice sent.',
    DealStage.deposit => 'Payment sent.',
    DealStage.production => 'Goods are ready.',
    DealStage.shipped => 'Goods shipped.',
    DealStage.delivered => 'Delivery confirmed. Deal completed!',
  };
  return note.trim().isEmpty ? base : '$base Ref: ${note.trim()}';
}

class FirestoreDealRepository implements DealRepository {
  FirestoreDealRepository({FirebaseFirestore? db, FirebaseStorage? storage})
    : _db = db ?? FirebaseFirestore.instance,
      _storageOverride = storage;

  final FirebaseFirestore _db;
  final FirebaseStorage? _storageOverride;

  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  CollectionReference<Map<String, dynamic>> get _deals =>
      _db.collection('deals');

  @override
  Stream<List<Deal>> watchDeals(String uid) => _deals
      .where('participant_ids', arrayContains: uid)
      .snapshots()
      .map(_sorted)
      .handleError(_rethrow);

  @override
  Stream<List<Deal>> watchAllDeals() =>
      _deals.limit(500).snapshots().map(_sorted).handleError(_rethrow);

  @override
  Stream<List<DealDocument>> watchDocuments(String dealId) => _deals
      .doc(dealId)
      .collection('documents')
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            DealDocument.fromJson(d.id, _plain(d.data())),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      )
      .handleError(_rethrow);

  @override
  Future<String> acceptQuote(
    Quote quote, {
    required ChatParty buyer,
  }) => _guard(() async {
    final supplier = ChatParty(uid: quote.supplierId, name: quote.supplierName);
    final batch = _db.batch()
      ..update(_db.collection('quotes').doc(quote.id), {
        'status': QuoteStatus.accepted.name,
      })
      ..set(_deals.doc(quote.id), {
        'quote_id': quote.id,
        'rfq_id': quote.rfqId,
        'title': quote.rfqTitle,
        'price': quote.price,
        'lead_time': quote.leadTime,
        'buyer_id': buyer.uid,
        'buyer_name': buyer.name,
        'supplier_id': supplier.uid,
        'supplier_name': supplier.name,
        'participant_ids': [buyer.uid, supplier.uid]..sort(),
        'conversation_id': Conversation.idFor(buyer.uid, supplier.uid),
        'stage': DealStage.accepted.index,
        'status': DealStatus.active.name,
        'steps': {
          '0': {
            'at': FieldValue.serverTimestamp(),
            'by': buyer.uid,
            'note': '',
          },
        },
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });
    writeChatMessage(
      _db,
      batch,
      from: buyer,
      to: supplier,
      text: dealUpdateText(DealStage.accepted, ''),
      kind: MessageKind.deal,
      meta: {'deal_id': quote.id, 'Deal': quote.rfqTitle, 'Price': quote.price},
      subject: quote.rfqTitle,
    );
    await batch.commit();
    return quote.id;
  });

  @override
  Future<void> advance(Deal deal, {required ChatParty by, String note = ''}) =>
      _guard(() async {
        final next = deal.nextStage;
        if (next == null || !deal.isTurnOf(by.uid)) {
          throw const TradeException('This step isn\'t yours to confirm.');
        }
        final clean = note.trim();
        final batch = _db.batch()
          ..update(_deals.doc(deal.id), {
            'stage': next.index,
            'status': next.isLast
                ? DealStatus.completed.name
                : DealStatus.active.name,
            'steps.${next.index}': {
              'at': FieldValue.serverTimestamp(),
              'by': by.uid,
              'note': clean,
            },
            'updated_at': FieldValue.serverTimestamp(),
          });
        writeChatMessage(
          _db,
          batch,
          from: by,
          to: dealCounterpart(deal, by.uid),
          text: dealUpdateText(next, clean),
          kind: MessageKind.deal,
          meta: {'deal_id': deal.id, 'Deal': deal.title, 'Stage': next.label},
        );
        await batch.commit();
      });

  @override
  Future<void> cancel(
    Deal deal, {
    required ChatParty by,
    required String reason,
  }) => _guard(() async {
    final batch = _db.batch()
      ..update(_deals.doc(deal.id), {
        'status': DealStatus.cancelled.name,
        'cancelled_by': by.uid,
        'cancel_reason': reason.trim(),
        'updated_at': FieldValue.serverTimestamp(),
      });
    writeChatMessage(
      _db,
      batch,
      from: by,
      to: dealCounterpart(deal, by.uid),
      text: 'Deal cancelled. ${reason.trim()}'.trim(),
      kind: MessageKind.deal,
      meta: {'deal_id': deal.id, 'Deal': deal.title, 'Stage': 'Cancelled'},
    );
    await batch.commit();
  });

  @override
  Future<String> uploadDocument({
    required Deal deal,
    required String uid,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final safe = fileName.replaceAll(RegExp(r'[^\w.\-]+'), '_');
    final ref = _storage.ref(
      'deal_docs/${deal.conversationId}/${deal.id}/$uid/'
      '${DateTime.now().millisecondsSinceEpoch}_$safe',
    );
    try {
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await ref.getDownloadURL();
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'unauthorized'
            ? 'You don\'t have permission to upload to this deal.'
            : 'The upload didn\'t finish. Check your connection and try again.',
        e,
      );
    }
  }

  @override
  Future<void> addDocument(
    Deal deal, {
    required ChatParty by,
    required String name,
    required String url,
    required DealDocumentKind kind,
    required String contentType,
  }) => _guard(() async {
    final batch = _db.batch()
      ..set(_deals.doc(deal.id).collection('documents').doc(), {
        'name': name,
        'url': url,
        'kind': kind.name,
        'content_type': contentType,
        'uploaded_by': by.uid,
        'created_at': FieldValue.serverTimestamp(),
      })
      ..update(_deals.doc(deal.id), {
        'updated_at': FieldValue.serverTimestamp(),
      });
    writeChatMessage(
      _db,
      batch,
      from: by,
      to: dealCounterpart(deal, by.uid),
      text: 'Shared ${kind.label.toLowerCase()}: $name',
      kind: MessageKind.deal,
      meta: {'deal_id': deal.id, 'Deal': deal.title, 'Document': kind.label},
    );
    await batch.commit();
  });

  static List<Deal> _sorted(QuerySnapshot<Map<String, dynamic>> snap) =>
      [for (final d in snap.docs) Deal.fromJson(d.id, _plain(d.data()))]..sort(
        (a, b) =>
            (b.updatedAt ?? b.createdAt).compareTo(a.updatedAt ?? a.createdAt),
      );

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
      throw TradeException(
        e.code == 'permission-denied'
            ? 'You don\'t have permission to do that.'
            : 'Something went wrong. Please try again.',
        e,
      );
    }
  }

  static Never _rethrow(Object error, StackTrace stack) {
    if (error is FirebaseException) {
      throw TradeException(
        error.code == 'permission-denied'
            ? 'You don\'t have permission to view this deal.'
            : 'Couldn\'t load deals.',
        error,
      );
    }
    throw error;
  }
}

class UnavailableDealRepository implements DealRepository {
  const UnavailableDealRepository();

  Never _fail() => throw TradeException.notConfigured;

  @override
  Stream<List<Deal>> watchDeals(String uid) => Stream.value(const []);
  @override
  Stream<List<Deal>> watchAllDeals() => Stream.value(const []);
  @override
  Stream<List<DealDocument>> watchDocuments(String dealId) =>
      Stream.value(const []);
  @override
  Future<String> acceptQuote(Quote quote, {required ChatParty buyer}) async =>
      _fail();
  @override
  Future<void> advance(
    Deal deal, {
    required ChatParty by,
    String note = '',
  }) async => _fail();
  @override
  Future<void> cancel(
    Deal deal, {
    required ChatParty by,
    required String reason,
  }) async => _fail();
  @override
  Future<String> uploadDocument({
    required Deal deal,
    required String uid,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async => _fail();
  @override
  Future<void> addDocument(
    Deal deal, {
    required ChatParty by,
    required String name,
    required String url,
    required DealDocumentKind kind,
    required String contentType,
  }) async => _fail();
}

final dealRepositoryProvider = Provider<DealRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirestoreDealRepository()
      : const UnavailableDealRepository();
});
