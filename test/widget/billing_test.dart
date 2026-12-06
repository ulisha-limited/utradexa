import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/billing.dart';
import 'package:utrade/models/plan.dart';
import 'package:utrade/models/user_profile.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_billing.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  emailVerified: true,
);

const _admin = AppUser(
  uid: 'admin1',
  email: 'paulelite606@gmail.com',
  emailVerified: true,
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _openPlans(WidgetTester tester) async {
  await tester.tap(find.text('Profile'));
  await tester.pumpAndSettle();
  await _tap(tester, find.textContaining('Plan: '));
}

void main() {
  testWidgets('subscribing opens checkout and confirms the payment', (
    tester,
  ) async {
    final trade = seededTrade();
    for (final p in DefaultPlans.all) {
      trade.plans[p.id] = p;
    }
    final billing = FakeBillingRepository(
      trade,
      settings: FakeBillingRepository.readyPaystack(),
    );
    final opened = <Uri>[];
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(1280, 1100),
      trade: trade,
      billing: billing,
      urlOpener: (url, {required sameTab}) async {
        opened.add(url);
        return true;
      },
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openPlans(tester);

    expect(find.text('Plans & Billing'), findsOneWidget);
    await _tap(tester, find.text('Subscribe · NGN 25,000 / month'));

    expect(billing.checkouts.single.planId, 'pro');
    expect(billing.checkouts.single.provider, PaymentProvider.paystack);
    expect(opened.single.toString(), 'https://checkout.test/ref-1');
    // Mobile flow: waits on the confirmation screen, then verifies.
    expect(find.text('Complete your payment'), findsOneWidget);
    await _tap(tester, find.text('I\'ve Paid, Check Now'));
    expect(find.text('Payment successful'), findsOneWidget);
  });

  testWidgets('declined payments are reported', (tester) async {
    final trade = seededTrade();
    for (final p in DefaultPlans.all) {
      trade.plans[p.id] = p;
    }
    final billing = FakeBillingRepository(
      trade,
      settings: FakeBillingRepository.readyPaystack(),
    )..nextStatus = PaymentStatus.failed;
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(1280, 1100),
      trade: trade,
      billing: billing,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openPlans(tester);
    await _tap(tester, find.text('Subscribe · NGN 75,000 / month'));
    await _tap(tester, find.text('I\'ve Paid, Check Now'));
    expect(find.text('Payment not completed'), findsOneWidget);
  });

  testWidgets('without a payment provider plans can only be requested', (
    tester,
  ) async {
    final trade = seededTrade();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(390, 1600),
      trade: trade,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openPlans(tester);
    expect(find.textContaining('Subscribe'), findsNothing);
    await _tap(tester, find.text('Request Pro'));
    expect(trade.planRequests['u1']!.requestedPlanId, 'pro');
  });

  testWidgets('active subscriptions show their end date and offer Renew', (
    tester,
  ) async {
    final trade = seededTrade()
      ..profiles['u1'] = const UserProfile(
        uid: 'u1',
        role: UserRole.buyer,
        fullName: 'Amara Okafor',
        email: FakeAuthRepository.email,
        country: 'Ghana',
        planId: 'pro',
      );
    for (final p in DefaultPlans.all) {
      trade.plans[p.id] = p;
    }
    final billing = FakeBillingRepository(
      trade,
      settings: FakeBillingRepository.readyPaystack(),
    );
    billing.subscriptions['u1'] = Subscription(
      planId: 'pro',
      planName: 'Pro',
      active: true,
      periodEnd: DateTime.now().add(const Duration(days: 20)),
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(1280, 1100),
      trade: trade,
      billing: billing,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _openPlans(tester);
    expect(find.textContaining('Active until'), findsOneWidget);
    expect(find.text('Renew · NGN 25,000 / month'), findsOneWidget);
    expect(find.text('Included when your plan ends'), findsOneWidget);
  });

  testWidgets('admin connects Paystack in Settings', (tester) async {
    final trade = seededTrade()
      ..profiles['admin1'] = const UserProfile(
        uid: 'admin1',
        role: UserRole.buyer,
        fullName: 'Paul',
        email: 'paulelite606@gmail.com',
        country: 'Nigeria',
      );
    final billing = FakeBillingRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(1280, 1400),
      trade: trade,
      billing: billing,
      auth: FakeAuthRepository(signedIn: _admin),
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Admin dashboard'));
    await _tap(tester, find.text('Settings').first);

    expect(find.text('Payment providers'), findsOneWidget);
    // Switch Paystack on.
    await _tap(tester, find.byType(Switch).first);
    // Saving without a secret is refused.
    await _tap(tester, find.text('Save Payment Settings'));
    expect(
      find.text('Paystack is switched on but has no secret key.'),
      findsOneWidget,
    );

    final secret = find.descendant(
      of: find
          .ancestor(
            of: find.text('Secret key').first,
            matching: find.byType(Column),
          )
          .first,
      matching: find.byType(TextField),
    );
    await tester.enterText(secret, 'sk_test_abcdef123456');
    await _tap(tester, find.text('Save Payment Settings'));

    expect(billing.secrets['paystack'], 'sk_test_abcdef123456');
    expect(billing.settings.paystack.enabled, isTrue);
    expect(billing.settings.paystack.secretHint, '•••• 3456');
    expect(find.text('Connected'), findsOneWidget);
  });
}
