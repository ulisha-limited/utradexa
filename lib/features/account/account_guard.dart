import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/router/app_routes.dart';
import '../../core/widgets/app_button.dart';
import '../../models/user_profile.dart';
import 'providers/account_providers.dart';

/// Returns the signed-in member's profile, or explains what's needed (sign in,
/// finish the profile, or a supplier account) and returns `null`.
///
/// [returnTo] is where sign-in should come back to.
UserProfile? requireMember(
  BuildContext context, {
  required String reason,
  UserRole? role,
  String? returnTo,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final uid = container.read(currentUidProvider);
  final profile = container.read(currentProfileProvider);

  if (uid == null) {
    showSignInSheet(context, reason: reason, returnTo: returnTo);
    return null;
  }
  if (profile == null) {
    context.push(AppRoutes.completeProfile);
    return null;
  }
  if (profile.isSuspended) {
    showInfoSheet(
      context,
      title: 'Account suspended',
      message:
          'Your account has been suspended by U-TRADE, so you can browse but '
          'not list, quote or message. Contact U-TRADE support for help.',
    );
    return null;
  }
  if (role == UserRole.supplier && !profile.isSupplier) {
    showSupplierOnlySheet(context, reason: reason);
    return null;
  }
  return profile;
}

Future<void> showSignInSheet(
  BuildContext context, {
  required String reason,
  String? returnTo,
}) {
  final from = returnTo == null ? '' : '?from=$returnTo';
  return _sheet(
    context,
    icon: Icons.lock_outline_rounded,
    title: 'Sign in to continue',
    message: reason,
    primaryLabel: 'Sign In',
    onPrimary: (sheet) {
      Navigator.of(sheet).pop();
      context.push('${AppRoutes.login}$from');
    },
    secondaryLabel: 'Create Account',
    onSecondary: (sheet) {
      Navigator.of(sheet).pop();
      context.push('${AppRoutes.signUp}$from');
    },
  );
}

Future<void> showSupplierOnlySheet(
  BuildContext context, {
  required String reason,
}) => _sheet(
  context,
  icon: Icons.storefront_outlined,
  title: 'Supplier account needed',
  message: '$reason Set up your company profile to start selling.',
  primaryLabel: 'Become a Supplier',
  onPrimary: (sheet) {
    Navigator.of(sheet).pop();
    context.push(AppRoutes.becomeSupplier);
  },
  secondaryLabel: 'Not Now',
  onSecondary: (sheet) => Navigator.of(sheet).pop(),
);

Future<void> showInfoSheet(
  BuildContext context, {
  required String title,
  required String message,
}) => _sheet(
  context,
  icon: Icons.info_outline_rounded,
  title: title,
  message: message,
  primaryLabel: 'Got it',
  onPrimary: (sheet) => Navigator.of(sheet).pop(),
);

Future<void> _sheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String primaryLabel,
  required void Function(BuildContext sheet) onPrimary,
  String? secondaryLabel,
  void Function(BuildContext sheet)? onSecondary,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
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
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: AppRadius.mdAll,
              ),
              child: Icon(icon, color: AppColors.primary, size: 26),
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
              label: primaryLabel,
              expand: true,
              onPressed: () => onPrimary(sheet),
            ),
            if (secondaryLabel != null) ...[
              const SizedBox(height: AppSpacing.xs),
              AppButton(
                label: secondaryLabel,
                variant: AppButtonVariant.secondary,
                expand: true,
                onPressed: () => onSecondary?.call(sheet),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Inline card for tabs that need an account (Messages, My Requests…).
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.returnTo,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? returnTo;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final from = returnTo == null ? '' : '?from=$returnTo';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.primary, size: 34),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: 'Sign In',
                expand: true,
                onPressed: () => context.push('${AppRoutes.login}$from'),
              ),
              const SizedBox(height: AppSpacing.xs),
              AppButton(
                label: 'Create Account',
                variant: AppButtonVariant.secondary,
                expand: true,
                onPressed: () => context.push('${AppRoutes.signUp}$from'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
