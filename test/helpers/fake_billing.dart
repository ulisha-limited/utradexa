import 'package:utrade/data/repositories/admin_repository.dart';
import 'package:utrade/data/repositories/billing_repository.dart';
import 'package:utrade/models/billing.dart';

import 'fake_trade_repository.dart';

/// In-memory billing. [completeNextCheckout] simulates the member paying
/// (as the webhook + verify would) so flows can be tested end to end.
class FakeBillingRepository implements BillingRepository {
  FakeBillingRepository(this.store, {PaymentSettings? settings})
    : settings = settings ?? const PaymentSettings();

  final FakeTradeRepository store;
  PaymentSettings settings;
  final secrets = <String, String>{};
  final payments = <String, PaymentRecord>{};
  final subscriptions = <String, Subscription>{};
  final checkouts =
      <({String planId, PaymentProvider provider, String? returnUrl})>[];

  /// What verifyPayment reports for a reference.
  PaymentStatus nextStatus = PaymentStatus.success;

  static PaymentSettings readyPaystack() => const PaymentSettings(
    paystack: ProviderConfig(
      enabled: true,
      publicKey: 'pk_test_x',
      secretHint: '•••• 1234',
    ),
  );

  @override
  Stream<PaymentSettings> watchSettings() => store.watch(() => settings);

  @override
  Future<void> saveSettings(
    AdminActor by,
    PaymentSettings value, {
    String? paystackSecret,
    String? flutterwaveSecret,
    String? flutterwaveHash,
  }) async {
    String? clean(String? v) => (v == null || v.trim().isEmpty) ? null : v;
    final ps = clean(paystackSecret);
    final fs = clean(flutterwaveSecret);
    if (ps != null) secrets['paystack'] = ps;
    if (fs != null) secrets['flutterwave'] = fs;
    if (clean(flutterwaveHash) != null) secrets['hash'] = flutterwaveHash!;
    settings = PaymentSettings(
      paystack: ps == null
          ? value.paystack
          : value.paystack.copyWith(
              secretHint: FirebaseBillingRepository.hint(ps),
            ),
      flutterwave: fs == null
          ? value.flutterwave
          : value.flutterwave.copyWith(
              secretHint: FirebaseBillingRepository.hint(fs),
            ),
      returnUrl: value.returnUrl,
    );
    store.notifyChanged();
  }

  @override
  Future<CheckoutSession> createCheckout({
    required String planId,
    required PaymentProvider provider,
    String? returnUrl,
  }) async {
    checkouts.add((planId: planId, provider: provider, returnUrl: returnUrl));
    final ref = 'ref-${checkouts.length}';
    return CheckoutSession(url: 'https://checkout.test/$ref', reference: ref);
  }

  @override
  Future<PaymentStatus> verifyPayment(String reference) async => nextStatus;

  @override
  Stream<Subscription?> watchSubscription(String uid) =>
      store.watch(() => subscriptions[uid]);

  @override
  Stream<List<PaymentRecord>> watchMyPayments(String uid) =>
      store.watch(() => payments.values.where((p) => p.uid == uid).toList());

  @override
  Stream<List<PaymentRecord>> watchAllPayments() =>
      store.watch(() => payments.values.toList());
}
