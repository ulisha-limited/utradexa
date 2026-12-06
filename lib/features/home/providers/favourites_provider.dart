import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/preferences_repository.dart';

/// Product ids the user has saved, persisted on device.
class FavouritesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      ref.watch(preferencesRepositoryProvider).favouriteProductIds;

  bool isFavourite(String productId) => state.contains(productId);

  /// Toggles [productId] and returns `true` if it is now saved.
  Future<bool> toggle(String productId) async {
    final next = {...state};
    final saved = !next.contains(productId);
    if (saved) {
      next.add(productId);
    } else {
      next.remove(productId);
    }
    state = Set.unmodifiable(next);
    await ref.read(preferencesRepositoryProvider).saveFavouriteProductIds(next);
    return saved;
  }
}

final favouritesProvider = NotifierProvider<FavouritesNotifier, Set<String>>(
  FavouritesNotifier.new,
);
