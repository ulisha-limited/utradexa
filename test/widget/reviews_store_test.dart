import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/deal.dart';
import 'package:utrade/models/quote.dart';
import 'package:utrade/models/review.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_deals.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/fake_reviews.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);
const _b = ChatParty(uid: 'u1', name: 'Okafor Foods');
const _s = ChatParty(uid: 's1', name: 'Lagos Agro Exports');

Future<void> _go(WidgetTester tester, String path) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path),
  );
  await tester.pumpAndSettle();
}

/// A completed deal between u1 (buyer) and s1 (supplier).
Future<(FakeTradeRepository, FakeDealRepository, String)> _completed() async {
  final trade = seededTrade();
  addSupplier(trade);
  final deals = FakeDealRepository(trade);
  final q = Quote(
    id: 'rfq-1_s1',
    rfqId: 'rfq-1',
    rfqTitle: 'Raw Cashew Nuts',
    buyerId: 'u1',
    supplierId: 's1',
    supplierName: 'Lagos Agro Exports',
    price: 'USD 1,150 / MT',
    leadTime: '3 weeks',
    message: '',
    createdAt: DateTime.utc(2026, 11, 20),
  );
  trade.quotes[q.id] = q;
  final id = await deals.acceptQuote(q, buyer: _b);
  for (final by in [_s, _b, _s, _s, _b]) {
    await deals.advance(deals.deals[id]!, by: by);
  }
  return (trade, deals, id);
}

void main() {
  testWidgets('buyer rates the supplier after a completed deal', (
    tester,
  ) async {
    final (trade, deals, id) = await _completed();
    expect(deals.deals[id]!.status, DealStatus.completed);
    final reviews = FakeReviewRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      deals: deals,
      reviews: reviews,
      size: const Size(390, 1800),
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _go(tester, '/deal/$id');

    expect(
      find.text('How was trading with Lagos Agro Exports?'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('5 stars: Excellent'));
    await tester.pumpAndSettle();
    expect(find.text('Excellent'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Great quality.');
    final submit = find.text('Submit Review');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    final review = reviews.reviews[id]!;
    expect(review.rating, 5);
    expect(review.comment, 'Great quality.');
    expect(trade.suppliers['s1']!.ratingCount, 1);
    expect(find.text('Your review'), findsOneWidget);
  });

  testWidgets('storefront shows rating, products and reviews', (tester) async {
    final trade = marketplaceTrade();
    addSupplier(trade);
    final reviews = FakeReviewRepository(trade);
    await reviews.submit(
      Review(
        dealId: 'd1',
        supplierId: 's1',
        buyerId: 'u1',
        buyerName: 'Okafor Foods',
        rating: 4,
        comment: 'On time and as described.',
        dealTitle: 'Cashew',
        createdAt: DateTime.utc(2026, 12),
      ),
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      reviews: reviews,
      size: const Size(390, 2400),
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await _go(tester, '/supplier/s1');

    expect(find.text('Lagos Agro Exports'), findsWidgets);
    expect(find.text('4.0'), findsOneWidget);
    expect(find.text('1 review'), findsOneWidget);
    expect(find.text('On time and as described.'), findsOneWidget);
    expect(find.text('Message Supplier'), findsOneWidget);
  });

  testWidgets('members can switch email alerts off', (tester) async {
    final trade = seededTrade();
    final notifications = FakeNotificationRepository(trade);
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      notifications: notifications,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Email alerts'), findsOneWidget);
    await tester.tap(
      find.ancestor(
        of: find.text('Email alerts'),
        matching: find.byType(SwitchListTile),
      ),
    );
    await tester.pumpAndSettle();
    expect(notifications.emailDisabled, contains('u1'));
  });
}
