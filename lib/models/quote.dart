import 'package:flutter/foundation.dart' show immutable;

enum QuoteStatus {
  submitted,
  accepted,
  declined;

  static QuoteStatus fromJson(String? value) => QuoteStatus.values.firstWhere(
    (s) => s.name == value,
    orElse: () => QuoteStatus.submitted,
  );

  String get label => switch (this) {
    QuoteStatus.submitted => 'Awaiting buyer',
    QuoteStatus.accepted => 'Accepted',
    QuoteStatus.declined => 'Declined',
  };
}

/// A supplier's quotation in response to a buying request.
/// Stored at `quotes/{rfqId}_{supplierId}`: one quote per supplier per RFQ,
/// which a supplier may revise.
@immutable
class Quote {
  const Quote({
    required this.id,
    required this.rfqId,
    required this.rfqTitle,
    required this.buyerId,
    required this.supplierId,
    required this.supplierName,
    required this.price,
    required this.leadTime,
    required this.message,
    required this.createdAt,
    this.supplierCountry,
    this.status = QuoteStatus.submitted,
  });

  static String idFor(String rfqId, String supplierId) =>
      '${rfqId}_$supplierId';

  factory Quote.fromJson(String id, Map<String, dynamic> json) => Quote(
    id: id,
    rfqId: json['rfq_id'] as String,
    rfqTitle: json['rfq_title'] as String? ?? '',
    buyerId: json['buyer_id'] as String,
    supplierId: json['supplier_id'] as String,
    supplierName: json['supplier_name'] as String? ?? '',
    supplierCountry: json['supplier_country'] as String?,
    price: json['price'] as String? ?? '',
    leadTime: json['lead_time'] as String? ?? '',
    message: json['message'] as String? ?? '',
    status: QuoteStatus.fromJson(json['status'] as String?),
    createdAt: json['created_at'] as DateTime? ?? DateTime.now(),
  );

  final String id;
  final String rfqId;
  final String rfqTitle;
  final String buyerId;
  final String supplierId;
  final String supplierName;
  final String? supplierCountry;

  /// Free text so suppliers can express terms, e.g. "USD 1,150 / MT FOB Lagos".
  final String price;
  final String leadTime;
  final String message;
  final QuoteStatus status;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'rfq_id': rfqId,
    'rfq_title': rfqTitle,
    'buyer_id': buyerId,
    'supplier_id': supplierId,
    'supplier_name': supplierName,
    'supplier_country': supplierCountry,
    'price': price,
    'lead_time': leadTime,
    'message': message,
    'status': status.name,
  };

  Quote copyWith({QuoteStatus? status}) => Quote(
    id: id,
    rfqId: rfqId,
    rfqTitle: rfqTitle,
    buyerId: buyerId,
    supplierId: supplierId,
    supplierName: supplierName,
    supplierCountry: supplierCountry,
    price: price,
    leadTime: leadTime,
    message: message,
    createdAt: createdAt,
    status: status ?? this.status,
  );

  @override
  bool operator ==(Object other) =>
      other is Quote &&
      other.id == id &&
      other.status == status &&
      other.price == price &&
      other.leadTime == leadTime &&
      other.message == message;

  @override
  int get hashCode => Object.hash(id, status, price, leadTime, message);
}
