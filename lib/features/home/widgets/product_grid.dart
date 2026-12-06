import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/router/app_routes.dart';
import '../../verification/verification_providers.dart';
import '../../account/account_guard.dart';
import '../providers/home_providers.dart';
import 'product_card.dart';

/// Responsive product grid driven by [filteredListingsProvider], including
/// loading, error and empty states.
class ProductGridSliver extends ConsumerWidget {
  const ProductGridSliver({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listings = ref.watch(filteredListingsProvider);

    return listings.when(
      loading: () =>
          const _GridLayout(itemCount: 4, itemBuilder: _skeletonBuilder),
      error: (_, _) => SliverToBoxAdapter(
        child: ErrorStateView(
          message:
              'We couldn\'t load products. Check your connection and '
              'try again.',
          onRetry: () {
            ref.invalidate(categoriesProvider);
            ref.invalidate(productCatalogProvider);
          },
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          final catalogEmpty =
              ref.watch(productCatalogProvider).value?.isEmpty ?? true;
          if (catalogEmpty) {
            return const SliverToBoxAdapter(child: NoListingsYet());
          }
          return SliverToBoxAdapter(
            child: EmptyStateView(
              icon: Icons.search_off_rounded,
              title: 'No matching products',
              message: 'Try a different search term or adjust your filters.',
              actionLabel: 'Clear search & filters',
              onAction: ref.read(productFilterProvider.notifier).clearAll,
            ),
          );
        }
        return _GridLayout(
          itemCount: items.length,
          itemBuilder: (context, index) => FadeSlideIn(
            key: ValueKey(items[index].id),
            index: index,
            child: ProductCard(listing: items[index]),
          ),
        );
      },
    );
  }

  static Widget _skeletonBuilder(BuildContext context, int index) =>
      const _ProductCardSkeleton();
}

class _GridLayout extends StatelessWidget {
  const _GridLayout({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final NullableIndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final extent = ProductCard.tileExtent(context);
    return SliverPadding(
      padding: AppSpacing.pagePadding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          final columns = cardColumns(width);
          return SliverGrid.builder(
            itemCount: itemCount,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
              mainAxisExtent: extent,
            ),
            itemBuilder: itemBuilder,
          );
        },
      ),
    );
  }
}

class _ProductCardSkeleton extends StatelessWidget {
  const _ProductCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: AppColors.border),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(
              height: ProductCard.imageHeight,
              width: double.infinity,
              radius: 0,
            ),
            Padding(
              padding: EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 70, height: 9),
                  SizedBox(height: 8),
                  SkeletonBox(width: double.infinity, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 100, height: 11),
                  SizedBox(height: 8),
                  SkeletonBox(width: 60, height: 11),
                  SizedBox(height: 14),
                  SkeletonBox(width: double.infinity, height: 30),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown while nobody has listed a product yet: invites suppliers to list
/// and buyers to post what they need.
class NoListingsYet extends ConsumerWidget {
  const NoListingsYet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => EmptyStateView(
    icon: Icons.storefront_rounded,
    title: 'No products listed yet',
    message:
        'U-TRADE is just getting started. Be among the first suppliers to '
        'showcase your products, or tell suppliers what you need.',
    // Suppliers go to listing (or verification); others to sign up.
    actionLabel: switch (ref.watch(sellerStageProvider)) {
      SellerStage.verified => 'List a Product',
      SellerStage.notSupplier || null => 'Start Selling',
      _ => 'Get Verified to Sell',
    },
    onAction: () => context.push(switch (ref.read(sellerStageProvider)) {
      SellerStage.verified => AppRoutes.newProduct,
      SellerStage.notSupplier || null => AppRoutes.becomeSupplier,
      SellerStage.needsCompany => AppRoutes.companyProfile,
      _ => AppRoutes.verification,
    }),
    secondaryActionLabel: 'Post a Buying Request',
    onSecondaryAction: () {
      final member = requireMember(
        context,
        reason: 'Sign in to post a buying request.',
        returnTo: AppRoutes.rfqs,
      );
      if (member != null) context.push(AppRoutes.newRequest);
    },
  );
}
