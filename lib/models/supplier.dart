import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// Verification state of a business on U-TRADE.
///
/// Only [verified] may ever be presented to users as "Verified".
enum VerificationStatus {
  verified,
  pending,
  unverified;

  static VerificationStatus fromJson(String? value) =>
      VerificationStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => VerificationStatus.unverified,
      );

  String get label => switch (this) {
    VerificationStatus.verified => 'Verified Supplier',
    VerificationStatus.pending => 'Verification Pending',
    VerificationStatus.unverified => 'Not Yet Verified',
  };
}

/// A selling business. Stored at `suppliers/{ownerUid}`.
///
/// [verificationStatus] can only be changed by U-TRADE staff (enforced by
/// Firestore rules); new suppliers start as [VerificationStatus.pending].
@immutable
class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    required this.country,
    required this.verificationStatus,
    this.businessType,
    this.logoUrl,
    this.createdAt,
    this.city,
    this.description,
    this.categoryIds = const [],
    this.website,
    this.yearEstablished,
    this.planId = 'free',
    this.dealsCompleted = 0,
    this.ratingCount = 0,
    this.ratingSum = 0,
  });

  factory Supplier.fromJson(Map<String, dynamic> json) => Supplier(
    id: json['id'] as String,
    name: json['name'] as String,
    country: json['country'] as String,
    verificationStatus: VerificationStatus.fromJson(
      json['verification_status'] as String?,
    ),
    businessType: json['business_type'] as String?,
    logoUrl: json['logo_url'] as String?,
    createdAt: parseDate(json['created_at']),
    city: json['city'] as String?,
    description: json['description'] as String?,
    categoryIds: parseStringList(json['category_ids']),
    website: json['website'] as String?,
    yearEstablished: (json['year_established'] as num?)?.toInt(),
    planId: json['plan_id'] as String? ?? 'free',
    dealsCompleted: (json['deals_completed'] as num?)?.toInt() ?? 0,
    ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
    ratingSum: (json['rating_sum'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String name;
  final String country;
  final VerificationStatus verificationStatus;

  /// e.g. "Exporter", "Manufacturer", "Trading Company".
  final String? businessType;
  final String? logoUrl;
  final DateTime? createdAt;
  final String? city;
  final String? description;
  final List<String> categoryIds;
  final String? website;
  final int? yearEstablished;

  /// Admin-controlled copy of the owner's plan, used for marketplace
  /// placement. Not included in [toJson] (owners never write it).
  final String planId;

  /// Deals completed on U-TRADE (counted by the server; not in [toJson]).
  final int dealsCompleted;

  /// Reviews from buyers after completed deals (server-maintained).
  final int ratingCount;
  final int ratingSum;

  /// Average stars (0 when there are no reviews).
  double get rating => ratingCount == 0 ? 0 : ratingSum / ratingCount;

  bool get isVerified => verificationStatus == VerificationStatus.verified;

  Supplier copyWith({VerificationStatus? verificationStatus}) => Supplier(
    id: id,
    name: name,
    country: country,
    verificationStatus: verificationStatus ?? this.verificationStatus,
    businessType: businessType,
    logoUrl: logoUrl,
    createdAt: createdAt,
    city: city,
    description: description,
    categoryIds: categoryIds,
    website: website,
    yearEstablished: yearEstablished,
    planId: planId,
    dealsCompleted: dealsCompleted,
    ratingCount: ratingCount,
    ratingSum: ratingSum,
  );

  String get location => [
    if (city != null && city!.trim().isNotEmpty) city!.trim(),
    country,
  ].join(', ');

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'verification_status': verificationStatus.name,
    'business_type': businessType,
    'logo_url': logoUrl,
    'created_at': createdAt?.toIso8601String(),
    'city': city,
    'description': description,
    'category_ids': categoryIds,
    'website': website,
    'year_established': yearEstablished,
  };

  @override
  bool operator ==(Object other) => other is Supplier && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
