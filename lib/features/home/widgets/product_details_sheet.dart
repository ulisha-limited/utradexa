import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/star_rating.dart';
import '../../../core/widgets/verification_badge.dart';
import '../../../models/product_listing.dart';
import '../../../models/supplier.dart';
import 'product_actions.dart';
import 'product_card.dart';

/// Quick product preview. A full product page arrives in a later phase.
Future<void> showProductDetailsSheet(
  BuildContext context,
  ProductListing listing,
) {
  // Desktop: a centred dialog reads better than a full-width sheet.
  if (MediaQuery.sizeOf(context).width >= 900) {
    return showDialog<void>(
      context: context,
      builder: (dialog) {
        final size = MediaQuery.sizeOf(dialog);
        return Dialog(
          clipBehavior: Clip.antiAlias,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(24)),
          ),
          child: SizedBox(
            width: 720,
            height: (size.height * 0.86).clamp(420.0, 900.0),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: _ProductDetails(
                    listing: listing,
                    controller: ScrollController(),
                  ),
                ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(dialog).pop(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, controller) =>
          _ProductDetails(listing: listing, controller: controller),
    ),
  );
}

class _ProductDetails extends StatelessWidget {
  const _ProductDetails({required this.listing, required this.controller});

  final ProductListing listing;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final product = listing.product;
    final supplier = listing.supplier;

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            children: [
              ClipRRect(
                borderRadius: AppRadius.lgAll,
                child: SizedBox(
                  height: 200,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AppImage(
                        source: product.imageUrl,
                        semanticLabel: product.name,
                        fallbackIcon: Icons.inventory_2_outlined,
                      ),
                      Positioned(
                        top: AppSpacing.sm,
                        right: AppSpacing.sm,
                        child: FavouriteButton(listing: listing, size: 40),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                listing.categoryName.toUpperCase(),
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(product.name, style: textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              Text(
                product.description,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _SupplierPanel(
                supplier: supplier,
                fallbackName: listing.supplierName,
              ),
              const SizedBox(height: AppSpacing.md),
              _DetailTable(
                rows: [
                  ('Origin', product.country),
                  ('Unit of trade', product.unit),
                  if (product.minOrder != null)
                    ('Minimum order', product.minOrder!),
                  ('Category', listing.categoryName),
                  ('Listed', Formatters.date(product.createdAt)),
                  ('Price', 'On request — negotiated via quotation'),
                ],
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: AppButton(
              label: AppStrings.requestQuote,
              icon: Icons.request_quote_outlined,
              expand: true,
              size: AppButtonSize.large,
              onPressed: () => ProductActions.requestQuote(context, listing),
            ),
          ),
        ),
      ],
    );
  }
}

class _SupplierPanel extends StatelessWidget {
  const _SupplierPanel({required this.supplier, required this.fallbackName});

  final Supplier? supplier;
  final String fallbackName;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status =
        supplier?.verificationStatus ?? VerificationStatus.unverified;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.backgroundLight,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(Icons.storefront_rounded, color: AppColors.navy),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      supplier?.name ?? fallbackName,
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (supplier?.businessType != null)
                          supplier!.businessType!,
                        if (supplier != null) supplier!.country,
                      ].join(' · '),
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              VerificationBadge(status: status),
              if ((supplier?.ratingCount ?? 0) > 0)
                RatingLabel(
                  rating: supplier!.rating,
                  count: supplier!.ratingCount,
                ),
              if ((supplier?.dealsCompleted ?? 0) > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.orangeSoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.handshake_outlined,
                        size: 14,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${supplier!.dealsCompleted} '
                        '${supplier!.dealsCompleted == 1 ? 'deal' : 'deals'} '
                        'completed on U-TRADE',
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (status != VerificationStatus.verified) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This business has not completed U-TRADE verification. '
              'Carry out your own due diligence before trading.',
              style: textTheme.bodySmall,
            ),
          ],
          if (supplier != null) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push(AppRoutes.supplier(supplier!.id));
              },
              icon: const Icon(Icons.storefront_outlined, size: 18),
              label: const Text('Visit Store'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailTable extends StatelessWidget {
  const _DetailTable({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final (label, value) in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(label, style: textTheme.bodySmall),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
