import 'dart:typed_data';

import 'package:utrade/data/repositories/deal_repository.dart';
import 'package:utrade/data/repositories/trade_repository.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/deal.dart';
import 'package:utrade/models/quote.dart';

import 'fake_trade_repository.dart';

/// In-memory deal rooms sharing [FakeTradeRepository]'s store, so accepting a
/// quote updates it and deal updates appear in the chat.
class FakeDealRepository implements DealRepository {
  FakeDealRepository(this.store);

  final FakeTradeRepository store;
  final deals = <String, Deal>{};
  final documents = <String, List<DealDocument>>{};
  final uploads = <String>[];

  List<Deal> _sorted(Iterable<Deal> items) => items.toList()
    ..sort(
      (a, b) =>
          (b.updatedAt ?? b.createdAt).compareTo(a.updatedAt ?? a.createdAt),
    );

  @override
  Stream<List<Deal>> watchDeals(String uid) => store.watch(
    () => _sorted(
      deals.values.where((d) => d.buyerId == uid || d.supplierId == uid),
    ),
  );

  @override
  Stream<List<Deal>> watchAllDeals() =>
      store.watch(() => _sorted(deals.values));

  @override
  Stream<List<DealDocument>> watchDocuments(String dealId) =>
      store.watch(() => List.of(documents[dealId] ?? const []));

  Future<void> _post(
    Deal deal,
    ChatParty by,
    String text,
    Map<String, String> meta,
  ) => store.sendMessage(
    from: by,
    to: dealCounterpart(deal, by.uid),
    text: text,
    kind: MessageKind.deal,
    meta: {'deal_id': deal.id, 'Deal': deal.title, ...meta},
  );

  /// Adds an existing deal (for tests that start mid-way).
  void seed(Deal deal) {
    deals[deal.id] = deal;
    store.notifyChanged();
  }

  @override
  Future<String> acceptQuote(Quote quote, {required ChatParty buyer}) async {
    store.quotes[quote.id] = quote.copyWith(status: QuoteStatus.accepted);
    final now = store.now();
    final deal = Deal(
      id: quote.id,
      rfqId: quote.rfqId,
      title: quote.rfqTitle,
      price: quote.price,
      leadTime: quote.leadTime,
      buyerId: buyer.uid,
      buyerName: buyer.name,
      supplierId: quote.supplierId,
      supplierName: quote.supplierName,
      createdAt: now,
      updatedAt: now,
      steps: {DealStage.accepted: DealStep(at: now, by: buyer.uid)},
    );
    deals[deal.id] = deal;
    await _post(deal, buyer, dealUpdateText(DealStage.accepted, ''), {
      'Price': quote.price,
    });
    return deal.id;
  }

  @override
  Future<void> advance(
    Deal deal, {
    required ChatParty by,
    String note = '',
  }) async {
    final current = deals[deal.id]!;
    final next = current.nextStage;
    if (next == null || !current.isTurnOf(by.uid)) {
      throw const TradeException('This step isn\'t yours to confirm.');
    }
    final now = store.now();
    final updated = current.copyWith(
      stage: next,
      status: next.isLast ? DealStatus.completed : DealStatus.active,
      steps: {
        ...current.steps,
        next: DealStep(at: now, by: by.uid, note: note.trim()),
      },
      updatedAt: now,
    );
    deals[deal.id] = updated;
    await _post(updated, by, dealUpdateText(next, note), {'Stage': next.label});
  }

  @override
  Future<void> cancel(
    Deal deal, {
    required ChatParty by,
    required String reason,
  }) async {
    final updated = deals[deal.id]!.copyWith(
      status: DealStatus.cancelled,
      cancelledBy: by.uid,
      cancelReason: reason,
      updatedAt: store.now(),
    );
    deals[deal.id] = updated;
    await _post(updated, by, 'Deal cancelled. $reason'.trim(), {
      'Stage': 'Cancelled',
    });
  }

  @override
  Future<String> uploadDocument({
    required Deal deal,
    required String uid,
    required String fileName,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final url = 'https://example.test/deal/${deal.id}/$fileName';
    uploads.add(url);
    return url;
  }

  @override
  Future<void> addDocument(
    Deal deal, {
    required ChatParty by,
    required String name,
    required String url,
    required DealDocumentKind kind,
    required String contentType,
  }) async {
    (documents[deal.id] ??= []).insert(
      0,
      DealDocument(
        id: store.nextId('doc'),
        name: name,
        url: url,
        kind: kind,
        uploadedBy: by.uid,
        contentType: contentType,
        createdAt: store.now(),
      ),
    );
    await _post(deal, by, 'Shared ${kind.label.toLowerCase()}: $name', {
      'Document': kind.label,
    });
  }
}
