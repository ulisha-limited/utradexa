import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/quote.dart';
import 'package:utrade/models/supplier.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/test_app.dart';

const _tall = Size(390, 1400);

const _supplierUser = AppUser(
  uid: 's1',
  email: 's1@supplier.test',
  displayName: 'Tunde Bello',
  emailVerified: true,
);

const _buyerUser = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);

/// The text field under a form label (labels of optional fields end with
/// "(optional)").
Finder _field(String label) {
  final labelText = find.byWidgetPredicate((w) {
    if (w is! Text) return false;
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    return text == label || text == '$label  (optional)';
  });
  return find.descendant(
    of: find.ancestor(of: labelText, matching: find.byType(Column)).first,
    matching: find.byType(TextFormField),
  );
}

Finder _unreadBadge(String count) =>
    find.descendant(of: find.byType(Badge), matching: find.text(count));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) =>
    _tap(tester, find.text(text).last);

Future<void> _pick(WidgetTester tester, String hint, String option) async {
  await _tap(
    tester,
    find.ancestor(
      of: find.text(hint),
      matching: find.byType(DropdownButtonFormField<String>),
    ),
  );
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Product _liveProduct({String id = 'prd-live', bool active = true}) => Product(
  id: id,
  name: 'Raw Cashew Nuts',
  description: 'W320 grade raw cashew nuts, sun dried, jute bags.',
  categoryId: 'cat-agriculture-food',
  supplierId: 's1',
  country: 'Nigeria',
  unit: 'Per Metric Tonne',
  imageUrl: '',
  isVerified: false,
  createdAt: DateTime.utc(2026, 11, 23),
  minOrder: '20 MT',
  isActive: active,
);

BuyingRequest _liveRequest() => BuyingRequest(
  id: 'rfq-live',
  productName: 'Hibiscus Flowers',
  quantity: '40 Metric Tonnes',
  destination: 'Mexico',
  buyerLocation: 'Ghana',
  postedAt: DateTime.utc(2026, 11, 23),
  buyerId: 'u1',
  buyerName: 'Okafor Foods',
);

void main() {
  group('Supplier', () {
    testWidgets('adds a product with a photo; it appears in the marketplace', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: _tall,
        auth: FakeAuthRepository(signedIn: _supplierUser),
      );

      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('My Products'), findsOneWidget);
      expect(find.text('Lagos Agro Exports'), findsOneWidget);

      await _tapText(tester, 'Add Product');
      expect(find.text('Add Product'), findsWidgets);

      await _tapText(tester, 'Publish Product');
      expect(find.text('Enter the product name.'), findsOneWidget);
      expect(find.text('Select a category.'), findsOneWidget);

      await tester.enterText(_field('Product name'), 'Dried Ginger');
      await _pick(tester, 'Select a category', 'Agriculture & Food');
      await tester.enterText(
        _field('Description'),
        'Split dried ginger, low fibre, export grade, 25kg bags.',
      );
      await tester.enterText(_field('Minimum order'), '10 MT');
      await _pick(tester, 'Select a unit', 'Per Metric Tonne');
      await _tap(tester, find.widgetWithText(FilledButton, 'Publish Product'));

      expect(find.text('Product listed on U-TRADE'), findsOneWidget);
      final saved = trade.products.values.single;
      expect(saved.name, 'Dried Ginger');
      expect(saved.supplierId, 's1');
      expect(saved.country, 'Nigeria', reason: 'defaults to company country');
      expect(saved.minOrder, '10 MT');
      expect(saved.isVerified, isFalse);
      expect(find.text('Dried Ginger'), findsOneWidget);

      // The new listing appears on Home.
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Dried Ginger'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Dried Ginger'), findsOneWidget);
    });

    testWidgets('hides and deletes a product', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.products['prd-live'] = _liveProduct();
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _supplierUser),
      );
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Product actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide from buyers'));
      await tester.pumpAndSettle();
      expect(trade.products['prd-live']!.isActive, isFalse);
      expect(find.text('Hidden'), findsOneWidget);

      await tester.tap(find.byTooltip('Product actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(trade.products, isEmpty);
      expect(find.text('No products yet'), findsOneWidget);
    });

    testWidgets('quotes on an open request; buyer sees it in Messages', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.requests['rfq-live'] = _liveRequest();
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: _tall,
        auth: FakeAuthRepository(signedIn: _supplierUser),
      );

      // Phones reach buying requests from Home/Profile (no RFQs tab).
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/rfqs');
      await tester.pumpAndSettle();
      expect(find.text('Open Requests'), findsOneWidget);
      expect(find.text('Hibiscus Flowers'), findsOneWidget);

      await _tapText(tester, 'Send Quotation');
      await tester.enterText(_field('Price and terms'), 'USD 1,900 / MT FOB');
      await tester.enterText(_field('Lead time'), '3 weeks');
      await tester.enterText(
        _field('Message to the buyer'),
        'Grade A, cleaned and sorted.',
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Send Quotation'));

      final quote = trade.quotes[Quote.idFor('rfq-live', 's1')]!;
      expect(quote.price, 'USD 1,900 / MT FOB');
      expect(quote.supplierName, 'Lagos Agro Exports');
      expect(quote.buyerId, 'u1');
      expect(find.text('You quoted on this'), findsOneWidget);

      final thread = trade.conversations[Conversation.idFor('s1', 'u1')]!;
      expect(thread.isUnreadFor('u1'), isTrue);
      expect(trade.messages[thread.id]!.single.kind, MessageKind.quote);

      // "My Quotations" lists it as awaiting the buyer.
      await tester.tap(find.text('My Quotations'));
      await tester.pumpAndSettle();
      expect(find.text('Awaiting buyer'), findsOneWidget);
    });
  });

  group('Buyer', () {
    testWidgets('sends an enquiry on a live product and chats', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.products['prd-live'] = _liveProduct();
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: _tall,
        auth: FakeAuthRepository(signedIn: _buyerUser),
      );

      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text('Raw Cashew Nuts'),
        matching: find.byType(Material),
      );
      await _tap(
        tester,
        find.descendant(of: card.first, matching: find.text('Request a Quote')),
      );
      expect(find.text('Send Enquiry'), findsOneWidget);

      await tester.enterText(_field('Quantity'), '60 MT');
      await _tapText(tester, 'Send Enquiry');

      // Lands in the conversation with the supplier.
      expect(find.text('Lagos Agro Exports'), findsWidgets);
      expect(find.text('ENQUIRY'), findsOneWidget);
      final id = Conversation.idFor('u1', 's1');
      final sent = trade.messages[id]!.single;
      expect(sent.kind, MessageKind.inquiry);
      expect(sent.meta['Quantity'], '60 MT');
      expect(sent.meta['Destination'], 'Ghana');

      await tester.enterText(find.byType(TextField).last, 'Can you ship CIF?');
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(find.text('Can you ship CIF?'), findsOneWidget);
      expect(trade.messages[id], hasLength(2));
    });

    testWidgets('posts a request, then accepts a quotation', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: _tall,
        auth: FakeAuthRepository(signedIn: _buyerUser),
      );

      // Phones reach buying requests from Home/Profile (no RFQs tab).
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/rfqs');
      await tester.pumpAndSettle();
      expect(find.text('Post your first request'), findsOneWidget);

      await _tapText(tester, 'Post Request');
      await tester.enterText(_field('Product needed'), 'Shea Butter');
      await tester.enterText(_field('Quantity'), '12 MT');
      await _tapText(tester, 'Publish Request');

      final request = trade.requests.values.single;
      expect(request.productName, 'Shea Butter');
      expect(request.buyerId, 'u1');
      expect(request.buyerName, 'Okafor Foods');
      expect(request.destination, 'Ghana', reason: 'defaults to country');
      expect(find.text('Shea Butter'), findsOneWidget);

      // A supplier quotes (outside the UI).
      await trade.submitQuote(
        Quote(
          id: '',
          rfqId: request.id,
          rfqTitle: request.productName,
          buyerId: 'u1',
          supplierId: 's1',
          supplierName: 'Lagos Agro Exports',
          price: 'USD 2,400 / MT CIF Tema',
          leadTime: '2 weeks',
          message: 'Unrefined grade A.',
          createdAt: DateTime.now(),
        ),
        buyerName: 'Okafor Foods',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 quotation received'), findsOneWidget);

      await _tapText(tester, 'Manage Request');
      expect(find.text('USD 2,400 / MT CIF Tema'), findsOneWidget);
      await _tapText(tester, 'Accept');
      // Accepting asks first, then opens the deal room.
      await _tapText(tester, 'Accept & open deal');
      expect(
        trade.quotes[Quote.idFor(request.id, 's1')]!.status,
        QuoteStatus.accepted,
      );
      expect(find.text('Deal Room'), findsOneWidget);
      expect(find.text('Waiting for Lagos Agro Exports'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Open Deal Room'), findsOneWidget);

      await _tapText(tester, 'Close Request');
      expect(trade.requests[request.id]!.status, RequestStatus.closed);
    });

    testWidgets('unread messages show a badge on the Messages tab', (
      tester,
    ) async {
      final trade = seededTrade();
      addSupplier(trade);
      await trade.sendMessage(
        from: const ChatParty(uid: 's1', name: 'Lagos Agro Exports'),
        to: const ChatParty(uid: 'u1', name: 'Okafor Foods'),
        text: 'Hello from Lagos',
      );
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _buyerUser),
      );
      expect(_unreadBadge('1'), findsWidgets);

      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lagos Agro Exports'));
      await tester.pumpAndSettle();
      expect(find.text('Hello from Lagos'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_unreadBadge('1'), findsNothing);
    });

    testWidgets('becomes a supplier from Profile', (tester) async {
      final trade = seededTrade();
      await pumpUTradeApp(
        tester,
        onboarded: true,
        trade: trade,
        size: _tall,
        auth: FakeAuthRepository(signedIn: _buyerUser),
      );
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Buyer account'), findsOneWidget);

      await _tapText(tester, 'Become a supplier');
      await _tapText(tester, 'Set Up Company Profile');
      expect(_field('Company name'), findsOneWidget);
      await _pick(tester, 'Select your business type', 'Manufacturer');
      await _tapText(tester, 'Create Supplier Account');

      expect(trade.profiles['u1']!.isSupplier, isTrue);
      expect(trade.suppliers['u1']!.name, 'Okafor Foods');
      expect(
        trade.suppliers['u1']!.verificationStatus,
        VerificationStatus.unverified,
      );
      // Straight on to verification, which unlocks listing.
      expect(find.text('Business Verification'), findsOneWidget);
      expect(find.text('Your registered business'), findsOneWidget);
    });
  });

  group('Guest', () {
    testWidgets('is asked to sign in before enquiring', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.products['prd-live'] = _liveProduct();
      await pumpUTradeApp(tester, onboarded: true, trade: trade, size: _tall);

      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      final card = find.ancestor(
        of: find.text('Raw Cashew Nuts'),
        matching: find.byType(Material),
      );
      await _tap(
        tester,
        find.descendant(of: card.first, matching: find.text('Request a Quote')),
      );
      expect(find.text('Sign in to continue'), findsOneWidget);
      expect(trade.conversations, isEmpty);
    });

    testWidgets('hidden products are not shown to buyers', (tester) async {
      final trade = seededTrade();
      addSupplier(trade);
      trade.products['prd-live'] = _liveProduct(active: false);
      await pumpUTradeApp(tester, onboarded: true, trade: trade);
      await tester.tap(find.text('Products'));
      await tester.pumpAndSettle();
      expect(find.text('Raw Cashew Nuts'), findsNothing);
    });
  });

  test('fake repository keeps verification staff-controlled', () async {
    final trade = FakeTradeRepository();
    await trade.saveSupplier(
      const Supplier(
        id: 'x',
        name: 'Self Verified Ltd',
        country: 'Nigeria',
        verificationStatus: VerificationStatus.verified,
      ),
    );
    expect(
      trade.suppliers['x']!.verificationStatus,
      VerificationStatus.unverified,
    );
  });
}
