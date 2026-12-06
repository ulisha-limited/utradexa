import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/site_footer.dart';
import '../providers/home_providers.dart';
import '../widgets/active_filters_bar.dart';
import '../widgets/all_categories_sheet.dart';
import '../widgets/buying_requests_section.dart';
import '../widgets/category_strip.dart';
import '../widgets/hero_banner.dart';
import '../widgets/home_header.dart';
import '../widgets/marketplace_search_bar.dart';
import '../widgets/product_grid.dart';
import '../widgets/supplier_banner.dart';
import '../../verification/verification_providers.dart';
import '../../verification/widgets/seller_status_card.dart';
import '../widgets/trust_section.dart';

/// The U-TRADE marketplace home screen.
///
/// When a search query is active the page switches to a focused results
/// view; otherwise it shows the full marketplace overview.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scrollController = ScrollController();
  final _featuredKey = GlobalKey(debugLabel: 'featured-products');

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Smoothly scrolls the featured products heading just below the pinned
  /// search bar.
  void _scrollToFeatured() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _featuredKey.currentContext?.findRenderObject();
      if (target == null || !_scrollController.hasClients) return;
      final viewport = RenderAbstractViewport.maybeOf(target);
      if (viewport == null) return;
      final position = _scrollController.position;
      final offset =
          (viewport.getOffsetToReveal(target, 0).offset -
                  _SearchHeaderDelegate.extent)
              .clamp(position.minScrollExtent, position.maxScrollExtent);
      _scrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _openAllCategories() async {
    final selected = await showAllCategoriesSheet(context);
    if (selected == true && mounted) _scrollToFeatured();
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    ref.invalidate(buyingRequestsProvider);
    ref.invalidate(productCatalogProvider);
    try {
      await ref.read(productCatalogProvider.future);
    } catch (_) {
      // The error state is rendered by the grid itself.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Jump back to the top when a search starts so results are in view.
    ref.listen(productFilterProvider.select((f) => f.hasQuery), (prev, next) {
      if (next && prev != true && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });

    final isSearching = ref.watch(
      productFilterProvider.select((f) => f.hasQuery),
    );
    // The desktop top bar already has the brand, bell and account links.
    final desktop = context.isDesktop;

    final scaffold = Scaffold(
      backgroundColor: AppColors.canvas,
      body: Stack(
        children: [
          // Status-bar strip in the header's gradient, so the phone app bar
          // reads as one piece (and stays coloured while scrolling).
          if (!desktop)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: const DecoratedBox(
                decoration: BoxDecoration(gradient: HomeHeader.gradient),
              ),
            ),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _refresh,
              color: AppColors.primary,
              edgeOffset: _SearchHeaderDelegate.extent,
              child: ResponsiveCenter(
                child: CustomScrollView(
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (desktop)
                      const SliverToBoxAdapter(
                        child: SizedBox(height: AppSpacing.md),
                      )
                    else
                      const SliverToBoxAdapter(child: HomeHeader()),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SearchHeaderDelegate(),
                    ),
                    if (isSearching)
                      ..._searchResultSlivers()
                    else
                      ..._overviewSlivers(),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.xl),
                    ),
                    if (!context.isCompact)
                      const SliverToBoxAdapter(child: SiteFooter()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    // Light status-bar icons over the blue header strip.
    return desktop
        ? scaffold
        : AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
            ),
            child: scaffold,
          );
  }

  List<Widget> _searchResultSlivers() => const [
    SliverToBoxAdapter(child: _SearchResultsHeader()),
    SliverToBoxAdapter(child: ActiveFiltersBar()),
    SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
    ProductGridSliver(),
  ];

  List<Widget> _overviewSlivers() => [
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
    SliverToBoxAdapter(child: HeroBanner(onExplore: _scrollToFeatured)),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
    SliverToBoxAdapter(
      child: SectionHeader(
        title: AppStrings.categoriesTitle,
        subtitle: AppStrings.categoriesSubtitle,
        actionLabel: AppStrings.viewAll,
        onAction: _openAllCategories,
      ),
    ),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
    const SliverToBoxAdapter(child: CategoryStrip()),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
    SliverToBoxAdapter(
      child: SectionHeader(
        key: _featuredKey,
        title: AppStrings.featuredTitle,
        subtitle: AppStrings.featuredSubtitle,
      ),
    ),
    const SliverToBoxAdapter(child: ActiveFiltersBar()),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
    const ProductGridSliver(),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
    SliverToBoxAdapter(
      child: SectionHeader(
        title: AppStrings.rfqTitle,
        subtitle: AppStrings.rfqSubtitle,
        actionLabel: AppStrings.viewAll,
        onAction: () => context.go(AppRoutes.rfqs),
      ),
    ),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
    const SliverToBoxAdapter(child: BuyingRequestsList()),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
    const SliverToBoxAdapter(child: _SellerBanner()),
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
    const SliverToBoxAdapter(child: TrustSection()),
  ];
}

class _SearchResultsHeader extends ConsumerWidget {
  const _SearchResultsHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final query = ref.watch(productFilterProvider.select((f) => f.query));
    final count = ref.watch(filteredListingsProvider).asData?.value.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Search Results', style: textTheme.titleLarge),
                ),
                const SizedBox(height: 2),
                Text(
                  count == null
                      ? 'Searching…'
                      : '${Formatters.count(count, 'result')} for '
                            '"${query.trim()}"',
                  style: textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: ref.read(productFilterProvider.notifier).clearQuery,
            child: const Text('Clear search'),
          ),
        ],
      ),
    );
  }
}

/// Pinned search bar that stays reachable while browsing.
class _SearchHeaderDelegate extends SliverPersistentHeaderDelegate {
  static const double extent = 72;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        border: Border(
          bottom: BorderSide(
            color: overlapsContent ? AppColors.border : Colors.transparent,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.sm,
        ),
        // The header has a fixed height, so cap text growth inside it.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: const MarketplaceSearchBar(),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_SearchHeaderDelegate oldDelegate) => false;
}

/// Buyers and guests see the supplier sign-up pitch; suppliers see where
/// they are (verify, under review, add products) instead.
class _SellerBanner extends ConsumerWidget {
  const _SellerBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(sellerStageProvider);
    return AnimatedSwitcher(
      duration: Motion.medium,
      child: switch (stage) {
        null => const SizedBox.shrink(),
        SellerStage.notSupplier => SupplierBanner(
          onBecomeSupplier: () => context.push(AppRoutes.becomeSupplier),
        ),
        _ => const Padding(
          padding: AppSpacing.pagePadding,
          child: SellerStatusCard(compact: true),
        ),
      },
    );
  }
}
