import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers/shared_preferences_provider.dart';

/// Device-local persistence for onboarding state and saved products.
///
/// Saved products are device-local in phase 1; once authentication exists
/// they should sync to a `saved_products` table keyed by user id.
class PreferencesRepository {
  const PreferencesRepository(this._prefs);

  final SharedPreferences _prefs;

  static const _onboardingKey = 'onboarding_completed_v1';
  static const _favouritesKey = 'favourite_product_ids_v1';

  bool get isOnboardingComplete => _prefs.getBool(_onboardingKey) ?? false;

  Future<void> setOnboardingComplete(bool value) =>
      _prefs.setBool(_onboardingKey, value);

  Set<String> get favouriteProductIds =>
      (_prefs.getStringList(_favouritesKey) ?? const <String>[]).toSet();

  Future<void> saveFavouriteProductIds(Set<String> ids) =>
      _prefs.setStringList(_favouritesKey, ids.toList()..sort());
}

final preferencesRepositoryProvider = Provider<PreferencesRepository>(
  (ref) => PreferencesRepository(ref.watch(sharedPreferencesProvider)),
);
