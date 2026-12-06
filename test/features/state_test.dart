import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utrade/data/catalog/categories.dart';
import 'package:utrade/features/home/providers/favourites_provider.dart';
import 'package:utrade/features/home/providers/home_providers.dart';
import 'package:utrade/features/onboarding/providers/onboarding_provider.dart';

import '../helpers/test_app.dart';

void main() {
  late ProviderContainer container;

  Future<void> setUpContainer([Map<String, Object> prefs = const {}]) async {
    final preferences = await mockPreferences(prefs);
    container = ProviderContainer(
      overrides: testOverrides(preferences, trade: marketplaceTrade()),
    );
    addTearDown(container.dispose);
  }

  group('onboarding', () {
    test('defaults to not completed', () async {
      await setUpContainer();
      expect(container.read(onboardingProvider), isFalse);
    });

    test('complete() persists, reset() clears', () async {
      await setUpContainer();
      await container.read(onboardingProvider.notifier).complete();
      expect(container.read(onboardingProvider), isTrue);

      // A new container (simulating an app restart) sees the persisted flag.
      final restarted = ProviderContainer(
        overrides: testOverrides(
          await SharedPreferences.getInstance(),
          trade: marketplaceTrade(),
        ),
      );
      addTearDown(restarted.dispose);
      expect(restarted.read(onboardingProvider), isTrue);

      await container.read(onboardingProvider.notifier).reset();
      expect(container.read(onboardingProvider), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(onboardingKey), isFalse);
    });
  });

  group('favourites', () {
    test('toggle adds, removes and persists', () async {
      await setUpContainer();
      final notifier = container.read(favouritesProvider.notifier);

      expect(await notifier.toggle('prd-cocoa-beans'), isTrue);
      expect(container.read(favouritesProvider), {'prd-cocoa-beans'});

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(favouritesKey), ['prd-cocoa-beans']);

      expect(await notifier.toggle('prd-cocoa-beans'), isFalse);
      expect(container.read(favouritesProvider), isEmpty);
      expect(prefs.getStringList(favouritesKey), isEmpty);
    });

    test('loads previously saved favourites', () async {
      await setUpContainer({
        favouritesKey: ['prd-iron-ore'],
      });
      expect(container.read(favouritesProvider), {'prd-iron-ore'});
    });
  });

  group('product filter state', () {
    test('toggleCategory selects and deselects', () async {
      await setUpContainer();
      final notifier = container.read(productFilterProvider.notifier);

      notifier.toggleCategory(CategoryIds.minerals);
      expect(
        container.read(productFilterProvider).categoryId,
        CategoryIds.minerals,
      );

      notifier.toggleCategory(CategoryIds.minerals);
      expect(container.read(productFilterProvider).categoryId, isNull);
    });

    test(
      'filtered listings join supplier/category and react to query',
      () async {
        await setUpContainer();
        // Keep the auto-disposing-free providers alive and loaded.
        final sub = container.listen(filteredListingsProvider, (_, _) {});
        addTearDown(sub.close);
        await container.read(productCatalogProvider.future);

        container.read(productFilterProvider.notifier).setQuery('sesame');
        final result = container.read(filteredListingsProvider).requireValue;
        expect(result.map((l) => l.product.name), ['Premium Sesame Seeds']);
        expect(result.single.supplier?.name, 'GreenFields Exports');
        expect(result.single.category?.name, 'Agriculture & Food');
      },
    );
  });
}
