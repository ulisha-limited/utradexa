import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/app_button.dart';

/// Supplier recruitment call-to-action, using the orange accent.
class SupplierBanner extends StatelessWidget {
  const SupplierBanner({super.key, required this.onBecomeSupplier});

  final VoidCallback onBecomeSupplier;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: AppSpacing.pagePadding,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.orangeSoft,
          borderRadius: AppRadius.xlAll,
          border: Border.all(color: AppColors.orange.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Decorative rings
            const Positioned(
              right: -36,
              top: -36,
              child: _Ring(size: 150, opacity: 0.18),
            ),
            const Positioned(
              right: 8,
              bottom: -48,
              child: _Ring(size: 110, opacity: 0.12),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg - 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FOR SUPPLIERS',
                          style: textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFB8530B),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Semantics(
                          header: true,
                          child: Text(
                            AppStrings.supplierTitle,
                            style: textTheme.titleLarge?.copyWith(
                              color: AppColors.navy,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          AppStrings.supplierBody,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.textPrimary.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton(
                          label: AppStrings.supplierCta,
                          icon: Icons.storefront_rounded,
                          variant: AppButtonVariant.accent,
                          size: AppButtonSize.small,
                          onPressed: onBecomeSupplier,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      color: AppColors.orange,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.public_rounded,
                      color: AppColors.navyBrand,
                      size: 30,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.orange.withValues(alpha: opacity),
            width: 18,
          ),
        ),
      ),
    );
  }
}
