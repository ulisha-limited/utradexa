import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// Which side of a deal a member is on.
enum DealSide { buyer, supplier }

/// The milestones every deal moves through, in order. Each step is confirmed
/// by one side: the supplier sends documents and goods, the buyer pays and
/// confirms delivery. (Stored as the stage index, so keep the order.)
enum DealStage {
  accepted(
    'Quotation accepted',
    'The buyer accepted the quotation.',
    DealSide.buyer,
    'Accept quotation',
  ),
  proforma(
    'Proforma invoice',
    'Supplier shares the proforma invoice with final terms.',
    DealSide.supplier,
    'Mark proforma invoice sent',
  ),
  deposit(
    'Payment sent',
    'Buyer pays the deposit or full amount as agreed.',
    DealSide.buyer,
    'Confirm payment sent',
  ),
  production(
    'In production',
    'Supplier prepares, packs and inspects the goods.',
    DealSide.supplier,
    'Mark goods ready',
  ),
  shipped(
    'Shipped',
    'Goods are on the way. Add the tracking or B/L number.',
    DealSide.supplier,
    'Mark as shipped',
  ),
  delivered(
    'Delivered',
    'Buyer confirms the goods arrived as agreed.',
    DealSide.buyer,
    'Confirm delivery',
  );

  const DealStage(this.label, this.description, this.owner, this.action);

  final String label;
  final String description;

  /// The side that confirms this step.
  final DealSide owner;

  /// Button text for the side that confirms it.
  final String action;

  bool get isLast => this == DealStage.values.last;

  DealStage? get next => isLast ? null : DealStage.values[index + 1];

  static DealStage fromIndex(Object? value) {
    final i = (value as num?)?.toInt() ?? 0;
    return DealStage.values[i.clamp(0, DealStage.values.length - 1)];
  }
}

enum DealStatus {
  active,
  completed,
  cancelled;

  static DealStatus fromJson(String? value) => DealStatus.values.firstWhere(
    (s) => s.name == value,
    orElse: () => DealStatus.active,
  );

  String get label => switch (this) {
    DealStatus.active => 'In progress',
    DealStatus.completed => 'Completed',
    DealStatus.cancelled => 'Cancelled',
  };
}

/// When and by whom a stage was confirmed.
@immutable
class DealStep {
  const DealStep({required this.at, required this.by, this.note = ''});

  factory DealStep.fromJson(Map<String, dynamic> json) => DealStep(
    at: parseDate(json['at']) ?? DateTime.now(),
    by: json['by'] as String? ?? '',
    note: json['note'] as String? ?? '',
  );

  final DateTime at;
  final String by;

  /// Optional reference, e.g. an invoice number or B/L / tracking number.
  final String note;
}

/// A trade between a buyer and a supplier, opened when the buyer accepts a
/// quotation. Stored at `deals/{quoteId}`, visible to the two parties.
@immutable
class Deal {
  const Deal({
    required this.id,
    required this.rfqId,
    required this.title,
    required this.price,
    required this.leadTime,
    required this.buyerId,
    required this.buyerName,
    required this.supplierId,
    required this.supplierName,
    required this.createdAt,
    this.stage = DealStage.accepted,
    this.status = DealStatus.active,
    this.steps = const {},
    this.updatedAt,
    this.cancelledBy,
    this.cancelReason,
  });

