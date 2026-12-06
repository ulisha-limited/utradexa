import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/core/router/app_router.dart';
import 'package:utrade/features/admin/widgets/admin_common.dart';
import 'package:utrade/features/home/widgets/product_card.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/plan.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/user_profile.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_verification.dart';
import 'package:utrade/models/verification.dart';
import 'package:utrade/models/usage.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/marketplace_fixtures.dart';
import '../helpers/test_app.dart';

const _wide = Size(1280, 1000);
const _phone = Size(390, 900);

const _superAdmin = AppUser(
  uid: 'admin1',
  email: 'paulelite606@gmail.com',
  displayName: 'Paul',
  emailVerified: true,
);

const _superProfile = UserProfile(
  uid: 'admin1',
  role: UserRole.buyer,
  fullName: 'Paul',
  email: 'paulelite606@gmail.com',
  country: 'Nigeria',
);

FakeTradeRepository _store() {
  final t = seededTrade()..profiles['admin1'] = _superProfile;
  addSupplier(t);
  return t;
}

Future<void> _openAdmin(WidgetTester tester) async {
  await tester.tap(find.text('Profile'));
  await tester.pumpAndSettle();
  final tile = find.text('Admin dashboard');
  if (tile.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      tile,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
}

Future<void> _section(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('super-admin sees the dashboard with live counts', (
    tester,
  ) async {
    final trade = _store();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _wide,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);

    expect(find.text('Admin · Overview'), findsOneWidget);
    // 3 members (Amara, supplier, admin), 1 pending supplier.
    final members = find.ancestor(
      of: find.text('Members').last,
      matching: find.byType(StatCard),
    );
    expect(
      find.descendant(of: members, matching: find.text('3')),
      findsOneWidget,
    );
    expect(find.text('Awaiting verification'), findsOneWidget);
  });

  testWidgets('unverified email or other accounts are not admins', (
    tester,
  ) async {
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: _store(),
      auth: FakeAuthRepository(
        signedIn: const AppUser(
          uid: 'admin1',
          email: 'paulelite606@gmail.com',
          emailVerified: false,
        ),
      ),
    );
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Admin dashboard'), findsNothing);
  });

  testWidgets('non-admins opening /admin see "Admins only"', (tester) async {
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: _store(),
      auth: FakeAuthRepository(
        signedIn: const AppUser(uid: 'u1', email: FakeAuthRepository.email),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    // Navigate directly, as a URL would.
    final router = container.read(appRouterProvider);
    unawaited(router.push('/admin'));
    await tester.pumpAndSettle();
    expect(find.text('Admins only'), findsOneWidget);
  });

  testWidgets('verifying a supplier updates its status and logs it', (
    tester,
  ) async {
    final trade = _store();
    trade.suppliers['s1'] = trade.suppliers['s1']!.copyWith(
      verificationStatus: VerificationStatus.pending,
    );
    final verification = FakeVerificationRepository(trade)
      ..records['s1'] = SupplierVerification(
        uid: 's1',
        legalName: 'Lagos Agro Exports Ltd',
        registrationNumber: 'RC 1234567',
        address: '12 Marina, Lagos',
        country: 'Nigeria',
        representativeName: 'Tunde Bello',
        representativeRole: 'Director',
        idType: IdType.passport,
        documents: {
          for (final k in SupplierVerification.requiredFor(IdType.passport))
            k: VerificationDoc(
              path: 'verification_docs/s1/${k.name}.pdf',
              url: 'https://example.test/${k.name}.pdf',
              name: '${k.name}.pdf',
              contentType: 'application/pdf',
            ),
        },
      );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _wide,
      trade: trade,
      verification: verification,
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);
    await _section(tester, 'Verification');

    expect(find.text('Lagos Agro Exports'), findsOneWidget);
    expect(find.textContaining('RC 1234567'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Review'));
    expect(find.text('Verify Lagos Agro Exports'), findsOneWidget);
    expect(find.text('Business registration certificate'), findsOneWidget);
    await _tap(tester, find.text('Approve'));

    expect(
      trade.suppliers['s1']!.verificationStatus,
      VerificationStatus.verified,
    );
    expect(
      verification.records['s1']!.status,
      VerificationRequestStatus.approved,
    );
  });

  testWidgets('suspend a member, assign a plan and grant admin', (
    tester,
  ) async {
    final trade = _store();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _wide,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);
    await _section(tester, 'Members');

    await _tap(tester, find.text('Okafor Foods'));
    await _tap(tester, find.text('Pro'));
    expect(trade.profiles['u1']!.planId, 'pro');

    await _tap(tester, find.text('Okafor Foods'));
    await _tap(tester, find.widgetWithText(TextButton, 'Suspend Member'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Suspend'));
    expect(trade.profiles['u1']!.isSuspended, isTrue);
    expect(find.text('Suspended'), findsWidgets);

    await _tap(tester, find.text('Okafor Foods'));
    await _tap(tester, find.widgetWithText(TextButton, 'Make Admin'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Make Admin'));
    expect(trade.admins.containsKey('u1'), isTrue);
    expect(trade.logs, hasLength(3));
  });

  testWidgets('hiding a product from the dashboard', (tester) async {
    final trade = _store();
    trade.products['p1'] = Product(
      id: 'p1',
      name: 'Counterfeit Widgets',
      description: 'Reported listing',
      categoryId: 'cat-industrial-products',
      supplierId: 's1',
      country: 'Nigeria',
      unit: 'Per Piece',
      imageUrl: '',
      isVerified: false,
      createdAt: DateTime.utc(2026, 11, 23),
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _wide,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);
    await _section(tester, 'Products');
    await _tap(tester, find.widgetWithText(TextButton, 'Hide'));
    expect(trade.products['p1']!.isActive, isFalse);
  });

  testWidgets('seed plans, then approve a member\'s upgrade request', (
    tester,
  ) async {
    final trade = _store();
    await trade.requestPlan(
      PlanRequest(
        uid: 's1',
        memberName: 'Lagos Agro Exports',
        email: 's1@supplier.test',
        currentPlanId: 'free',
        requestedPlanId: 'premium',
        createdAt: DateTime.now(),
      ),
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _wide,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);
    await _section(tester, 'Plans');

    await _tap(tester, find.text('Create Default Plans'));
    expect(trade.plans.keys, containsAll(['free', 'pro', 'premium']));

    expect(find.textContaining('Freemium → Premium'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Approve'));
    expect(trade.profiles['s1']!.planId, 'premium');
    expect(trade.suppliers['s1']!.planId, 'premium');
    expect(trade.planRequests['s1']!.status, PlanRequestStatus.approved);
  });

  testWidgets('dashboard works on a phone via the drawer', (tester) async {
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _phone,
      trade: _store(),
      auth: FakeAuthRepository(signedIn: _superAdmin),
    );
    await _openAdmin(tester);
    expect(find.text('Overview'), findsWidgets);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activity Log'));
    await tester.pumpAndSettle();
    expect(find.text('No admin activity yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Members and plans', () {
    testWidgets('member requests an upgrade from the Plans page', (
      tester,
    ) async {
      final trade = _store();
      await pumpUTradeApp(
        tester,
        onboarded: true,
        size: const Size(390, 1600),
        trade: trade,
        auth: FakeAuthRepository(
          signedIn: const AppUser(uid: 'u1', email: FakeAuthRepository.email),
        ),
      );
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Plan: Freemium'));
      expect(find.text('Current plan: Freemium'), findsOneWidget);

      await _tap(tester, find.text('Request Pro'));
      expect(trade.planRequests['u1']!.requestedPlanId, 'pro');
      expect(find.text('Requested'), findsOneWidget);
    });

    testWidgets('Freemium allows 2 new products a month', (tester) async {
      final trade = _store();
      final now = DateTime.now();
      trade.usage['s1'] = UsageCounters(
        productMonth: UsageCounters.monthKey(now),
        productsThisMonth: 2,
      );
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(
          signedIn: const AppUser(uid: 's1', email: 's1@supplier.test'),
        ),
      );
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Add Product').last);
      expect(find.text('Plan limit reached'), findsOneWidget);
      expect(find.textContaining('2 new products per month'), findsOneWidget);
    });
    testWidgets('premium suppliers are listed first with a Featured badge', (
      tester,
    ) async {
      // Older than every fixture product, so only its plan can put it first.
      final trade = withMarketplaceFixtures(_store());
      trade.suppliers['s1'] = const Supplier(
        id: 's1',
        name: 'Lagos Agro Exports',
        country: 'Nigeria',
        verificationStatus: VerificationStatus.pending,
        planId: 'premium',
      );
      trade.products['p1'] = Product(
        id: 'p1',
        name: 'Premium Cocoa Beans',
        description: 'x',
        categoryId: 'cat-agriculture-food',
        supplierId: 's1',
        country: 'Nigeria',
        unit: 'Per Metric Tonne',
        imageUrl: '',
        isVerified: false,
        createdAt: DateTime.utc(2026),
      );
      await pumpUTradeApp(tester, onboarded: true, trade: trade);
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('FEATURED'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ProductCard).first,
          matching: find.text('Premium Cocoa Beans'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('suspended members see a banner and are blocked', (
      tester,
    ) async {
      final trade = _store();
      trade.profiles['u1'] = const UserProfile(
        uid: 'u1',
        role: UserRole.buyer,
        fullName: 'Amara Okafor',
        email: FakeAuthRepository.email,
        country: 'Ghana',
        companyName: 'Okafor Foods',
        status: AccountStatus.suspended,
      );
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(
          signedIn: const AppUser(uid: 'u1', email: FakeAuthRepository.email),
        ),
      );
      expect(find.textContaining('Your account is suspended'), findsOneWidget);
    });
  });
}
