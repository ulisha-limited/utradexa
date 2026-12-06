import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../account/providers/account_providers.dart';
import '../../home/providers/home_providers.dart';
import '../../home/providers/product_filter.dart';
import '../../home/widgets/product_card.dart';
import '../../home/widgets/product_grid.dart';
import '../../supplier/screens/my_products_screen.dart';

/// Products tab: suppliers manage their listings; everyone else browses the
/// full catalogue.
class ProductsScreen extends ConsumerWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSupplier = ref.watch(
      currentProfileProvider.select((p) => p?.isSupplier ?? false),
    );
    return isSupplier ? const MyProductsScreen() : const CatalogueScreen();
  }
}

class CatalogueScreen extends ConsumerStatefulWidget {
  const CatalogueScreen({super.key});

  @override
  ConsumerState<CatalogueScreen> createState() => _CatalogueScreenState();
}

class _CatalogueScreenState extends ConsumerState<CatalogueScreen> {
  final _search = TextEditingController();
  ProductFilter _filter = const ProductFilter();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(productCatalogProvider);
    await ref.read(productCatalogProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(productCatalogProvider);
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: const PageTitle(
          title: 'Products',
          subtitle: 'Discover goods from businesses on U-TRADE',
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (q) =>
                      setState(() => _filter = _filter.copyWith(query: q)),
                  decoration: InputDecoration(
                    hintText: 'Search products, suppliers or countries',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() {
                              _search.clear();
                              _filter = _filter.copyWith(query: '');
                            }),
                          ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Builder(
                builder: (context) {
                  final chips = [
                    _chip('All', _filter.categoryId == null, () {
                      setState(
                        () =>
                            _filter = _filter.copyWith(categoryId: () => null),
                      );
                    }),
                    for (final c in categories)
                      _chip(c.name, _filter.categoryId == c.id, () {
                        setState(
                          () => _filter = _filter.copyWith(
                            categoryId: () =>
                                _filter.categoryId == c.id ? null : c.id,
                          ),
                        );
                      }),
                  ];
                  // Wide screens show every category; phones scroll.
                  if (!context.isCompact) {
                    return Padding(
                      padding: AppSpacing.pagePadding,
                      child: Wrap(runSpacing: AppSpacing.xs, children: chips),
                    );
                  }
                  return SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: AppSpacing.pagePadding,
                      children: chips,
                    ),
                  );
                },
              ),
            ),
            ...catalogue.when(
              loading: () => const [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (_, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorStateView(
                    message: 'Products could not be loaded.',
                    onRetry: () => ref.invalidate(productCatalogProvider),
                  ),
                ),
              ],
              data: (all) {
                final items = applyProductFilter(all, _filter);
                return [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: Text(
                        Formatters.count(items.length, 'product'),
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ),
                  if (all.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: NoListingsYet(),
                    )
                  else if (items.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyStateView(
                        icon: Icons.search_off_rounded,
                        title: 'No matching products',
                        message:
                            'Try a different search or category, or post a '
                            'buying request so suppliers can find you.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.lg,
                      ),
                      sliver: SliverLayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.crossAxisExtent;
                          final columns = cardColumns(width);
                          return SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: AppSpacing.sm,
                                  crossAxisSpacing: AppSpacing.sm,
                                  mainAxisExtent: ProductCard.tileExtent(
                                    context,
                                  ),
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => ProductCard(listing: items[i]),
                              childCount: items.length,
                            ),
                          );
                        },
                      ),
                    ),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: AppSpacing.xs),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
    ),
  );
}
