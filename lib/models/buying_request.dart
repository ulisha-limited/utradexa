import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

enum RequestStatus {
  open,
  closed;

  static RequestStatus fromJson(String? value) => RequestStatus.values
      .firstWhere((s) => s.name == value, orElse: () => RequestStatus.open);

  String get label => switch (this) {
    RequestStatus.open => 'Open',
    RequestStatus.closed => 'Closed',
  };
}

/// A request for quotation (RFQ) published by a buyer. Stored at `rfqs/{id}`.
@immutable
class BuyingRequest {
  const BuyingRequest({
    required this.id,
    required this.productName,
    required this.quantity,
    required this.destination,
    required this.buyerLocation,
    required this.postedAt,
    this.categoryId,
    this.details,
    this.buyerId,
    this.buyerName,
    this.status = RequestStatus.open,
  });

  factory BuyingRequest.fromJson(Map<String, dynamic> json) => BuyingRequest(
    id: json['id'] as String,
    productName: json['product_name'] as String,
    quantity: json['quantity'] as String,
    destination: json['destination'] as String,
    buyerLocation: json['buyer_location'] as String,
    postedAt: parseDate(json['posted_at']) ?? DateTime.now(),
    categoryId: json['category_id'] as String?,
    details: json['details'] as String?,
    buyerId: json['buyer_id'] as String?,
    buyerName: json['buyer_name'] as String?,
    status: RequestStatus.fromJson(json['status'] as String?),
  );

  final String id;
  final String productName;

  /// Human-readable quantity, e.g. "500 Metric Tonnes" or "Bulk Order".
  final String quantity;
  final String destination;
  final String buyerLocation;
  final DateTime postedAt;
  final String? categoryId;
  final String? details;

  /// The posting buyer.
  final String? buyerId;

  /// Buyer's company or name, shown to suppliers.
  final String? buyerName;
  final RequestStatus status;

  bool get isOpen => status == RequestStatus.open;

  Map<String, dynamic> toJson() => {
    'id': id,
    'product_name': productName,
    'quantity': quantity,
    'destination': destination,
    'buyer_location': buyerLocation,
    'posted_at': postedAt.toIso8601String(),
    'category_id': categoryId,
    'details': details,
    'buyer_id': buyerId,
    'buyer_name': buyerName,
    'status': status.name,
  };

  BuyingRequest copyWith({RequestStatus? status}) => BuyingRequest(
    id: id,
    productName: productName,
    quantity: quantity,
    destination: destination,
    buyerLocation: buyerLocation,
    postedAt: postedAt,
    categoryId: categoryId,
    details: details,
    buyerId: buyerId,
    buyerName: buyerName,
    status: status ?? this.status,
  );

  @override
  bool operator ==(Object other) =>
      other is BuyingRequest && other.id == id && other.status == status;

  @override
  int get hashCode => Object.hash(id, status);
}
