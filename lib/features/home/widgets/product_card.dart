import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/countries.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/star_rating.dart';
import '../../../models/product_listing.dart';
import '../providers/favourites_provider.dart';
import 'product_actions.dart';
import 'product_details_sheet.dart';

/// Marketplace product card. Never shows a price — buyers request quotes.
///
/// Photo first (with origin, verification and featured badges), then the
/// product, its supplier and key trade terms. On pointer devices the card
/// lifts and the photo zooms gently on hover.
class ProductCard extends StatefulWidget {
  const ProductCard({super.key, required this.listing});

  final ProductListing listing;

  /// Height of the image area; also used to compute grid tile extent.
  static const double imageHeight = 148;

  /// Grid tile height for the current text scale, so text never overflows.
  static double tileExtent(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return imageHeight + 96 + 78 * scale;
  }

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final product = listing.product;
    final textTheme = Theme.of(context).textTheme;
    final reduced = Motion.reduced(context);
    final hover = _hover && !reduced;
    final minOrder = product.minOrder?.trim() ?? '';

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.fast,
        curve: Motion.curve,
        transform: Matrix4.translationValues(0, hover ? -4 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgAll,
          boxShadow: hover
              ? const [
                  BoxShadow(
                    color: Color(0x22102A43),
                    blurRadius: 28,
                    offset: Offset(0, 14),
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Color(0x0A102A43),
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ],
        ),
        child: Semantics(
          container: true,
          label:
              '${product.name}, ${listing.categoryName}, '
              'supplied by ${listing.supplierName}, ${product.country}',
          child: Material(
            color: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.lgAll,
              side: BorderSide(
                color: hover
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : AppColors.border,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => showProductDetailsSheet(context, listing),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: ProductCard.imageHeight,
                    child: _Photo(listing: listing, hover: hover),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            listing.categoryName.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 9.5,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _SupplierRow(listing: listing),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              if (minOrder.isNotEmpty) ...[
                                Flexible(
                                  child: _TermChip(
                                    icon: Icons.inventory_2_outlined,
                                    text: 'MOQ $minOrder',
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: _TermChip(
                                  icon: Icons.scale_outlined,
                                  text: product.unit,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          LayoutBuilder(
                            builder: (context, box) => AppButton(
                              label: AppStrings.requestQuote,
                              // Icon only where the label still fits.
                              icon: box.maxWidth >= 190
                                  ? Icons.request_quote_outlined
                                  : null,
                              size: AppButtonSize.small,
                              expand: true,
                              semanticLabel:
                                  'Request a quote for ${product.name}',
                              onPressed: () =>
                                  ProductActions.requestQuote(context, listing),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Product photo with a soft bottom scrim and its badges.
class _Photo extends StatelessWidget {
  const _Photo({required this.listing, required this.hover});

  final ProductListing listing;
  final bool hover;

  @override
  Widget build(BuildContext context) {
    final product = listing.product;
    final code = Countries.codeFor(product.country);
    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedScale(
          scale: hover ? 1.07 : 1,
          duration: Motion.slow,
          curve: Motion.curve,
          child: AppImage(
            source: product.imageUrl,
            semanticLabel: product.name,
            fallbackIcon: Icons.inventory_2_outlined,
          ),
        ),
        // Scrim so the origin pill stays readable on any photo.
        if (product.imageUrl.isNotEmpty)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 56,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x55000000)],
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: AppSpacing.xs,
          left: AppSpacing.xs,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (listing.isFeatured) ...[
                const FeaturedTag(),
                const SizedBox(height: 4),
              ],
              if (listing.isSupplierVerified) const _VerifiedTag(),
            ],
          ),
        ),
        Positioned(
          top: AppSpacing.xs,
          right: AppSpacing.xs,
          child: FavouriteButton(listing: listing, size: 32),
        ),
        Positioned(
          left: AppSpacing.xs,
          bottom: AppSpacing.xs,
          right: 72,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (code != null)
                    Text(
                      Countries.flag(code),
                      style: const TextStyle(fontSize: 11),
                    )
                  else
                    const Icon(
                      Icons.place_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      product.country,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // "Quick view" hint on hover (pointer devices).
        Positioned(
          right: AppSpacing.xs,
          bottom: AppSpacing.xs,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: hover ? 1 : 0,
              duration: Motion.fast,
              child: AnimatedSlide(
                offset: hover ? Offset.zero : const Offset(0, 0.4),
                duration: Motion.fast,
                curve: Motion.curve,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 12,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Quick view',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VerifiedTag extends StatelessWidget {
  const _VerifiedTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.verified,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_rounded, size: 11, color: Colors.white),
        SizedBox(width: 3),
        Text(
          'VERIFIED',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

class _SupplierRow extends StatelessWidget {
  const _SupplierRow({required this.listing});

  final ProductListing listing;

  @override
  Widget build(BuildContext context) {
    final verified = listing.isSupplierVerified;
    final name = listing.supplierName;
    return Row(
      children: [
        CircleAvatar(
          radius: 10,
          backgroundColor: AppColors.primarySoft,
          child: Text(
            name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if ((listing.supplier?.ratingCount ?? 0) > 0) ...[
          const SizedBox(width: 4),
          RatingLabel(
            rating: listing.supplier!.rating,
            count: listing.supplier!.ratingCount,
            size: 10,
          ),
        ],
        const SizedBox(width: 3),
        verified
            ? Tooltip(
                message: 'Verified supplier',
                child: Icon(
                  Icons.verified_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              )
            : Tooltip(
                message: 'Supplier not yet verified',
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 13,
                  color: AppColors.textSecondary,
                ),
              ),
      ],
    );
  }
}

/// A compact trade term (minimum order, unit).
class _TermChip extends StatelessWidget {
  const _TermChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.backgroundLight,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: AppColors.textSecondary),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Marks listings from suppliers on a plan with the featured badge.
class FeaturedTag extends StatelessWidget {
  const FeaturedTag({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.orange,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.workspace_premium, size: 11, color: AppColors.navyBrand),
        SizedBox(width: 2),
        Text(
          'FEATURED',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.navyBrand,
          ),
        ),
      ],
    ),
  );
}

/// Heart toggle. Rebuilds only when this product's saved state changes.
class FavouriteButton extends ConsumerWidget {
  const FavouriteButton({super.key, required this.listing, this.size = 34});

  final ProductListing listing;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(
      favouritesProvider.select((ids) => ids.contains(listing.id)),
    );

    return Semantics(
      button: true,
      toggled: saved,
      label: saved
          ? 'Remove ${listing.product.name} from favourites'
          : 'Save ${listing.product.name} to favourites',
      excludeSemantics: true,
      child: Material(
        color: AppColors.background.withValues(alpha: 0.92),
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: const Color(0x33000000),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => ProductActions.toggleFavourite(context, ref, listing),
          child: SizedBox.square(
            dimension: size,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(saved),
                size: size * 0.55,
                color: saved ? AppColors.orange : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
