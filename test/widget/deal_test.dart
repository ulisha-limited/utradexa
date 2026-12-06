import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/features/deals/screens/deal_screen.dart';
import 'package:utrade/features/messages/widgets/chat_widgets.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/deal.dart';
import 'package:utrade/models/quote.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:utrade/app.dart';

import '../helpers/fake_ai.dart';
import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_deals.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/test_app.dart';

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);
const _supplier = AppUser(uid: 's1', email: 's1@supplier.test');
const _buyerParty = ChatParty(uid: 'u1', name: 'Okafor Foods');
const _supplierParty = ChatParty(uid: 's1', name: 'Lagos Agro Exports');

Quote _quote() => Quote(
  id: Quote.idFor('rfq-1', 's1'),
  rfqId: 'rfq-1',
  rfqTitle: 'Raw Cashew Nuts',
  buyerId: 'u1',
  supplierId: 's1',
  supplierName: 'Lagos Agro Exports',
  price: 'USD 1,150 / MT FOB',
  leadTime: '3 weeks',
  message: '',
  createdAt: DateTime.utc(2026, 11, 20),
);

/// A trade store with a buyer, a supplier and an accepted deal.
Future<(FakeTradeRepository, FakeDealRepository, String)> _withDeal() async {
  final trade = seededTrade();
  addSupplier(trade);
  final deals = FakeDealRepository(trade);
  trade.quotes[_quote().id] = _quote();
  final id = await deals.acceptQuote(_quote(), buyer: _buyerParty);
  return (trade, deals, id);
}

