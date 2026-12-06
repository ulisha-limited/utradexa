import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/router/app_routes.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/star_rating.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/verification_badge.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/review_repository.dart';
import '../../data/repositories/trade_repository.dart';
import '../../models/review.dart';
import '../../models/supplier.dart';
import '../account/account_guard.dart';
import '../account/providers/plan_providers.dart';
import '../account/widgets/plan_limit_screen.dart';
import '../home/providers/home_providers.dart';
import '../home/widgets/product_card.dart';
import '../messages/widgets/chat_widgets.dart';

final _supplierProvider = StreamProvider.family<Supplier?, String>(
  (ref, id) => ref.watch(tradeRepositoryProvider).watchSupplier(id),
);

/// A supplier's public storefront: trust signals (verification, rating,
/// completed deals), their products and buyers' reviews.
class SupplierStoreScreen extends ConsumerWidget {
  const SupplierStoreScreen({super.key, required this.supplierId});

  final String supplierId;

  Future<void> _message(BuildContext context, Supplier s) async {
    final me = requireMember(
      context,
      reason: 'Sign in to message ${s.name}.',
      returnTo: AppRoutes.supplier(s.id),
    );
    if (me == null || !context.mounted) return;
    if (me.uid == s.id) return;
    final blocked = await checkNewContact(
      ProviderScope.containerOf(context, listen: false),
      s.id,
    );
    if (!context.mounted) return;
    if (blocked != null) {
      unawaited(
        showPlanLimitSheet(
          context,
          title: 'Weekly seller limit reached',
          message: blocked,
        ),
      );
      return;
    }
    final id = ([me.uid, s.id]..sort()).join('_');
    unawaited(context.push(AppRoutes.chat(id, name: s.name)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supplier = ref.watch(_supplierProvider(supplierId));
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: supplier.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorStateView(
          message: 'Couldn\'t load this company.',
          onRetry: () => ref.invalidate(_supplierProvider(supplierId)),
        ),
        data: (s) {
          if (s == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const EmptyStateView(
                icon: Icons.storefront_outlined,
                title: 'Company not found',
                message: 'It may have been removed.',
              ),
            );
          }
          final products = (ref.watch(productCatalogProvider).value ?? const [])
              .where((l) => l.product.supplierId == s.id)
              .toList();
          final reviews = ref.watch(supplierReviewsProvider(s.id)).value ?? [];
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 210,
                backgroundColor: AppColors.navyBrand,
                foregroundColor: Colors.white,
                title: Text(s.name),
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: _Banner(supplier: s),
                ),
              ),
              SliverToBoxAdapter(
                child: ResponsiveCenter(
                  maxWidth: 1180,
                  child: Padding(
                    padding: pageGutter(context).copyWith(top: AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FadeSlideIn(
                          child: _Stats(
                            supplier: s,
                            productCount: products.length,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FadeSlideIn(
                          index: 1,
                          child: Row(
                            children: [
                              Expanded(
                                child: AppButton(
                                  label: 'Message Supplier',
                                  icon: Icons.chat_bubble_outline_rounded,
                                  onPressed: () => _message(context, s),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if ((s.description ?? '').isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'About',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            s.description!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.5,
                                ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Products (${products.length})',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (products.isEmpty)
                          Text(
                            'No products listed yet.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (products.isNotEmpty)
                SliverPadding(
                  padding: pageGutter(context),
                  sliver: SliverLayoutBuilder(
                    builder: (context, c) {
                      final width = c.crossAxisExtent.clamp(0.0, 1180.0);
                      return SliverGrid.builder(
                        itemCount: products.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cardColumns(width),
                          mainAxisSpacing: AppSpacing.sm,
                          crossAxisSpacing: AppSpacing.sm,
                          mainAxisExtent: ProductCard.tileExtent(context),
                        ),
                        itemBuilder: (context, i) => FadeSlideIn(
                          index: i,
                          child: ProductCard(listing: products[i]),
                        ),
                      );
                    },
                  ),
                ),
              SliverToBoxAdapter(
                child: ResponsiveCenter(
                  maxWidth: 1180,
                  child: Padding(
                    padding: pageGutter(
                      context,
                    ).copyWith(top: AppSpacing.lg, bottom: AppSpacing.xl),
                    child: _Reviews(supplier: s, reviews: reviews),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.supplier});

  final Supplier supplier;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navyDeep, AppColors.navyBrand, Color(0xFF1B4F8C)],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        pageGutter(context).left,
        kToolbarHeight + MediaQuery.paddingOf(context).top + 8,
        pageGutter(context).right,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: ChatAvatar(name: s.name, radius: 34),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    ?s.businessType,
                    s.location,
                    if (s.yearEstablished != null) 'Est. ${s.yearEstablished}',
                  ].join(' · '),
                  style: textTheme.bodySmall?.copyWith(color: Colors.white70),
                ),
                const SizedBox(height: 6),
                VerificationBadge(status: s.verificationStatus, compact: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.supplier, required this.productCount});

  final Supplier supplier;
  final int productCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget stat(Widget value, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: AppRadius.lgAll,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            value,
            const SizedBox(height: 2),
            Text(label, style: textTheme.bodySmall),
          ],
        ),
      ),
    );
    final big = textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    return Row(
      children: [
        stat(
          supplier.ratingCount == 0
              ? Text('New', style: big)
              : Row(
                  children: [
                    Text(supplier.rating.toStringAsFixed(1), style: big),
                    const SizedBox(width: 4),
                    const Icon(Icons.star_rounded, color: Color(0xFFF5A524)),
                  ],
                ),
          supplier.ratingCount == 0
              ? 'No reviews yet'
              : '${supplier.ratingCount} review${supplier.ratingCount == 1 ? '' : 's'}',
        ),
        const SizedBox(width: AppSpacing.sm),
        stat(
          AnimatedCount(value: supplier.dealsCompleted, style: big),
          'Deals completed',
        ),
        const SizedBox(width: AppSpacing.sm),
        stat(AnimatedCount(value: productCount, style: big), 'Products'),
      ],
    );
  }
}

class _Reviews extends StatelessWidget {
  const _Reviews({required this.supplier, required this.reviews});

  final Supplier supplier;
  final List<Review> reviews;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Count of each star level, 5 → 1.
    final counts = [
      for (var s = 5; s >= 1; s--) reviews.where((r) => r.rating == s).length,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Reviews', style: textTheme.titleLarge),
        const SizedBox(height: 2),
        Text(
          'Only buyers who completed a deal with ${supplier.name} on U-TRADE '
          'can leave a review.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (reviews.isEmpty)
          Text('No reviews yet.', style: textTheme.bodyMedium)
        else ...[
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${5 - i}★')),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: counts[i] / reviews.length),
                        duration: Motion.slow,
                        curve: Motion.curve,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 8,
                          backgroundColor: AppColors.border,
                          color: const Color(0xFFF5A524),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    child: Text('${counts[i]}', textAlign: TextAlign.end),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          for (final (i, r) in reviews.indexed)
            FadeSlideIn(
              index: i,
              child: Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: AppRadius.lgAll,
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ChatAvatar(name: r.buyerName, radius: 14),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(r.buyerName, style: textTheme.titleSmall),
                        ),
                        StarRating(rating: r.rating.toDouble()),
                      ],
                    ),
                    if (r.comment.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(r.comment, style: textTheme.bodyMedium),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (r.dealTitle.isNotEmpty) 'Bought ${r.dealTitle}',
                        Formatters.date(r.createdAt),
                      ].join(' · '),
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
