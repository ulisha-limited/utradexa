// Renders many pages for UI review. Run:
//   flutter test test/screenshots/pages.dart --update-goldens
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:go_router/go_router.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/quote.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_deals.dart';
import '../helpers/fake_verification.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/verification.dart';
import 'package:utrade/models/deal.dart';
import '../helpers/test_app.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

const _buyer = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);
const _supplier = AppUser(uid: 's1', email: 's1@supplier.test');

Future<void> _icons() async {
  try {
    final l = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await l.load();
  } catch (_) {}
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('pages/$name.png'),
  );
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_icons);

  for (final (sz, size) in [('phone', _phone), ('desktop', _desktop)]) {
    testWidgets('profile guest $sz', (t) async {
      await pumpUTradeApp(t, onboarded: true, size: size);
      await _tab(t, 'Profile');
      await _shot(t, 'profile_guest_$sz');
    });
    testWidgets('profile member $sz', (t) async {
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _tab(t, 'Profile');
      await _shot(t, 'profile_member_$sz');
    });
    testWidgets('products empty $sz', (t) async {
      await pumpUTradeApp(t, onboarded: true, size: size);
      await _tab(t, 'Products');
      await _shot(t, 'products_$sz');
    });
    testWidgets('rfqs buyer $sz', (t) async {
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      GoRouter.of(t.element(find.byType(Scaffold).first)).go('/rfqs');
      await t.pumpAndSettle();
      await _shot(t, 'rfqs_buyer_$sz');
    });
    testWidgets('messages empty $sz', (t) async {
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _tab(t, 'Messages');
      await _shot(t, 'messages_$sz');
    });
    testWidgets('chat thread $sz', (t) async {
      final trade = seededTrade();
      addSupplier(trade);
      const s = ChatParty(uid: 's1', name: 'Lagos Agro Exports');
      const b = ChatParty(uid: 'u1', name: 'Okafor Foods');
      await trade.sendMessage(
        from: b,
        to: s,
        text: 'Looking for 60 MT of raw cashew nuts.',
        kind: MessageKind.inquiry,
        meta: const {'Quantity': '60 MT', 'Destination': 'Ghana'},
        subject: 'Raw Cashew Nuts',
      );
      await trade.sendMessage(from: s, to: b, text: 'Thanks for your enquiry!');
      await trade.sendMessage(
        from: s,
        to: b,
        text: 'Which port should we ship to?',
      );
      final id = await trade.sendMessage(
        from: b,
        to: s,
        text: 'Tema port, CIF please.',
      );
      await trade.markConversationRead(id, 's1');
      await trade.sendMessage(
        from: s,
        to: b,
        text: 'Noted. Quotation coming shortly.',
      );
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _buyer),
      );
      await _tab(t, 'Messages');
      await t.tap(find.text('Lagos Agro Exports').first);
      await _shot(t, 'chat_$sz');
    });
    for (final who in ['buyer', 'supplier']) {
      testWidgets('deal room $who $sz', (t) async {
        final trade = seededTrade();
        addSupplier(trade);
        final deals = FakeDealRepository(trade);
        const b = ChatParty(uid: 'u1', name: 'Okafor Foods');
        const s = ChatParty(uid: 's1', name: 'Lagos Agro Exports');
        final q = Quote(
          id: 'rfq-1_s1',
          rfqId: 'rfq-1',
          rfqTitle: 'Raw Cashew Nuts W320',
          buyerId: 'u1',
          supplierId: 's1',
          supplierName: 'Lagos Agro Exports',
          price: 'USD 1,150 / MT FOB Lagos',
          leadTime: '3 weeks',
          message: '',
          createdAt: DateTime.utc(2026, 11, 20),
        );
        trade.quotes[q.id] = q;
        final id = await deals.acceptQuote(q, buyer: b);
        await deals.advance(deals.deals[id]!, by: s, note: 'PI-2041');
        await deals.advance(deals.deals[id]!, by: b, note: 'TT-77812');
        await deals.addDocument(
          deals.deals[id]!,
          by: s,
          name: 'Proforma-PI-2041.pdf',
          url: 'https://example.test/pi.pdf',
          kind: DealDocumentKind.proforma,
          contentType: 'application/pdf',
        );
        await pumpUTradeApp(
          t,
          onboarded: true,
          size: size,
          trade: trade,
          deals: deals,
          auth: FakeAuthRepository(
            signedIn: who == 'buyer' ? _buyer : _supplier,
          ),
        );
        unawaited(
          GoRouter.of(t.element(find.byType(Scaffold).first)).push('/deal/$id'),
        );
        await _shot(t, 'deal_${who}_$sz');
      });
    }
    testWidgets('verify wizard $sz', (t) async {
      final trade = seededTrade();
      addSupplier(trade, status: VerificationStatus.unverified);
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _supplier),
      );
      unawaited(
        GoRouter.of(t.element(find.byType(Scaffold).first)).push('/verify'),
      );
      await _shot(t, 'verify_wizard_$sz');
    });
    testWidgets('verify under review $sz', (t) async {
      final trade = seededTrade();
      addSupplier(trade, status: VerificationStatus.pending);
      final v = FakeVerificationRepository(trade);
      v.records['s1'] = SupplierVerification(
        uid: 's1',
        legalName: 'Lagos Agro Exports Ltd',
        registrationNumber: 'RC 1234567',
        address: '12 Marina, Lagos',
        country: 'Nigeria',
        representativeName: 'Tunde Bello',
        representativeRole: 'Managing Director',
        idType: IdType.passport,
        submittedAt: DateTime.utc(2026, 11, 28),
        documents: {
          for (final k in SupplierVerification.requiredFor(IdType.passport))
            k: VerificationDoc(
              path: 'p',
              url: 'u',
              name: '${k.name}.jpg',
              contentType: 'image/jpeg',
            ),
        },
      );
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        trade: trade,
        verification: v,
        auth: FakeAuthRepository(signedIn: _supplier),
      );
      unawaited(
        GoRouter.of(t.element(find.byType(Scaffold).first)).push('/verify'),
      );
      await _shot(t, 'verify_review_$sz');
    });
    testWidgets('supplier gated products $sz', (t) async {
      final trade = seededTrade();
      addSupplier(trade, status: VerificationStatus.unverified);
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _supplier),
      );
      await _tab(t, 'Products');
      await _shot(t, 'supplier_gated_$sz');
    });
    testWidgets('supplier products $sz', (t) async {
      final trade = seededTrade();
      addSupplier(trade);
      await pumpUTradeApp(
        t,
        onboarded: true,
        size: size,
        trade: trade,
        auth: FakeAuthRepository(signedIn: _supplier),
      );
      await _tab(t, 'Products');
      await _shot(t, 'supplier_products_$sz');
    });
    testWidgets('home empty $sz', (t) async {
      await pumpUTradeApp(t, onboarded: true, size: size);
      await _shot(t, 'home_empty_$sz');
    });
  }
}