  factory Deal.fromJson(String id, Map<String, dynamic> json) {
    final steps = <DealStage, DealStep>{};
    final raw = json['steps'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final i = int.tryParse('${e.key}');
        if (i != null &&
            i >= 0 &&
            i < DealStage.values.length &&
            e.value is Map) {
          steps[DealStage.values[i]] = DealStep.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          );
        }
      }
    }
    return Deal(
      id: id,
      rfqId: json['rfq_id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      price: json['price'] as String? ?? '',
      leadTime: json['lead_time'] as String? ?? '',
      buyerId: json['buyer_id'] as String? ?? '',
      buyerName: json['buyer_name'] as String? ?? '',
      supplierId: json['supplier_id'] as String? ?? '',
      supplierName: json['supplier_name'] as String? ?? '',
      stage: DealStage.fromIndex(json['stage']),
      status: DealStatus.fromJson(json['status'] as String?),
      steps: steps,
      createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      updatedAt: parseDate(json['updated_at']),
      cancelledBy: json['cancelled_by'] as String?,
      cancelReason: json['cancel_reason'] as String?,
    );
  }

  /// The deal id is the accepted quote's id.
  final String id;
  final String rfqId;
  final String title;
  final String price;
  final String leadTime;
  final String buyerId;
  final String buyerName;
  final String supplierId;
  final String supplierName;

  /// The latest confirmed stage.
  final DealStage stage;
  final DealStatus status;
  final Map<DealStage, DealStep> steps;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? cancelledBy;
  final String? cancelReason;

  String get conversationId {
    final ids = [buyerId, supplierId]..sort();
    return ids.join('_');
  }

  bool get isActive => status == DealStatus.active;

  DealSide? sideOf(String uid) => uid == buyerId
      ? DealSide.buyer
      : uid == supplierId
      ? DealSide.supplier
      : null;

  String otherName(String uid) => uid == buyerId ? supplierName : buyerName;

  /// The step waiting to be confirmed, or `null` when finished.
  DealStage? get nextStage => isActive ? stage.next : null;

  /// Whether [uid] confirms the next step.
  bool isTurnOf(String uid) {
    final next = nextStage;
    return next != null && sideOf(uid) == next.owner;
  }

  /// Deals can be cancelled until the goods ship.
  bool get canCancel => isActive && stage.index < DealStage.shipped.index;

  /// 0–1 progress through the stages.
  double get progress => stage.index / (DealStage.values.length - 1);

  Deal copyWith({
    DealStage? stage,
    DealStatus? status,
    Map<DealStage, DealStep>? steps,
    DateTime? updatedAt,
    String? cancelledBy,
    String? cancelReason,
  }) => Deal(
    id: id,
    rfqId: rfqId,
    title: title,
    price: price,
    leadTime: leadTime,
    buyerId: buyerId,
    buyerName: buyerName,
    supplierId: supplierId,
    supplierName: supplierName,
    createdAt: createdAt,
    stage: stage ?? this.stage,
    status: status ?? this.status,
    steps: steps ?? this.steps,
    updatedAt: updatedAt ?? this.updatedAt,
    cancelledBy: cancelledBy ?? this.cancelledBy,
    cancelReason: cancelReason ?? this.cancelReason,
  );
}

/// Kinds of trade documents shared in a deal room.
enum DealDocumentKind {
  proforma('Proforma invoice'),
  invoice('Commercial invoice'),
  packingList('Packing list'),
  certificate('Certificate'),
  billOfLading('Bill of lading'),
  paymentProof('Payment proof'),
  photo('Photo'),
  other('Other');

  const DealDocumentKind(this.label);

  final String label;

  static DealDocumentKind fromJson(String? value) => DealDocumentKind.values
      .firstWhere((k) => k.name == value, orElse: () => DealDocumentKind.other);
}

/// A file shared in a deal room (`deals/{id}/documents/{docId}`).
@immutable
class DealDocument {
  const DealDocument({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    required this.uploadedBy,
    required this.createdAt,
    this.contentType = '',
  });

  factory DealDocument.fromJson(String id, Map<String, dynamic> json) =>
      DealDocument(
        id: id,
        name: json['name'] as String? ?? 'Document',
        url: json['url'] as String? ?? '',
        kind: DealDocumentKind.fromJson(json['kind'] as String?),
        uploadedBy: json['uploaded_by'] as String? ?? '',
        contentType: json['content_type'] as String? ?? '',
        createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      );

  final String id;
  final String name;
  final String url;
  final DealDocumentKind kind;
  final String uploadedBy;
  final String contentType;
  final DateTime createdAt;

  bool get isImage => contentType.startsWith('image/');
}
