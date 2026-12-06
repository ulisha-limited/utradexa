import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/plan.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/usage.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);
const _supplier = AppUser(uid: 's1', email: 's1@supplier.test');

Product _product(String id, String supplierId) => Product(
  id: id,
  name: 'Cashew $id',
  description: 'Grade A',
  categoryId: 'cat-agriculture-food',
  supplierId: supplierId,
  country: 'Nigeria',
  unit: 'Per Metric Tonne',
  imageUrl: '',
  isVerified: true,
  createdAt: DateTime.utc(2026, 11, 1),
);

/// Counters as if [contacts] sellers / [uploads] products were used now.
UsageCounters _used({int contacts = 0, int uploads = 0}) {
  final now = DateTime.now();
  return UsageCounters(
    contactWeek: UsageCounters.weekKey(now),
    contactsThisWeek: contacts,
    productMonth: UsageCounters.monthKey(now),
    productsThisMonth: uploads,
  );
}

Future<void> _go(WidgetTester tester, String path) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Usage periods', () {
    test('weeks run Monday to Sunday (UTC)', () {
      final mon = DateTime.utc(2026, 11, 30); // a Monday
      final sun = DateTime.utc(2026, 12, 6, 23, 59);
      final nextMon = DateTime.utc(2026, 12, 7);
      expect(UsageCounters.weekKey(mon), UsageCounters.weekKey(sun));
      expect(UsageCounters.weekKey(nextMon), UsageCounters.weekKey(mon) + 1);
      expect(UsageCounters.nextWeekStart(mon), nextMon);
      expect(
        UsageCounters.nextMonthStart(DateTime.utc(2026, 12, 15)),
        DateTime.utc(2027),
      );
    });

    test('counters reset in a new period', () {
      final now = DateTime.now();
      final old = UsageCounters(
        contactWeek: UsageCounters.weekKey(now) - 1,
        contactsThisWeek: 2,
      );
      expect(old.contactsUsed(now), 0);
      expect(old.bumpContacts(now)['contacts_this_week'], 1);
    });

    test('Freemium is the default plan', () {
      expect(Plan.freeId, 'free');
      expect(DefaultPlans.free.name, 'Freemium');
      expect(DefaultPlans.free.maxProductsPerMonth, 2);
      expect(DefaultPlans.free.maxNewContactsPerWeek, 2);
      expect(DefaultPlans.pro.maxNewContactsPerWeek, isNull);
    });
  });

  group('Freemium buyer', () {
    testWidgets('contacting a third new seller in a week offers an upgrade', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade, uid: 's2', company: 'Accra Cocoa Co');
      trade.products['p-s2'] = _product('p-s2', 's2');
      trade.usage['u1'] = _used(contacts: 2);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: const Size(390, 1400),
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text('Cashew p-s2'),
        matching: find.byType(Material),
      );
      await tester.tap(
        find.descendant(of: card.first, matching: find.text('Request a Quote')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Weekly seller limit reached'), findsOneWidget);
      expect(find.text('See Plans'), findsOneWidget);
      expect(find.text('Send Enquiry'), findsNothing);
    });

    testWidgets('existing conversations stay open at the limit', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      await trade.sendMessage(
        from: const ChatParty(uid: 's1', name: 'Lagos Agro Exports'),
        to: const ChatParty(uid: 'u1', name: 'Okafor Foods'),
        text: 'Hello',
      );
      trade.usage['u1'] = _used(contacts: 2);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _go(tester, '/chat/${Conversation.idFor('u1', 's1')}');
      expect(find.text('Write a message…'), findsOneWidget);
      expect(find.text('Upgrade'), findsNothing);
    });

    testWidgets('a new seller chat counts once and shows what\'s left', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _go(tester, '/chat/${Conversation.idFor('u1', 's1')}');
      expect(
        find.text(
          'New seller: 2 of 2 new contacts left this week. Replies are '
          'unlimited.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).last, 'Hi there');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Second message');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(trade.usage['u1']!.contactsUsed(DateTime.now()), 1);
    });

    testWidgets('the composer is replaced once the allowance is used', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.usage['u1'] = _used(contacts: 2);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _go(tester, '/chat/${Conversation.idFor('u1', 's1')}');
      expect(find.text('Write a message…'), findsNothing);
      expect(find.text('Upgrade'), findsOneWidget);
    });
  });

  group('Freemium seller', () {
    testWidgets('shows uploads used and blocks the third this month', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.usage['s1'] = _used(uploads: 2);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: const Size(390, 1400),
        auth: FakeAuthRepository(signedIn: _supplier),
      );
      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();
      expect(find.text('Uploads this month: 2 of 2'), findsOneWidget);

      await _go(tester, '/product/new');
      expect(find.text('Plan limit reached'), findsOneWidget);
    });

    testWidgets('a new product uses one upload', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      await trade.saveProduct(_product('', 's1'));
      expect(trade.usage['s1']!.productsUsed(DateTime.now()), 1);
      // Editing doesn't count.
      final id = trade.products.keys.single;
      await trade.saveProduct(trade.products[id]!.copyWith(name: 'Renamed'));
      expect(trade.usage['s1']!.productsUsed(DateTime.now()), 1);
    });
  });
}
