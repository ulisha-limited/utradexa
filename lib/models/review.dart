import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// A buyer's rating of a supplier after a completed deal. Stored at
/// `reviews/{dealId}` (one per deal), public to read.
@immutable
class Review {
  const Review({
    required this.dealId,
    required this.supplierId,
    required this.buyerId,
    required this.buyerName,
    required this.rating,
    required this.createdAt,
    this.comment = '',
    this.dealTitle = '',
  });

  factory Review.fromJson(String id, Map<String, dynamic> json) => Review(
    dealId: id,
    supplierId: json['supplier_id'] as String? ?? '',
    buyerId: json['buyer_id'] as String? ?? '',
    buyerName: json['buyer_name'] as String? ?? 'Buyer',
    rating: ((json['rating'] as num?)?.toInt() ?? 0).clamp(1, 5),
    comment: json['comment'] as String? ?? '',
    dealTitle: json['deal_title'] as String? ?? '',
    createdAt: parseDate(json['created_at']) ?? DateTime.now(),
  );

  final String dealId;
  final String supplierId;
  final String buyerId;
  final String buyerName;

  /// 1–5 stars.
  final int rating;
  final String comment;

  /// What was traded (from the deal).
  final String dealTitle;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'deal_id': dealId,
    'supplier_id': supplierId,
    'buyer_id': buyerId,
    'buyer_name': buyerName,
    'rating': rating,
    'comment': comment.trim(),
    'deal_title': dealTitle,
  };
}