Future<void> _openDeal(
  WidgetTester tester,
  FakeTradeRepository trade,
  FakeDealRepository deals,
  String id, {
  required AppUser user,
  Size size = const Size(390, 1400),
}) async {
  await pumpUTradeApp(
    tester,
    onboarded: true,
    trade: trade,
    deals: deals,
    size: size,
    auth: FakeAuthRepository(signedIn: user),
  );
  await tester.tap(find.text('Profile').last);
  await tester.pumpAndSettle();
  final tile = find.text('My deals');
  await tester.ensureVisible(tile);
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Raw Cashew Nuts').first);
  await tester.pumpAndSettle();
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  final f = find.text(label);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('Deal model', () {
    test('stages alternate between supplier and buyer', () {
      final d = Deal(
        id: 'q',
        rfqId: 'r',
        title: 'T',
        price: 'P',
        leadTime: 'L',
        buyerId: 'b',
        buyerName: 'B',
        supplierId: 's',
        supplierName: 'S',
        createdAt: DateTime(2026),
      );
      expect(d.nextStage, DealStage.proforma);
      expect(d.isTurnOf('s'), isTrue);
      expect(d.isTurnOf('b'), isFalse);
      final paid = d.copyWith(stage: DealStage.proforma);
      expect(paid.isTurnOf('b'), isTrue, reason: 'buyer pays');
      final shipped = d.copyWith(stage: DealStage.shipped);
      expect(
        shipped.canCancel,
        isFalse,
        reason: 'no cancelling after shipping',
      );
      expect(shipped.isTurnOf('b'), isTrue, reason: 'buyer confirms delivery');
      final done = d.copyWith(
        stage: DealStage.delivered,
        status: DealStatus.completed,
      );
      expect(done.nextStage, isNull);
      expect(done.progress, 1);
      expect(d.conversationId, 'b_s');
    });

    test('parses Firestore data', () {
      final d = Deal.fromJson('q', {
        'title': 'Sesame',
        'buyer_id': 'b',
        'supplier_id': 's',
        'stage': 2,
        'status': 'active',
        'steps': {
          '2': {'at': DateTime.utc(2026, 11, 24), 'by': 'b', 'note': 'TT-991'},
        },
      });
      expect(d.stage, DealStage.deposit);
      expect(d.steps[DealStage.deposit]!.note, 'TT-991');
    });
  });

  test('foreign-language detection for the Translate link', () {
    expect(looksForeign('Bonjour, quel est votre meilleur prix FOB ?'), isTrue);
    expect(looksForeign('مرحبا، ما هو السعر؟'), isTrue);
    expect(looksForeign('What is your best price?'), isFalse);
    expect(looksForeign('Ok'), isFalse);
    expect(preferredLanguage('fr'), 'French');
    expect(preferredLanguage('xx'), 'English');
  });

  testWidgets('supplier and buyer take turns until the deal completes', (
    tester,
  ) async {
    final (trade, deals, id) = await _withDeal();
    await _openDeal(tester, trade, deals, id, user: _supplier);

    expect(find.text('Deal Room'), findsOneWidget);
    expect(find.text('Your turn'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'PI-2041');
    await _tapButton(tester, 'Mark proforma invoice sent');
    expect(deals.deals[id]!.stage, DealStage.proforma);
    expect(deals.deals[id]!.steps[DealStage.proforma]!.note, 'PI-2041');
    // Now it's the buyer's turn.
    expect(find.text('Waiting for Okafor Foods'), findsOneWidget);
    final chat = trade.messages[Conversation.idFor('u1', 's1')]!;
    expect(chat.last.kind, MessageKind.deal);
    expect(chat.last.text, 'Proforma invoice sent. Ref: PI-2041');

    // Remaining steps, alternating sides (outside the UI).
    await deals.advance(deals.deals[id]!, by: _buyerParty, note: 'TT-77');
    await deals.advance(deals.deals[id]!, by: _supplierParty);
    await deals.advance(deals.deals[id]!, by: _supplierParty, note: 'MSKU1');
    await tester.pumpAndSettle();
    expect(find.text('Waiting for Okafor Foods'), findsOneWidget);
    expect(find.textContaining('Ref: MSKU1'), findsOneWidget);

    await deals.advance(deals.deals[id]!, by: _buyerParty);
    await tester.pumpAndSettle();
    expect(deals.deals[id]!.status, DealStatus.completed);
    expect(find.text('Deal completed'), findsOneWidget);
  });

  testWidgets('a member can\'t confirm the other side\'s step', (tester) async {
    final (trade, deals, id) = await _withDeal();
    await _openDeal(tester, trade, deals, id, user: _buyer);
    expect(find.text('Waiting for Lagos Agro Exports'), findsOneWidget);
    expect(find.text('Mark proforma invoice sent'), findsNothing);
    expect(
      () => deals.advance(deals.deals[id]!, by: _buyerParty),
      throwsA(anything),
    );
  });

  testWidgets('documents are shared into the deal room', (tester) async {
    final (trade, deals, id) = await _withDeal();
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390, 1400) * 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...testOverrides(
            await mockPreferences({onboardingKey: true}),
            trade: trade,
            deals: deals,
            auth: FakeAuthRepository(signedIn: _supplier),
          ),
          dealFilePickerProvider.overrideWithValue(
            () async => (
              name: 'PI-2041.pdf',
              bytes: Uint8List(8),
              contentType: 'application/pdf',
            ),
          ),
        ],
        child: const UTradeApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('My deals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My deals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raw Cashew Nuts').first);
    await tester.pumpAndSettle();

    await _tapButton(tester, 'Add');
    await tester.tap(find.text('Proforma invoice').last);
    await tester.pumpAndSettle();
    expect(deals.documents[id]!.single.name, 'PI-2041.pdf');
    expect(deals.documents[id]!.single.kind, DealDocumentKind.proforma);
    expect(find.text('PI-2041.pdf'), findsOneWidget);
  });

  testWidgets('either side can cancel before shipping', (tester) async {
    final (trade, deals, id) = await _withDeal();
    await _openDeal(tester, trade, deals, id, user: _buyer);
    await _tapButton(tester, 'Cancel deal');
    await tester.enterText(find.byType(TextField).last, 'Changed supplier');
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel deal'));
    await tester.pumpAndSettle();
    expect(deals.deals[id]!.status, DealStatus.cancelled);
    expect(deals.deals[id]!.cancelReason, 'Changed supplier');
    expect(find.text('Deal cancelled'), findsWidgets);
  });

  testWidgets('chat shows the deal banner, update cards and translation', (
    tester,
  ) async {
    final (trade, deals, _) = await _withDeal();
    await trade.sendMessage(
      from: _supplierParty,
      to: _buyerParty,
      text: 'Bonjour, quel est votre port de livraison ?',
    );
    final ai = FakeAiRepository();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      deals: deals,
      ai: ai,
      auth: FakeAuthRepository(signedIn: _supplier),
    );
    await tester.tap(find.text('Messages').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Okafor Foods').first);
    await tester.pumpAndSettle();

    // Banner: it's the supplier's turn.
    expect(find.text('Deal: Raw Cashew Nuts'), findsOneWidget);
    expect(find.text('Your turn: Mark proforma invoice sent'), findsOneWidget);
    expect(find.text('Quotation accepted. Deal room opened.'), findsOneWidget);
  });

  testWidgets('incoming foreign text offers translation', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    await trade.sendMessage(
      from: _supplierParty,
      to: _buyerParty,
      text: 'Bonjour, quel est votre port de livraison ?',
    );
    final ai = FakeAiRepository();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      trade: trade,
      ai: ai,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    await tester.tap(find.text('Messages').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagos Agro Exports').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    expect(ai.calls.single, startsWith('translate:Bonjour'));
    expect(
      find.text('[English] Bonjour, quel est votre port de livraison ?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Translated from French · Show original'));
    await tester.pumpAndSettle();
    expect(
      find.text('Bonjour, quel est votre port de livraison ?'),
      findsOneWidget,
    );
  });
}
