import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/marketplace_repository.dart';
import '../../../models/buying_request.dart';
import '../../../models/category.dart';
import '../../../models/plan.dart';
import '../../../models/product_listing.dart';
import '../../account/providers/plan_providers.dart';
import 'product_filter.dart';

// ---------------------------------------------------------------------------
// Catalogue data
// ---------------------------------------------------------------------------

final categoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(marketplaceRepositoryProvider).fetchCategories(),
);

final buyingRequestsProvider = FutureProvider<List<BuyingRequest>>(
  (ref) => ref.watch(marketplaceRepositoryProvider).fetchLatestBuyingRequests(),
);

/// Featured products joined with their supplier and category records.
final productCatalogProvider = FutureProvider<List<ProductListing>>((
  ref,
) async {
  final repository = ref.watch(marketplaceRepositoryProvider);
  try {
    final (products, suppliers, categories) = await (
      repository.fetchFeaturedProducts(),
      repository.fetchSuppliers(),
      ref.watch(categoriesProvider.future),
    ).wait;

    final suppliersById = {for (final s in suppliers) s.id: s};
    final categoriesById = {for (final c in categories) c.id: c};
    final plans = ref.watch(plansProvider).value ?? DefaultPlans.all;
    final plansById = {for (final p in plans) p.id: p};

    final listings = [
      for (final product in products)
        ProductListing(
          product: product,
          supplier: suppliersById[product.supplierId],
          category: categoriesById[product.categoryId],
          plan: plansById[suppliersById[product.supplierId]?.planId],
        ),
    ];
    // Paid placement first; otherwise keep the repository's order (newest
    // first). List.sort isn't stable, so
    // sort by (priority, original index).
    final indexed = listings.indexed.toList()
      ..sort((a, b) {
        final pa = a.$2.isPrioritised ? 0 : 1;
        final pb = b.$2.isPrioritised ? 0 : 1;
        return pa != pb ? pa.compareTo(pb) : a.$1.compareTo(b.$1);
      });
    return [for (final (_, l) in indexed) l];
  } on ParallelWaitError<dynamic, dynamic> catch (e) {
    throw MarketplaceException('Unable to load products.', e);
  }
});

// ---------------------------------------------------------------------------
// Search & filters
// ---------------------------------------------------------------------------

class ProductFilterNotifier extends Notifier<ProductFilter> {
  @override
  ProductFilter build() => const ProductFilter();

  void setQuery(String query) => state = state.copyWith(query: query);

  void clearQuery() => state = state.copyWith(query: '');

  /// Selects [categoryId]; selecting the active category again clears it.
  void toggleCategory(String? categoryId) => state = state.copyWith(
    categoryId: () => state.categoryId == categoryId ? null : categoryId,
  );

  void selectCategory(String? categoryId) =>
      state = state.copyWith(categoryId: () => categoryId);

  void setVerifiedOnly(bool value) =>
      state = state.copyWith(verifiedOnly: value);

  void apply({required String? categoryId, required bool verifiedOnly}) =>
      state = state.copyWith(
        categoryId: () => categoryId,
        verifiedOnly: verifiedOnly,
      );

  void clearAll() => state = const ProductFilter();
}

final productFilterProvider =
    NotifierProvider<ProductFilterNotifier, ProductFilter>(
      ProductFilterNotifier.new,
    );

/// Catalogue after applying the active search query and filters.
///
/// Synchronous mapping over the catalogue's [AsyncValue] so typing in the
/// search field never flashes a loading state.
final filteredListingsProvider = Provider<AsyncValue<List<ProductListing>>>((
  ref,
) {
  final filter = ref.watch(productFilterProvider);
  return ref
      .watch(productCatalogProvider)
      .whenData((listings) => applyProductFilter(listings, filter));
});
