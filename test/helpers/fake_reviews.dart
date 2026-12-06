import 'package:utrade/data/repositories/review_repository.dart';
import 'package:utrade/data/repositories/trade_repository.dart';
import 'package:utrade/models/review.dart';
import 'package:utrade/models/supplier.dart';

import 'fake_trade_repository.dart';

/// In-memory reviews; like the Cloud Function, a new review updates the
/// supplier's rating totals.
class FakeReviewRepository implements ReviewRepository {
  FakeReviewRepository(this.store);

  final FakeTradeRepository store;
  final reviews = <String, Review>{};

  @override
  Stream<List<Review>> watchSupplierReviews(String supplierId) => store.watch(
    () =>
        reviews.values.where((r) => r.supplierId == supplierId).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  @override
  Stream<Review?> watchDealReview(String dealId) =>
      store.watch(() => reviews[dealId]);

  @override
  Future<void> submit(Review review) async {
    if (reviews.containsKey(review.dealId)) {
      throw const TradeException(
        'Only the buyer of a completed deal can review it, once.',
      );
    }
    reviews[review.dealId] = Review.fromJson(review.dealId, {
      ...review.toJson(),
      'created_at': store.now(),
    });
    final s = store.suppliers[review.supplierId];
    if (s != null) {
      store.suppliers[review.supplierId] = Supplier(
        id: s.id,
        name: s.name,
        country: s.country,
        verificationStatus: s.verificationStatus,
        businessType: s.businessType,
        city: s.city,
        description: s.description,
        categoryIds: s.categoryIds,
        website: s.website,
        yearEstablished: s.yearEstablished,
        planId: s.planId,
        dealsCompleted: s.dealsCompleted,
        ratingCount: s.ratingCount + 1,
        ratingSum: s.ratingSum + review.rating,
      );
    }
    store.notifyChanged();
  }
}
