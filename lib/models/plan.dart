import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// A subscription plan. Stored at `plans/{id}`, managed by admins.
///
/// Limits of `null` mean unlimited. Payments are not collected in-app yet;
/// admins assign plans (optionally from a member's upgrade request).
@immutable
class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.priceLabel,
    this.description = '',
    this.features = const [],
    this.maxProducts,
    this.maxQuotesPerMonth,
    this.maxProductsPerMonth,
    this.maxNewContactsPerWeek,
    this.priorityListing = false,
    this.featuredBadge = false,
    this.sortOrder = 0,
    this.isActive = true,
    this.priceAmount,
    this.currency,
    this.interval = BillingInterval.month,
  });

  static const freeId = 'free';

  factory Plan.fromJson(String id, Map<String, dynamic> json) => Plan(
    id: id,
    name: json['name'] as String? ?? id,
    priceLabel: json['price_label'] as String? ?? '',
    description: json['description'] as String? ?? '',
    features: parseStringList(json['features']),
    maxProducts: (json['max_products'] as num?)?.toInt(),
    maxQuotesPerMonth: (json['max_quotes_per_month'] as num?)?.toInt(),
    // Plans saved before these limits existed: Freemium defaults to 2 / 2,
    // exactly as the Firestore rules assume (a stored null = unlimited).
    maxProductsPerMonth: json.containsKey('max_products_per_month')
        ? (json['max_products_per_month'] as num?)?.toInt()
        : (id == freeId ? 2 : null),
    maxNewContactsPerWeek: json.containsKey('max_new_contacts_per_week')
        ? (json['max_new_contacts_per_week'] as num?)?.toInt()
        : (id == freeId ? 2 : null),
    priorityListing: json['priority_listing'] as bool? ?? false,
    featuredBadge: json['featured_badge'] as bool? ?? false,
    sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    isActive: json['is_active'] as bool? ?? true,
    priceAmount: (json['price_amount'] as num?)?.toDouble(),
    currency: json['currency'] as String?,
    interval: BillingInterval.fromJson(json['interval'] as String?),
  );

  final String id;
  final String name;

  /// Display only, e.g. "USD 49 / month". Not charged by the app.
  final String priceLabel;
  final String description;
  final List<String> features;
  final int? maxProducts;
  final int? maxQuotesPerMonth;

  /// New product uploads per calendar month (null = unlimited).
  final int? maxProductsPerMonth;

  /// Sellers a member can start a new conversation with per week (Monday to
  /// Sunday, UTC); replies in existing conversations are never limited.
  final int? maxNewContactsPerWeek;

  /// Listings appear before others in the marketplace.
  final bool priorityListing;

  /// Listings show a "Featured" badge (and are prioritised).
  final bool featuredBadge;
  final int sortOrder;

  /// Inactive plans are hidden from members but kept for existing members.
  final bool isActive;

  /// Charged per [interval] in [currency] when members pay online. `null` or
  /// 0 means the plan can't be bought online (free, or by request only).
  final double? priceAmount;

  /// ISO 4217 code, e.g. "NGN", "USD".
  final String? currency;
  final BillingInterval interval;

  bool get isPaid =>
      (priceAmount ?? 0) > 0 && (currency?.trim().isNotEmpty ?? false);

  /// "NGN 25,000 / month" when priced, otherwise [priceLabel].
  String get displayPrice => isPaid
      ? '${currency!.toUpperCase()} ${formatAmount(priceAmount!)} / '
            '${interval.name}'
      : priceLabel;

  static String formatAmount(double v) {
    final whole = v == v.roundToDouble();
    final s = whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final parts = s.split('.');
    final digits = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length > 1 ? '$digits.${parts[1]}' : digits;
  }

  bool get isPrioritised => priorityListing || featuredBadge;

  static String limitLabel(int? limit, String unit) =>
      limit == null ? 'Unlimited $unit' : '$limit $unit';

  Map<String, dynamic> toJson() => {
    'name': name,
    'price_label': priceLabel,
    'description': description,
    'features': features,
    'max_products': maxProducts,
    'max_quotes_per_month': maxQuotesPerMonth,
    'max_products_per_month': maxProductsPerMonth,
    'max_new_contacts_per_week': maxNewContactsPerWeek,
    'priority_listing': priorityListing,
    'featured_badge': featuredBadge,
    'sort_order': sortOrder,
    'is_active': isActive,
    'price_amount': priceAmount,
    'currency': currency?.toUpperCase(),
    'interval': interval.name,
  };

  @override
  bool operator ==(Object other) =>
      other is Plan && other.id == id && _eq(other);

  bool _eq(Plan o) =>
      o.name == name &&
      o.priceLabel == priceLabel &&
      o.description == description &&
      o.maxProducts == maxProducts &&
      o.maxQuotesPerMonth == maxQuotesPerMonth &&
      o.maxProductsPerMonth == maxProductsPerMonth &&
      o.maxNewContactsPerWeek == maxNewContactsPerWeek &&
      o.priorityListing == priorityListing &&
      o.featuredBadge == featuredBadge &&
      o.sortOrder == sortOrder &&
      o.isActive == isActive &&
      o.priceAmount == priceAmount &&
      o.currency == currency &&
      o.interval == interval;

  @override
  int get hashCode => Object.hash(id, name, priceLabel, maxProducts, isActive);
}

