import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';

/// Shown instead of a form when the member's plan limit is reached.
class PlanLimitScreen extends StatelessWidget {
  const PlanLimitScreen({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        EmptyStateView(
          icon: Icons.workspace_premium_outlined,
          title: 'Plan limit reached',
          message: message,
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppButton(
            label: 'View Plans',
            expand: true,
            onPressed: () => context.pushReplacement(AppRoutes.plans),
          ),
        ),
      ],
    ),
  );
}

/// Explains a plan limit with a way to upgrade, as a bottom sheet.
Future<void> showPlanLimitSheet(
  BuildContext context, {
  required String title,
  required String message,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheet) {
    final textTheme = Theme.of(sheet).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.6, end: 1),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutBack,
            builder: (context, s, child) =>
                Transform.scale(scale: s, child: child),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.orangeSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: AppColors.orange,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          Text(
            message,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'See Plans',
            icon: Icons.workspace_premium_outlined,
            expand: true,
            onPressed: () {
              Navigator.of(sheet).pop();
              context.push(AppRoutes.plans);
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          AppButton(
            label: 'Not Now',
            variant: AppButtonVariant.secondary,
            expand: true,
            onPressed: () => Navigator.of(sheet).pop(),
          ),
        ],
      ),
    );
  },
);
