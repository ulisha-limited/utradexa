import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../account/providers/account_providers.dart';

/// Explains selling on U-TRADE and routes each kind of visitor onward:
/// guests sign up as suppliers, buyers set up a company, suppliers go to
/// their store.
class BecomeSupplierScreen extends ConsumerWidget {
  const BecomeSupplierScreen({super.key});

  static const _benefits = [
    (
      Icons.inventory_2_outlined,
      'List your products',
      'Add specifications, '
          'minimum order and photos.',
    ),
    (
      Icons.request_quote_outlined,
      'Answer buying requests',
      'Send '
          'quotations directly to buyers looking for your products.',
    ),
    (
      Icons.chat_bubble_outline_rounded,
      'Talk to buyers',
      'Receive enquiries '
          'and negotiate in private messages.',
    ),
    (
      Icons.verified_outlined,
      'Get verified',
      'U-TRADE reviews new '
          'companies before awarding the Verified badge.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final profile = ref.watch(currentProfileProvider);
    final textTheme = Theme.of(context).textTheme;

    final List<Widget> actions;
    if (uid == null) {
      actions = [
        AppButton(
          label: 'Create Supplier Account',
          expand: true,
          size: AppButtonSize.large,
          onPressed: () => context.push('${AppRoutes.signUp}?role=supplier'),
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton(
          label: 'I Already Have an Account',
          variant: AppButtonVariant.secondary,
          expand: true,
          size: AppButtonSize.large,
          onPressed: () => context.push(
            '${AppRoutes.login}?from=${AppRoutes.becomeSupplier}',
          ),
        ),
      ];
    } else if (profile?.isSupplier ?? false) {
      actions = [
        Text(
          'You already have a supplier account.',
          style: textTheme.titleSmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          label: 'Manage My Products',
          expand: true,
          size: AppButtonSize.large,
          onPressed: () => context.go(AppRoutes.products),
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton(
          label: 'Company Profile',
          variant: AppButtonVariant.secondary,
          expand: true,
          size: AppButtonSize.large,
          onPressed: () => context.push(AppRoutes.companyProfile),
        ),
      ];
    } else {
      actions = [
        AppButton(
          label: 'Set Up Company Profile',
          expand: true,
          size: AppButtonSize.large,
          onPressed: () => context.push(AppRoutes.companyProfile),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Your account will switch to a supplier account. Your buying '
          'requests and messages stay as they are.',
          style: textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ];
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Become a Supplier')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.orangeSoft,
                borderRadius: AppRadius.lgAll,
              ),
              child: const Icon(
                Icons.storefront_rounded,
                color: AppColors.orange,
                size: 32,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Sell to buyers worldwide', style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Create your company profile, list your products and respond '
              'to buyers sourcing on U-TRADE.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final (icon, title, body) in _benefits)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: AppRadius.mdAll,
                      ),
                      child: Icon(icon, color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(body, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            ...actions,
          ],
        ),
      ),
    );
  }
}
