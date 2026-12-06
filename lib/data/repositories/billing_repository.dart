import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/billing.dart';
import 'admin_repository.dart';
import 'trade_repository.dart';

/// Online subscription payments (Paystack, Flutterwave) via Cloud Functions,
/// plus the admin's provider settings.
abstract interface class BillingRepository {
  Stream<PaymentSettings> watchSettings();

  /// Saves public settings, and any secrets that were entered (blank
  /// secrets are left unchanged). Admin only.
  Future<void> saveSettings(
    AdminActor by,
    PaymentSettings settings, {
    String? paystackSecret,
    String? flutterwaveSecret,
    String? flutterwaveHash,
  });

  Future<CheckoutSession> createCheckout({
    required String planId,
    required PaymentProvider provider,
    String? returnUrl,
  });

  /// Asks the server to verify a payment with its provider. Returns the
  /// resulting status.
  Future<PaymentStatus> verifyPayment(String reference);

  Stream<Subscription?> watchSubscription(String uid);
  Stream<List<PaymentRecord>> watchMyPayments(String uid);

  /// All payments (admin).
  Stream<List<PaymentRecord>> watchAllPayments();
}

class FirebaseBillingRepository implements BillingRepository {
  FirebaseBillingRepository({
    FirebaseFirestore? db,
    FirebaseFunctions? functions,
  }) : _db = db ?? FirebaseFirestore.instance,
       _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  static String hint(String secret) {
    final s = secret.trim();
    return '•••• ${s.length <= 4 ? s : s.substring(s.length - 4)}';
  }

  @override
  Stream<PaymentSettings> watchSettings() => _db
      .doc('payment_settings/public')
      .snapshots()
      .map((d) => PaymentSettings.fromJson(d.data()))
      .handleError((Object _) => const PaymentSettings());

  @override
  Future<void> saveSettings(
    AdminActor by,
    PaymentSettings settings, {
    String? paystackSecret,
    String? flutterwaveSecret,
    String? flutterwaveHash,
  }) => _guard(() async {
    String? clean(String? v) =>
        (v == null || v.trim().isEmpty) ? null : v.trim();
    final ps = clean(paystackSecret);
    final fs = clean(flutterwaveSecret);
    final fh = clean(flutterwaveHash);

    final pub = PaymentSettings(
      paystack: ps == null
          ? settings.paystack
          : settings.paystack.copyWith(secretHint: hint(ps)),
      flutterwave: fs == null
          ? settings.flutterwave
          : settings.flutterwave.copyWith(secretHint: hint(fs)),
      returnUrl: clean(settings.returnUrl),
    );
    final batch = _db.batch()
      ..set(_db.doc('payment_settings/public'), {
        ...pub.toJson(),
        'updated_by': by.email,
        'updated_at': FieldValue.serverTimestamp(),
      });
    final secrets = <String, Object>{
      'paystack_secret_key': ?ps,
      'flutterwave_secret_key': ?fs,
      'flutterwave_secret_hash': ?fh,
    };
    if (secrets.isNotEmpty) {
      batch.set(_db.doc('payment_settings/secrets'), {
        ...secrets,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    batch.set(_db.collection('admin_logs').doc(), {
      'admin_id': by.uid,
      'admin_email': by.email,
      'action': 'Updated payment settings',
      'target': 'payment_settings',
      'details': [
        'Paystack ${pub.paystack.enabled ? 'on' : 'off'}'
            '${pub.paystack.testMode ? ' (test)' : ' (live)'}',
        'Flutterwave ${pub.flutterwave.enabled ? 'on' : 'off'}'
            '${pub.flutterwave.testMode ? ' (test)' : ' (live)'}',
        if (secrets.isNotEmpty) 'secret keys updated',
      ].join(', '),
      'at': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  });

  @override
  Future<CheckoutSession> createCheckout({
    required String planId,
    required PaymentProvider provider,
    String? returnUrl,
  }) => _callable(() async {
    final result = await _functions
        .httpsCallable('createCheckout')
        .call<Map<String, dynamic>>({
          'planId': planId,
          'provider': provider.name,
          'returnUrl': ?returnUrl,
        });
    final data = Map<String, dynamic>.from(result.data);
    return CheckoutSession(
      url: data['url'] as String,
      reference: data['reference'] as String,
    );
  });

  @override
  Future<PaymentStatus> verifyPayment(String reference) => _callable(() async {
    final result = await _functions
        .httpsCallable('verifyPayment')
        .call<Map<String, dynamic>>({'reference': reference});
    return PaymentStatus.fromJson(
      Map<String, dynamic>.from(result.data)['status'] as String?,
    );
  });

  @override
  Stream<Subscription?> watchSubscription(String uid) => _db
      .doc('subscriptions/$uid')
      .snapshots()
      .map((d) => d.exists ? Subscription.fromJson(_plain(d.data()!)) : null)
      .handleError((Object _) => null);

  Stream<List<PaymentRecord>> _payments(Query<Map<String, dynamic>> q) => q
      .snapshots()
      .map(
        (snap) => [
          for (final d in snap.docs)
            PaymentRecord.fromJson(d.id, _plain(d.data())),
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      )
      .handleError((Object e) {
        throw const TradeException('Couldn\'t load payments.');
      });

  @override
  Stream<List<PaymentRecord>> watchMyPayments(String uid) =>
      _payments(_db.collection('payments').where('uid', isEqualTo: uid));

  @override
  Stream<List<PaymentRecord>> watchAllPayments() =>
      _payments(_db.collection('payments').limit(1000));

  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    for (final e in data.entries)
      e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw TradeException(
        e.code == 'permission-denied'
            ? 'Admin permission required.'
            : 'Couldn\'t save (${e.code}).',
        e,
      );
    }
  }

  static Future<T> _callable<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseFunctionsException catch (e) {
      throw TradeException(e.message ?? 'Payment service error (${e.code}).');
    }
  }
}

class UnavailableBillingRepository implements BillingRepository {
  const UnavailableBillingRepository();

  @override
  Stream<PaymentSettings> watchSettings() =>
      Stream.value(const PaymentSettings());
  @override
  Future<void> saveSettings(
    AdminActor by,
    PaymentSettings settings, {
    String? paystackSecret,
    String? flutterwaveSecret,
    String? flutterwaveHash,
  }) async => throw TradeException.notConfigured;
  @override
  Future<CheckoutSession> createCheckout({
    required String planId,
    required PaymentProvider provider,
    String? returnUrl,
  }) async => throw TradeException.notConfigured;
  @override
  Future<PaymentStatus> verifyPayment(String reference) async =>
      PaymentStatus.pending;
  @override
  Stream<Subscription?> watchSubscription(String uid) => Stream.value(null);
  @override
  Stream<List<PaymentRecord>> watchMyPayments(String uid) =>
      Stream.value(const []);
  @override
  Stream<List<PaymentRecord>> watchAllPayments() => Stream.value(const []);
}

final billingRepositoryProvider = Provider<BillingRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirebaseBillingRepository()
      : const UnavailableBillingRepository();
});
