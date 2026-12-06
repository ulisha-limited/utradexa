import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/models/app_user.dart';

import '../helpers/fake_ai.dart';
import '../helpers/fake_auth_repository.dart';
import '../helpers/test_app.dart';

const _supplier = AppUser(uid: 's1', email: 's1@supplier.test');
const _buyer = AppUser(uid: 'u1', email: FakeAuthRepository.email);

Finder _field(String label) => find.descendant(
  of: find
      .ancestor(
        of: find.byWidgetPredicate((w) {
          if (w is! Text) return false;
          final t = w.data ?? w.textSpan?.toPlainText() ?? '';
          return t == label || t == '$label  (optional)';
        }),
        matching: find.byType(Column),
      )
      .first,
  matching: find.byType(TextFormField),
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(_field(label)).controller!.text;

void main() {
  testWidgets('supplier drafts a product description with AI', (tester) async {
    final trade = seededTrade();
    addSupplier(trade);
    final ai = FakeAiRepository();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(390, 1600),
      trade: trade,
      ai: ai,
      auth: FakeAuthRepository(signedIn: _supplier),
    );
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add Product').last);

    // Needs a name first.
    await _tap(tester, find.text('Write with AI'));
    expect(ai.calls, isEmpty);

    await tester.enterText(_field('Product name'), 'Raw Cashew Nuts');
    await _tap(tester, find.text('Write with AI'));
    expect(ai.calls, ['product:Raw Cashew Nuts']);
    expect(_text(tester, 'Description'), contains('Raw Cashew Nuts'));
    expect(_text(tester, 'Description'), contains('Nigeria'));
    expect(find.textContaining('AI draft.'), findsOneWidget);
    expect(find.textContaining('9 AI drafts left today'), findsOneWidget);
  });

  testWidgets('buyer fills a buying request from plain words', (tester) async {
    final ai = FakeAiRepository();
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(390, 1800),
      ai: ai,
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    // Phones reach buying requests from Home/Profile (no RFQs tab).
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/rfqs');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Post Request'));

    await tester.enterText(
      _field('Describe it in your own words'),
      'We need 40 tonnes of dried hibiscus delivered to Mexico by March',
    );
    await _tap(tester, find.text('Fill the form with AI'));

    expect(_text(tester, 'Product needed'), 'Dried Hibiscus Flowers');
    expect(_text(tester, 'Quantity'), '40 Metric Tonnes');
    expect(_text(tester, 'Destination'), 'Mexico');
    expect(_text(tester, 'Requirements'), contains('Export grade'));
    expect(find.text('Agriculture & Food'), findsOneWidget);
  });

  testWidgets('AI errors are shown and leave the form unchanged', (
    tester,
  ) async {
    await pumpUTradeApp(
      tester,
      onboarded: true,
      size: const Size(390, 1800),
      ai: FakeAiRepository(fail: true),
      auth: FakeAuthRepository(signedIn: _buyer),
    );
    // Phones reach buying requests from Home/Profile (no RFQs tab).
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/rfqs');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Post Request'));
    await tester.enterText(
      _field('Describe it in your own words'),
      'We need cocoa beans for our factory in Ghana',
    );
    await _tap(tester, find.text('Fill the form with AI'));
    expect(find.text('AI unavailable'), findsOneWidget);
    expect(_text(tester, 'Product needed'), isEmpty);
  });
}
