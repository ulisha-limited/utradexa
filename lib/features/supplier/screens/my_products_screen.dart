import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/gradient_fab.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/verification_badge.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/product.dart';
import '../../account/providers/account_providers.dart';
import '../../account/providers/plan_providers.dart';
import '../../home/providers/home_providers.dart';
import '../../verification/verification_providers.dart';
import '../../verification/widgets/seller_status_card.dart';

/// Supplier's Products tab: their own listings with add/edit/hide/delete.
class MyProductsScreen extends ConsumerWidget {
  const MyProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(myProductsProvider);
    final supplier = ref.watch(mySupplierProvider).value;
    final textTheme = Theme.of(context).textTheme;
    final canList = ref.watch(sellerStageProvider)?.canListProducts ?? false;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: const PageTitle(
          title: 'My Products',
          subtitle: 'Manage what buyers see from your company',
        ),
        actions: [
          IconButton(
            tooltip: 'Company profile',
            icon: const Icon(Icons.business_outlined),
            onPressed: () => context.push(AppRoutes.companyProfile),
          ),
        ],
      ),
      // Listing is for verified suppliers only.
      floatingActionButton: AnimatedSwitcher(
        duration: Motion.medium,
        transitionBuilder: (child, a) => ScaleTransition(
          scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
          child: child,
        ),
        child: canList
            ? GradientFab(
                onPressed: () => context.push(AppRoutes.newProduct),
                icon: Icons.add_rounded,
                label: 'Add Product',
              )
            : const SizedBox.shrink(),
      ),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorStateView(
          message: e is TradeException ? e.message : 'Couldn\'t load products.',
          onRetry: () => ref.invalidate(myProductsProvider),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            96,
          ),
          children: [
            if (supplier != null)
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.backgroundLight,
                  borderRadius: AppRadius.lgAll,
                ),
                child: Row(
                  children: [
                    Icon(Icons.storefront_rounded, color: AppColors.navy),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            supplier.name,
                            style: textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${items.length} listed · '
                            '${items.where((p) => p.isActive).length} visible',
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    VerificationBadge(
                      status: supplier.verificationStatus,
                      compact: true,
                    ),
                  ],
                ),
              ),
            if (canList) ...[
              const SizedBox(height: AppSpacing.sm),
              const _UploadAllowance(),
            ],
            const SizedBox(height: AppSpacing.md),
            const SellerStatusCard(),
            const SizedBox(height: AppSpacing.md),
            if (items.isEmpty)
              canList
                  ? EmptyStateView(
                      icon: Icons.inventory_2_outlined,
                      title: 'No products yet',
                      message:
                          'Add your first product so buyers can find you and '
                          'send enquiries.',
                      actionLabel: 'Add Product',
                      onAction: () => context.push(AppRoutes.newProduct),
                    )
                  : const SizedBox.shrink()
            else
              for (final (i, product) in items.indexed) ...[
                FadeSlideIn(
                  index: i,
                  child: _MyProductTile(product: product),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
          ],
        ),
      ),
    );
  }
}

enum _Action { edit, toggle, delete }

class _MyProductTile extends ConsumerWidget {
  const _MyProductTile({required this.product});

  final Product product;

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _Action action,
  ) async {
    final trade = ref.read(tradeRepositoryProvider);
    try {
      switch (action) {
        case _Action.edit:
          await context.push(AppRoutes.editProduct(product.id));
        case _Action.toggle:
          await trade.saveProduct(
            product.copyWith(isActive: !product.isActive),
          );
          ref.invalidate(productCatalogProvider);
          if (context.mounted) {
            showAppSnackBar(
              context,
              product.isActive
                  ? '${product.name} hidden from buyers'
                  : '${product.name} is visible again',
            );
          }
        case _Action.delete:
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: const Text('Delete product?'),
              content: Text(
                '"${product.name}" will be removed from U-TRADE. This can\'t '
                'be undone.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                  ),
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          );
          if (confirmed != true) return;
          await trade.deleteProduct(product.id);
          ref.invalidate(productCatalogProvider);
          if (context.mounted) {
            showAppSnackBar(context, '${product.name} deleted');
          }
      }
    } on TradeException catch (e) {
      if (context.mounted) showAppSnackBar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final category = ref
        .watch(categoriesProvider)
        .value
        ?.where((c) => c.id == product.categoryId)
        .firstOrNull;

    return Material(
      color: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onAction(context, ref, _Action.edit),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: AppRadius.mdAll,
                child: SizedBox.square(
                  dimension: 64,
                  child: AppImage(
                    source: product.imageUrl,
                    fallbackIcon: Icons.inventory_2_outlined,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        category?.name ?? 'Uncategorised',
                        product.unit,
                      ].join(' · '),
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    _StatusChip(active: product.isActive),
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                tooltip: 'Product actions',
                onSelected: (a) => _onAction(context, ref, a),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: _Action.edit, child: Text('Edit')),
                  PopupMenuItem(
                    value: _Action.toggle,
                    child: Text(
                      product.isActive ? 'Hide from buyers' : 'Show to buyers',
                    ),
                  ),
                  const PopupMenuItem(
                    value: _Action.delete,
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.verified : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: active ? AppColors.verifiedSoft : AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        active ? 'Visible' : 'Hidden',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// How many of this month's product uploads are used (Freemium: 2).
class _UploadAllowance extends ConsumerWidget {
  const _UploadAllowance();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(productAllowanceProvider);
    if (a.isUnlimited) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    final full = a.exhausted;
    final color = full ? AppColors.orange : AppColors.primary;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Uploads this month: ${a.used} of ${a.limit}',
                  style: textTheme.titleSmall,
                ),
              ),
              if (full)
                TextButton(
                  onPressed: () => context.push(AppRoutes.plans),
                  child: const Text('Upgrade'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: a.used / a.limit!),
              duration: Motion.slow,
              curve: Motion.curve,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v.clamp(0, 1),
                minHeight: 7,
                backgroundColor: AppColors.border,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            full
                ? 'You\'ve used this month\'s uploads. More from '
                      '${weekdayDate(a.resetsAt)}.'
                : '${a.remaining} left · resets ${weekdayDate(a.resetsAt)}',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