enum BillingInterval {
  month,
  year;

  static BillingInterval fromJson(String? v) =>
      v == 'year' ? BillingInterval.year : BillingInterval.month;
}

/// Starting plans. Seeded by an admin from the dashboard, and used as a
/// fallback when no plans exist yet. Prices are placeholders to edit.
abstract final class DefaultPlans {
  /// The default plan for every member.
  static const free = Plan(
    id: Plan.freeId,
    name: 'Freemium',
    priceLabel: 'Free',
    description: 'Everything you need to start trading on U-TRADE.',
    features: [
      'List 2 new products per month',
      'AI writing assistant included',
      'Message up to 2 new sellers per week',
      'Unlimited replies in your conversations',
      'Up to 10 quotations per month',
    ],
    maxProductsPerMonth: 2,
    maxNewContactsPerWeek: 2,
    maxQuotesPerMonth: 10,
  );
  static const pro = Plan(
    id: 'pro',
    name: 'Pro',
    priceLabel: 'NGN 25,000 / month',
    priceAmount: 25000,
    currency: 'NGN',
    description: 'For growing exporters and suppliers.',
    features: [
      'Up to 50 product listings',
      'Unlimited seller contacts',
      'Up to 100 quotations per month',
      'More AI drafts every day',
      'Priority placement in the marketplace',
    ],
    maxProducts: 50,
    maxQuotesPerMonth: 100,
    priorityListing: true,
    sortOrder: 1,
  );

  static const premium = Plan(
    id: 'premium',
    name: 'Premium',
    priceLabel: 'NGN 75,000 / month',
    priceAmount: 75000,
    currency: 'NGN',
    description: 'Maximum visibility for established businesses.',
    features: [
      'Unlimited product listings',
      'Unlimited seller contacts',
      'Unlimited quotations',
      'Featured badge on every listing',
      'Top placement in the marketplace',
    ],
    priorityListing: true,
    featuredBadge: true,
    sortOrder: 2,
  );

  static const all = [free, pro, premium];
}

enum PlanRequestStatus {
  pending,
  approved,
  declined;

  static PlanRequestStatus fromJson(String? v) => PlanRequestStatus.values
      .firstWhere((s) => s.name == v, orElse: () => PlanRequestStatus.pending);
}

/// A member's request to change plan. Stored at `plan_requests/{uid}`
/// (one open request per member).
@immutable
class PlanRequest {
  const PlanRequest({
    required this.uid,
    required this.memberName,
    required this.email,
    required this.currentPlanId,
    required this.requestedPlanId,
    required this.createdAt,
    this.status = PlanRequestStatus.pending,
    this.note,
  });

  factory PlanRequest.fromJson(String uid, Map<String, dynamic> json) =>
      PlanRequest(
        uid: uid,
        memberName: json['member_name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        currentPlanId: json['current_plan_id'] as String? ?? Plan.freeId,
        requestedPlanId: json['requested_plan_id'] as String? ?? Plan.freeId,
        status: PlanRequestStatus.fromJson(json['status'] as String?),
        note: json['note'] as String?,
        createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      );

  final String uid;
  final String memberName;
  final String email;
  final String currentPlanId;
  final String requestedPlanId;
  final PlanRequestStatus status;
  final String? note;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'member_name': memberName,
    'email': email,
    'current_plan_id': currentPlanId,
    'requested_plan_id': requestedPlanId,
    'status': status.name,
    'note': note,
  };
}
