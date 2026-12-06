import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/core/constants/app_strings.dart';
import 'package:utrade/features/home/widgets/buying_request_card.dart';
import 'package:utrade/features/home/widgets/product_card.dart';

import '../helpers/test_app.dart';

/// A very tall surface so every lazily-built sliver is laid out.
const _tall = Size(390, 4200);

Finder _card(String name) =>
    find.descendant(of: find.byType(ProductCard), matching: find.text(name));

void main() {
  group('Home screen', () {
    testWidgets('renders every major section', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      for (final text in [
        AppStrings.homeGreeting,
        AppStrings.homeSubGreeting,
        AppStrings.searchHint,
        AppStrings.heroHeadline,
        AppStrings.heroCta,
        AppStrings.categoriesTitle,
        AppStrings.featuredTitle,
        AppStrings.rfqTitle,
        AppStrings.supplierTitle,
        AppStrings.supplierCta,
        AppStrings.trustTitle,
        'Business Profiles',
        'Supplier Verification',
        'Trade Opportunities',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      expect(find.byType(ProductCard), findsNWidgets(6));
      expect(find.text(AppStrings.requestQuote), findsNWidgets(6));
      expect(find.byType(BuyingRequestCard), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('never displays prices on product cards', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );
      expect(
        find.descendant(
          of: find.byType(ProductCard),
          matching: find.textContaining(r'$'),
        ),
        findsNothing,
      );
    });

    testWidgets('shows Verified only for verified suppliers', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      // Badge on the photo and a tick by the name for verified suppliers;
      // everyone else (pending or unverified) gets the neutral marker.
      expect(find.text('VERIFIED'), findsNWidgets(3));
      expect(find.byTooltip('Verified supplier'), findsNWidgets(3));
      expect(find.byTooltip('Supplier not yet verified'), findsNWidgets(3));
    });

    testWidgets('search filters products and supports clearing', (
      tester,
    ) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.enterText(find.byType(TextField), 'cocoa');
      await tester.pumpAndSettle();

      expect(find.text('Search Results'), findsOneWidget);
      expect(find.text('1 result for "cocoa"'), findsOneWidget);
      expect(find.byType(ProductCard), findsOneWidget);
      expect(_card('Cocoa Beans'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      expect(find.text('Search Results'), findsNothing);
      expect(find.byType(ProductCard), findsNWidgets(6));
    });

    testWidgets('search matches supplier names and countries', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.enterText(find.byType(TextField), 'prime agro');
      await tester.pumpAndSettle();
      expect(_card('Refined Palm Oil'), findsOneWidget);
      expect(find.byType(ProductCard), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'nigeria');
      await tester.pumpAndSettle();
      expect(find.byType(ProductCard), findsNWidgets(3));
    });

    testWidgets('search shows an empty state that can be cleared', (
      tester,
    ) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.enterText(find.byType(TextField), 'semiconductor');
      await tester.pumpAndSettle();

      expect(find.text('No matching products'), findsOneWidget);
      expect(find.byType(ProductCard), findsNothing);

      await tester.tap(find.text('Clear search & filters'));
      await tester.pumpAndSettle();

      expect(find.byType(ProductCard), findsNWidgets(6));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('category selection filters the product grid', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(find.text('Minerals & Metals'));
      await tester.pumpAndSettle();

      expect(find.byType(ProductCard), findsNWidgets(2));
      expect(_card('Iron Ore'), findsOneWidget);
      expect(_card('Lithium Spodumene Ore'), findsOneWidget);
      expect(find.text('2 products'), findsOneWidget);

      // Tapping "All" clears the filter.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductCard), findsNWidgets(6));
    });

    testWidgets('View All opens every category and applies selection', (
      tester,
    ) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      // The categories link (Buying Requests has its own View All).
      await tester.tap(find.text(AppStrings.viewAll).first);
      await tester.pumpAndSettle();

      expect(find.text('All Categories'), findsWidgets);
      for (final name in ['Chemicals', 'Timber & Forestry', 'Electronics']) {
        expect(find.text(name), findsWidgets, reason: name);
      }

      await tester.tap(find.text('Chemicals').last);
      await tester.pumpAndSettle();

      expect(find.byType(ProductCard), findsNothing);
      expect(find.text('No matching products'), findsOneWidget);
    });

    testWidgets('filter sheet applies verified-only filter', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verified suppliers only'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Results'));
      await tester.pumpAndSettle();

      expect(find.byType(ProductCard), findsNWidgets(3));
      expect(find.text('Verified only'), findsOneWidget);
      expect(find.byTooltip('Filters (active)'), findsOneWidget);
    });

    testWidgets('favourite toggles, gives feedback and persists', (
      tester,
    ) async {
      final prefs = await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(
        find.bySemanticsLabel('Save Premium Sesame Seeds to favourites'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Premium Sesame Seeds saved to your favourites'),
        findsOneWidget,
      );
      expect(
        prefs.getStringList(favouritesKey),
        contains('prd-premium-sesame-seeds'),
      );
      expect(
        find.bySemanticsLabel('Remove Premium Sesame Seeds from favourites'),
        findsOneWidget,
      );

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(prefs.getStringList(favouritesKey), isEmpty);
    });

    testWidgets('Request a Quote asks guests to sign in', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(find.text(AppStrings.requestQuote).first);
      await tester.pumpAndSettle();

      expect(find.text('Sign in to continue'), findsOneWidget);
      await tester.tap(find.text('Create Account').last);
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
    });

    testWidgets('product card opens details without a price', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(_card('Iron Ore'));
      await tester.pumpAndSettle();

      expect(
        find.text('On request — negotiated via quotation'),
        findsOneWidget,
      );
      expect(find.text('Not Yet Verified'), findsOneWidget);
    });

    testWidgets('View Request shows the request details', (tester) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(find.text(AppStrings.viewRequest).first);
      await tester.pumpAndSettle();

      expect(find.text('Quantity required'), findsOneWidget);
      expect(find.text('Submit a Quotation'), findsOneWidget);
    });

    testWidgets('an empty marketplace shows empty states, not demo data', (
      tester,
    ) async {
      await pumpUTradeApp(tester, onboarded: true, size: _tall);
      expect(find.byType(ProductCard), findsNothing);
      expect(find.byType(BuyingRequestCard), findsNothing);
      expect(find.text('No buying requests yet'), findsOneWidget);
    });

    testWidgets('header, supplier CTA and bottom navigation work', (
      tester,
    ) async {
      await pumpUTradeApp(
        tester,
        trade: marketplaceTrade(),
        onboarded: true,
        size: _tall,
      );

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Stay on top of your trade'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.supplierCta));
      await tester.pumpAndSettle();
      expect(find.text('Sell to buyers worldwide'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      for (final (tab, content) in [
        ('Products', 'Search products, suppliers or countries'),
        ('RFQs', 'Source smarter on U-TRADE'),
        ('Messages', 'Your business conversations'),
        ('Profile', 'You\'re browsing as a guest'),
      ]) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(find.text(content), findsOneWidget, reason: tab);
      }

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Global Trade Marketplace'), findsOneWidget);

      // Avatar shortcut switches to the Profile tab.
      await tester.tap(find.bySemanticsLabel('Open profile'));
      await tester.pumpAndSettle();
      expect(find.text('You\'re browsing as a guest'), findsOneWidget);
    });

    for (final (label, size, scale) in [
      ('small phone', const Size(320, 568), 1.0),
      ('standard phone, large text', const Size(360, 780), 1.3),
      ('tablet', const Size(800, 1280), 1.0),
    ]) {
      testWidgets('scrolls the full page without overflow on $label', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpUTradeApp(
          tester,
          trade: marketplaceTrade(),
          onboarded: true,
          size: size,
        );

        for (var i = 0; i < 25; i++) {
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -400),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.trustTitle), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
