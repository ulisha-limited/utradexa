import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/motion.dart';
import '../../account/providers/account_providers.dart';
import '../verification_providers.dart';

/// A supplier's path to selling, with the next thing to do:
/// company profile → verified → first product → first quotation.
class SellerStatusCard extends ConsumerWidget {
  const SellerStatusCard({super.key, this.compact = false});

  /// Hides the checklist (for banners).
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(sellerStageProvider);
    if (stage == null || !stage.isSupplier) return const SizedBox.shrink();
    final products = ref.watch(myProductsProvider).value ?? const [];
    final quotes = ref.watch(sentQuotesProvider).value ?? const [];
    final reason = ref.watch(myVerificationProvider).value?.rejectionReason;
    final textTheme = Theme.of(context).textTheme;

    final steps = [
      ('Company profile', stage != SellerStage.needsCompany),
      ('Identity verified', stage == SellerStage.verified),
      ('First product listed', products.isNotEmpty),
      ('First quotation sent', quotes.isNotEmpty),
    ];
    final done = steps.where((s) => s.$2).length;

    final (icon, color, title, message, cta, route) = switch (stage) {
      SellerStage.needsCompany => (
        Icons.business_rounded,
        AppColors.primary,
        'Set up your company',
        'Add your company profile so buyers know who they\'re trading with.',
        'Set Up Company',
        AppRoutes.companyProfile,
      ),
      SellerStage.needsVerification => (
        Icons.verified_user_outlined,
        AppColors.orange,
        'Verify your business to start selling',
        'Only verified suppliers can list products. It takes about 5 minutes: '
            'business details, an ID and a selfie.',
        'Verify Now',
        AppRoutes.verification,
      ),
      SellerStage.underReview => (
        Icons.manage_search_rounded,
        AppColors.primary,
        'Verification under review',
        'We\'re checking your documents (usually 1–2 business days). '
            'You\'ll be notified when it\'s done.',
        'View Status',
        AppRoutes.verification,
      ),
      SellerStage.rejected => (
        Icons.report_gmailerrorred_rounded,
        AppColors.error,
        'Verification needs changes',
        (reason ?? '').isEmpty
            ? 'Update your details and submit again.'
            : 'Reviewer\'s note: $reason',
        'Fix & Resubmit',
        AppRoutes.verification,
      ),
      _ => (
        Icons.verified_rounded,
        AppColors.verified,
        products.isEmpty
            ? 'You\'re verified! List your first product'
            : 'Verified supplier',
        products.isEmpty
            ? 'Buyers can now find you. Add products with photos and '
                  'minimum orders.'
            : 'Keep your listings fresh and reply to buying requests quickly.',
        products.isEmpty ? 'Add Product' : 'Add Another Product',
        AppRoutes.newProduct,
      ),
    };

    // Fully set-up verified sellers only need the compact reminder.
    if (stage == SellerStage.verified && done == steps.length && !compact) {
      return const SizedBox.shrink();
    }

    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withValues(alpha: 0.12), AppColors.background],
          ),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProgressRing(
                  value: done / steps.length,
                  color: color,
                  icon: icon,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        message,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!compact) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final (i, (label, ok)) in steps.indexed)
                    FadeSlideIn(
                      index: i + 1,
                      offset: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ok
                              ? AppColors.verifiedSoft
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: ok
                                ? AppColors.verified.withValues(alpha: 0.4)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              ok
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 14,
                              color: ok
                                  ? AppColors.verified
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              label,
                              style: textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: ok
                                    ? AppColors.verified
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: cta,
              size: AppButtonSize.small,
              variant: stage == SellerStage.needsVerification
                  ? AppButtonVariant.accent
                  : AppButtonVariant.primary,
              trailingIcon: Icons.arrow_forward_rounded,
              onPressed: () => context.push(route),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.value,
    required this.color,
    required this.icon,
  });

  final double value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 52,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: Motion.reduced(context) ? Duration.zero : Motion.slow,
        curve: Motion.curve,
        builder: (context, v, child) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: v,
                strokeWidth: 4,
                backgroundColor: color.withValues(alpha: 0.15),
                color: color,
              ),
            ),
            child!,
          ],
        ),
        child: Icon(icon, color: color, size: 24),
      ),
    );
  }
}
