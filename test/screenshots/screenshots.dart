// Renders key screens at phone / tablet / desktop sizes for visual review.
// Not part of the normal suite (no _test suffix). Run:
//   flutter test test/screenshots/screenshots.dart --update-goldens
// Output: test/screenshots/goldens/*.png
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/conversation.dart';
import 'package:utrade/models/plan.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_billing.dart';
import '../helpers/test_app.dart';

const _phone = Size(390, 844);
const _tablet = Size(834, 1112);
const _desktop = Size(1440, 900);

Future<void> _icons() async {
  try {
    final loader = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await loader.load();
  } catch (_) {}
}

/// Decodes on-screen images so they appear in the capture.
Future<void> _images(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      final image = (e.widget as Image).image;
      try {
        await precacheImage(image, e);
      } catch (_) {}
    }
  });
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) async {
  await _images(tester);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}

const _member = AppUser(
  uid: 'u1',
  email: FakeAuthRepository.email,
  displayName: 'Amara Okafor',
  emailVerified: true,
);

void main() {
  setUpAll(_icons);

  for (final (label, size) in [
    ('phone', _phone),
    ('tablet', _tablet),
    ('desktop', _desktop),
  ]) {
    testWidgets('welcome $label', (tester) async {
      await pumpUTradeApp(tester, trade: marketplaceTrade(), size: size);
      await _shot(tester, 'welcome_$label');
    });

    testWidgets('home $label', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: size,
      );
      await _shot(tester, 'home_$label');
    });
    testWidgets('dark home $label', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: size,
        dark: true,
      );
      await _shot(tester, 'dark_home_$label');
    });
    testWidgets('dark products $label', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: size,
        dark: true,
      );
      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();
      await _shot(tester, 'dark_products_$label');
    });
    testWidgets('product grid $label', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: size,
      );
      await tester.tap(find.text('Products').last);
      await tester.pumpAndSettle();
      await _shot(tester, 'product_grid_$label');
    });
  }

  testWidgets('sign in desktop', (tester) async {
    await pumpUTradeApp(tester, trade: marketplaceTrade(), size: _desktop);
    await tester.tap(find.text('I Already Have an Account'));
    await tester.pumpAndSettle();
    await _shot(tester, 'signin_desktop');
  });

  testWidgets('plans desktop', (tester) async {
    final trade = seededTrade();
    for (final p in DefaultPlans.all) {
      trade.plans[p.id] = p;
    }
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _desktop,
      trade: trade,
      billing: FakeBillingRepository(
        trade,
        settings: FakeBillingRepository.readyPaystack(),
      ),
      auth: FakeAuthRepository(signedIn: _member),
    );
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Plan: '));
    await tester.tap(find.textContaining('Plan: '));
    await tester.pumpAndSettle();
    await _shot(tester, 'plans_desktop');
  });

  testWidgets('messages desktop', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    await trade.sendMessage(
      from: const ChatParty(uid: 's1', name: 'Lagos Agro Exports'),
      to: const ChatParty(uid: 'u1', name: 'Okafor Foods'),
      text: 'Hello, we can supply 20 MT of cashew monthly.',
    );
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: _desktop,
      trade: trade,
      auth: FakeAuthRepository(signedIn: _member),
    );
    await tester.tap(find.text('Messages').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lagos Agro Exports').first);
    await tester.pumpAndSettle();
    await _shot(tester, 'messages_desktop');
  });

  testWidgets('product dialog desktop', (tester) async {
    await pumpUTradeApp(
      tester,
      trade: marketplaceTrade(),
      onboarded: true,
      size: _desktop,
    );
    await tester.tap(find.text('Premium Sesame Seeds').first);
    await tester.pumpAndSettle();
    await _shot(tester, 'product_dialog_desktop');
  });
}
