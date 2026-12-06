import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/review.dart';
import 'trade_repository.dart' show TradeException;

/// Supplier reviews, written by buyers after a completed deal. The
/// `onReviewCreated` function keeps each supplier's rating totals.
abstract interface class ReviewRepository {
  /// A supplier's reviews, newest first.
  Stream<List<Review>> watchSupplierReviews(String supplierId);

  /// The review for a deal, if the buyer left one.
  Stream<Review?> watchDealReview(String dealId);

  Future<void> submit(Review review);
}

class FirestoreReviewRepository implements ReviewRepository {
  FirestoreReviewRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('reviews');

  static Map<String, dynamic> _plain(Map<String, dynamic> d) => {
    for (final e in d.entries)
      e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };

  @override
  Stream<List<Review>> watchSupplierReviews(String supplierId) => _col
      .where('supplier_id', isEqualTo: supplierId)
      .limit(200)
      .snapshots()
      .map(
        (s) =>
            [for (final d in s.docs) Review.fromJson(d.id, _plain(d.data()))]
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      )
      .handleError((Object _) => const <Review>[]);

  @override
  Stream<Review?> watchDealReview(String dealId) => _col
      .doc(dealId)
      .snapshots()
      .map((d) => d.exists ? Review.fromJson(d.id, _plain(d.data()!)) : null)
      .handleError((Object _) => null);

  @override
  Future<void> submit(Review review) async {
    try {
      await _col.doc(review.dealId).set({
        ...review.toJson(),
        'created_at': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'permission-denied'
            ? 'Only the buyer of a completed deal can review it, once.'
            : 'Couldn\'t send your review. Please try again.',
        e,
      );
    }
  }
}

class UnavailableReviewRepository implements ReviewRepository {
  const UnavailableReviewRepository();

  @override
  Stream<List<Review>> watchSupplierReviews(String supplierId) =>
      Stream.value(const []);
  @override
  Stream<Review?> watchDealReview(String dealId) => Stream.value(null);
  @override
  Future<void> submit(Review review) async =>
      throw TradeException.notConfigured;
}

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => ref.watch(firebaseReadyProvider)
      ? FirestoreReviewRepository()
      : const UnavailableReviewRepository(),
);

final supplierReviewsProvider = StreamProvider.family<List<Review>, String>(
  (ref, supplierId) =>
      ref.watch(reviewRepositoryProvider).watchSupplierReviews(supplierId),
);

final dealReviewProvider = StreamProvider.family<Review?, String>(
  (ref, dealId) => ref.watch(reviewRepositoryProvider).watchDealReview(dealId),
);
