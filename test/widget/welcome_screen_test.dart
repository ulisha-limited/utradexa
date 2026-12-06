import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/core/constants/app_strings.dart';

import '../helpers/test_app.dart';

void main() {
  group('Welcome screen', () {
    testWidgets('shows brand, headline, benefits, CTAs and footer', (
      tester,
    ) async {
      await pumpUTradeApp(tester);

      expect(find.text('Global Trade.\nWithout Boundaries.'), findsOneWidget);
      expect(find.text(AppStrings.welcomeDescription), findsOneWidget);
      expect(find.text(AppStrings.tagline), findsOneWidget);
      expect(find.text('Discover Global Suppliers'), findsOneWidget);
      expect(find.text('Connect With Real Buyers'), findsOneWidget);
      expect(find.text('Grow Your Business'), findsOneWidget);
      expect(find.text(AppStrings.getStarted), findsOneWidget);
      expect(find.text(AppStrings.haveAccount), findsOneWidget);
      expect(find.text(AppStrings.poweredBy), findsOneWidget);
    });

    for (final size in const [Size(360, 780), Size(390, 844)]) {
      testWidgets('both CTAs are above the fold on $size', (tester) async {
        await pumpUTradeApp(tester, size: size);
        final footer = tester.getRect(find.text(AppStrings.poweredBy));
        expect(footer.bottom, lessThanOrEqualTo(size.height));
      });
    }

    testWidgets('fits a small 320x568 screen without overflow', (tester) async {
      await pumpUTradeApp(tester, size: const Size(320, 568));

      await tester.ensureVisible(find.text(AppStrings.poweredBy));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(AppStrings.getStarted), findsOneWidget);
    });

    testWidgets('fits with large accessibility text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpUTradeApp(tester, size: const Size(360, 640));
      await tester.ensureVisible(find.text(AppStrings.poweredBy));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Get Started opens Home and persists onboarding', (
      tester,
    ) async {
      final prefs = await pumpUTradeApp(tester);

      await tester.tap(find.text(AppStrings.getStarted));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(prefs.getBool(onboardingKey), isTrue);
    });

    testWidgets('"I Already Have an Account" opens sign-in', (tester) async {
      await pumpUTradeApp(tester);

      await tester.tap(find.text(AppStrings.haveAccount));
      await tester.pumpAndSettle();

      expect(find.text('Welcome back'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.getStarted), findsOneWidget);
    });

    testWidgets('guest access from sign-in reaches Home', (tester) async {
      await pumpUTradeApp(tester);

      await tester.tap(find.text(AppStrings.haveAccount));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Explore as Guest'));
      await tester.tap(find.text('Explore as Guest'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
    });

    testWidgets('returning users skip the welcome screen', (tester) async {
      await pumpUTradeApp(tester, onboarded: true);

      expect(find.text(AppStrings.getStarted), findsNothing);
      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
    });

    testWidgets('onboarding can be reset from Profile (dev tools)', (
      tester,
    ) async {
      final prefs = await pumpUTradeApp(tester, onboarded: true);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reset onboarding'));
      await tester.tap(find.text('Reset onboarding'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.getStarted), findsOneWidget);
      expect(prefs.getBool(onboardingKey), isFalse);
    });
  });
}
