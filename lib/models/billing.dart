import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

enum PaymentProvider {
  paystack('Paystack', 'Cards, bank transfer, USSD'),
  flutterwave('Flutterwave', 'Cards, mobile money, bank transfer');

  const PaymentProvider(this.label, this.methods);

  final String label;
  final String methods;

  static PaymentProvider? fromJson(String? v) =>
      PaymentProvider.values.where((p) => p.name == v).firstOrNull;
}

/// One provider's public configuration.
@immutable
class ProviderConfig {
  const ProviderConfig({
    this.enabled = false,
    this.testMode = true,
    this.publicKey = '',
    this.secretHint,
  });

  factory ProviderConfig.fromJson(Map<String, dynamic>? json) => ProviderConfig(
    enabled: json?['enabled'] as bool? ?? false,
    testMode: json?['test_mode'] as bool? ?? true,
    publicKey: json?['public_key'] as String? ?? '',
    secretHint: json?['secret_hint'] as String?,
  );

  final bool enabled;
  final bool testMode;
  final String publicKey;

  /// e.g. "•••• 4f2a" — proves a secret is stored without exposing it.
  final String? secretHint;

  bool get hasSecret => secretHint != null && secretHint!.isNotEmpty;
  bool get isReady => enabled && hasSecret;

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'test_mode': testMode,
    'public_key': publicKey,
    'secret_hint': secretHint,
  };

  ProviderConfig copyWith({
    bool? enabled,
    bool? testMode,
    String? publicKey,
    String? secretHint,
  }) => ProviderConfig(
    enabled: enabled ?? this.enabled,
    testMode: testMode ?? this.testMode,
    publicKey: publicKey ?? this.publicKey,
    secretHint: secretHint ?? this.secretHint,
  );
}

/// `payment_settings/public`. Secrets live in `payment_settings/secrets`,
/// which no client can read.
@immutable
class PaymentSettings {
  const PaymentSettings({
    this.paystack = const ProviderConfig(),
    this.flutterwave = const ProviderConfig(),
    this.returnUrl,
  });

  factory PaymentSettings.fromJson(Map<String, dynamic>? json) =>
      PaymentSettings(
        paystack: ProviderConfig.fromJson(
          json?['paystack'] as Map<String, dynamic>?,
        ),
        flutterwave: ProviderConfig.fromJson(
          json?['flutterwave'] as Map<String, dynamic>?,
        ),
        returnUrl: json?['return_url'] as String?,
      );

  final ProviderConfig paystack;
  final ProviderConfig flutterwave;

  /// Where providers send members after paying (used by the mobile app;
  /// the web app passes its own address).
  final String? returnUrl;

  ProviderConfig of(PaymentProvider p) => switch (p) {
    PaymentProvider.paystack => paystack,
    PaymentProvider.flutterwave => flutterwave,
  };

  List<PaymentProvider> get readyProviders =>
      PaymentProvider.values.where((p) => of(p).isReady).toList();

  Map<String, dynamic> toJson() => {
    'paystack': paystack.toJson(),
    'flutterwave': flutterwave.toJson(),
    'return_url': returnUrl,
  };
}

enum PaymentStatus {
  pending,
  success,
  failed,
  review;

  static PaymentStatus fromJson(String? v) => PaymentStatus.values.firstWhere(
    (s) => s.name == v,
    orElse: () => PaymentStatus.pending,
  );

  String get label => switch (this) {
    PaymentStatus.pending => 'Pending',
    PaymentStatus.success => 'Paid',
    PaymentStatus.failed => 'Failed',
    PaymentStatus.review => 'Needs review',
  };
}

/// `payments/{reference}` — written only by Cloud Functions.
@immutable
class PaymentRecord {
  const PaymentRecord({
    required this.reference,
    required this.uid,
    required this.memberName,
    required this.memberEmail,
    required this.planId,
    required this.planName,
    required this.amount,
    required this.currency,
    required this.provider,
    required this.status,
    required this.createdAt,
    this.interval = 'month',
    this.paidAt,
    this.periodEnd,
    this.testMode = false,
  });

  factory PaymentRecord.fromJson(String id, Map<String, dynamic> json) =>
      PaymentRecord(
        reference: id,
        uid: json['uid'] as String? ?? '',
        memberName: json['member_name'] as String? ?? '',
        memberEmail: json['member_email'] as String? ?? '',
        planId: json['plan_id'] as String? ?? '',
        planName: json['plan_name'] as String? ?? '',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? '',
        interval: json['interval'] as String? ?? 'month',
        provider: PaymentProvider.fromJson(json['provider'] as String?),
        status: PaymentStatus.fromJson(json['status'] as String?),
        testMode: json['test_mode'] as bool? ?? false,
        createdAt: parseDate(json['created_at']) ?? DateTime.now(),
        paidAt: parseDate(json['paid_at']),
        periodEnd: parseDate(json['period_end']),
      );

  final String reference;
  final String uid;
  final String memberName;
  final String memberEmail;
  final String planId;
  final String planName;
  final double amount;
  final String currency;
  final String interval;
  final PaymentProvider? provider;
  final PaymentStatus status;
  final bool testMode;
  final DateTime createdAt;
  final DateTime? paidAt;
  final DateTime? periodEnd;
}

/// `subscriptions/{uid}` — the member's current paid period.
@immutable
class Subscription {
  const Subscription({
    required this.planId,
    required this.planName,
    required this.active,
    required this.periodEnd,
    this.provider,
  });

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
    planId: json['plan_id'] as String? ?? 'free',
    planName: json['plan_name'] as String? ?? '',
    active: json['status'] == 'active',
    periodEnd: parseDate(json['current_period_end']) ?? DateTime.now(),
    provider: PaymentProvider.fromJson(json['provider'] as String?),
  );

  final String planId;
  final String planName;
  final bool active;
  final DateTime periodEnd;
  final PaymentProvider? provider;

  int daysLeft(DateTime now) => periodEnd.difference(now).inDays;
}

/// Result of starting a checkout.
@immutable
class CheckoutSession {
  const CheckoutSession({required this.url, required this.reference});

  final String url;
  final String reference;
}
