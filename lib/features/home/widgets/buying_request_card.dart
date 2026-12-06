import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_button.dart';
import '../../../models/buying_request.dart';
import '../../../models/user_profile.dart';
import '../../account/account_guard.dart';

/// Summary card for a buyer's request for quotation.
class BuyingRequestCard extends StatelessWidget {
  const BuyingRequestCard({
    super.key,
    required this.request,
    this.onView,
    this.viewLabel = AppStrings.viewRequest,
    this.note,
  });

  final BuyingRequest request;

  /// Defaults to the request details sheet.
  final VoidCallback? onView;
  final String viewLabel;

  /// Extra line under the facts, e.g. "3 quotations received".
  final String? note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.productName,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Posted ${Formatters.date(request.postedAt)}',
                        if (request.buyerName != null) request.buyerName!,
                      ].join(' · '),
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (!request.isOpen) const _ClosedTag(),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Fact(
                  icon: Icons.scale_outlined,
                  label: 'Quantity',
                  value: request.quantity,
                ),
              ),
              Expanded(
                child: _Fact(
                  icon: Icons.flag_outlined,
                  label: 'Destination',
                  value: request.destination,
                ),
              ),
              Expanded(
                child: _Fact(
                  icon: Icons.person_pin_circle_outlined,
                  label: 'Buyer location',
                  value: request.buyerLocation,
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(
                  Icons.mark_email_unread_outlined,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.xxs),
                Expanded(
                  child: Text(
                    note!,
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: viewLabel,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.small,
            expand: true,
            semanticLabel: 'View buying request for ${request.productName}',
            onPressed: onView ?? () => showBuyingRequestSheet(context, request),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: AppColors.textSecondary),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClosedTag extends StatelessWidget {
  const _ClosedTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.xs,
      vertical: AppSpacing.xxs,
    ),
    decoration: BoxDecoration(
      color: AppColors.backgroundLight,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: AppColors.border),
    ),
    child: Text(
      'CLOSED',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

/// Full details for a buying request.
Future<void> showBuyingRequestSheet(
  BuildContext context,
  BuyingRequest request,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final textTheme = Theme.of(context).textTheme;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    request.productName,
                    style: textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Buying request · Posted ${Formatters.date(request.postedAt)}',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            for (final (label, value) in [
              ('Quantity required', request.quantity),
              ('Destination', request.destination),
              ('Buyer location', request.buyerLocation),
              ('Date posted', Formatters.date(request.postedAt)),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: textTheme.bodySmall)),
                    Text(
                      value,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            if (request.details != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text('Requirements', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                request.details!,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Submit a Quotation',
              icon: Icons.send_outlined,
              expand: true,
              size: AppButtonSize.large,
              onPressed: () => _submitQuotation(context, request),
            ),
          ],
        ),
      );
    },
  );
}

/// Routes "Submit a Quotation" to the right place for each visitor.
void _submitQuotation(BuildContext sheet, BuyingRequest request) {
  final member = requireMember(
    sheet,
    reason: 'Only supplier accounts can send quotations.',
    role: UserRole.supplier,
    returnTo: AppRoutes.rfqs,
  );
  if (member == null) return;
  if (member.uid == request.buyerId) {
    showAppSnackBar(sheet, 'This is your own request.');
    return;
  }
  final router = GoRouter.of(sheet);
  Navigator.of(sheet).pop();
  router.push(AppRoutes.quote(request.id));
}
