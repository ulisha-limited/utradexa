import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/responsive.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/billing.dart';
import '../../../models/plan.dart';
import '../../billing/billing_providers.dart';
import '../account_guard.dart';
import '../providers/account_providers.dart';
import '../providers/plan_providers.dart';

/// Compare plans, subscribe or renew online (Paystack / Flutterwave), or
/// request a plan when online payment isn't available for it.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = (ref.watch(plansProvider).value ?? DefaultPlans.all)
        .where((p) => p.isActive)
        .toList();
    final current = ref.watch(myPlanProvider);
    final subscription = ref.watch(mySubscriptionProvider).value;
    final payments = ref.watch(myPaymentsProvider).value ?? const [];
    final request = ref.watch(myPlanRequestProvider).value;
    final pending = request?.status == PlanRequestStatus.pending
        ? request
        : null;
    final online = ref.watch(readyProvidersProvider).isNotEmpty;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Plans & Billing')),
      body: ResponsiveCenter(
        maxWidth: 1100,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text(
              'Choose the plan that fits your business',
              style: textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              online
                  ? 'Pay securely online. Each payment covers one billing '
                        'period; renew any time to extend.'
                  : 'Request a plan and the U-TRADE team will confirm it '
                        'with you.',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _StatusBanner(
              planName: current.name,
              subscription: subscription,
              pendingRequestPlan: pending == null
                  ? null
                  : ref.watch(planByIdProvider(pending.requestedPlanId)).name,
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, c) {
                final columns = c.maxWidth >= 900
                    ? 3
                    : c.maxWidth >= 600
                    ? 2
                    : 1;
                final width =
                    (c.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
                return Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final p in plans)
                      SizedBox(
                        width: width,
                        child: _PlanCard(
                          plan: p,
                          isCurrent: p.id == current.id,
                          isRequested: pending?.requestedPlanId == p.id,
                          canPayOnline: online && p.isPaid,
                          currentIsPaid: current.isPaid,
                        ),
                      ),
                  ],
                );
              },
            ),
            if (payments.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text('Billing history', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              for (final pay in payments) _PaymentRow(payment: pay),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.planName,
    required this.subscription,
    required this.pendingRequestPlan,
  });

  final String planName;
  final Subscription? subscription;
  final String? pendingRequestPlan;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final sub = subscription;
    final active = sub != null && sub.active;
    final days = active ? sub.daysLeft(DateTime.now()) : 0;
    final endingSoon = active && days <= 3;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: endingSoon ? AppColors.orangeSoft : AppColors.primarySoft,
        borderRadius: AppRadius.lgAll,
      ),
      child: Row(
        children: [
          Icon(
            active
                ? Icons.workspace_premium_rounded
                : Icons.account_circle_outlined,
            color: endingSoon ? AppColors.orange : AppColors.primary,
            size: 32,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Current plan: $planName', style: textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  active
                      ? (endingSoon
                            ? 'Ends ${Formatters.date(sub.periodEnd)}. Renew '
                                  'to keep your benefits.'
                            : 'Active until ${Formatters.date(sub.periodEnd)} '
                                  '($days days left).')
                      : pendingRequestPlan != null
                      ? 'Your request for $pendingRequestPlan is awaiting '
                            'review.'
                      : 'Upgrade any time to list more products and send more '
                            'quotations.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({
    required this.plan,
    required this.isCurrent,
    required this.isRequested,
    required this.canPayOnline,
    required this.currentIsPaid,
  });

  final Plan plan;
  final bool isCurrent;
  final bool isRequested;
  final bool canPayOnline;
  final bool currentIsPaid;

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final profile = requireMember(
      context,
      reason: 'Sign in to change your plan.',
    );
    if (profile == null) return;
    try {
      await ref
          .read(tradeRepositoryProvider)
          .requestPlan(
            PlanRequest(
              uid: profile.uid,
              memberName: profile.displayName,
              email: profile.email,
              currentPlanId: profile.planId,
              requestedPlanId: plan.id,
              createdAt: DateTime.now(),
            ),
          );
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Request sent. We\'ll be in touch about the ${plan.name} plan.',
        );
      }
    } on TradeException catch (e) {
      if (context.mounted) showAppSnackBar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final signedIn = ref.watch(currentUidProvider) != null;
    final highlight = plan.featuredBadge;

    final (
      String label,
      VoidCallback? action,
      AppButtonVariant variant,
    ) = switch (null) {
      _ when isCurrent && canPayOnline => (
        'Renew · ${plan.displayPrice}',
        () => startCheckout(context, ref, plan),
        AppButtonVariant.primary,
      ),
      _ when isCurrent => ('Current Plan', null, AppButtonVariant.secondary),
      _ when !plan.isPaid && currentIsPaid => (
        'Included when your plan ends',
        null,
        AppButtonVariant.secondary,
      ),
      _ when canPayOnline => (
        'Subscribe · ${plan.displayPrice}',
        () => startCheckout(context, ref, plan),
        highlight ? AppButtonVariant.accent : AppButtonVariant.primary,
      ),
      _ when isRequested => ('Requested', null, AppButtonVariant.secondary),
      _ => (
        'Request ${plan.name}',
        signedIn ? () => _request(context, ref) : null,
        AppButtonVariant.primary,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadius.lgAll,
        border: Border.all(
          color: isCurrent
              ? AppColors.primary
              : highlight
              ? AppColors.orange
              : AppColors.border,
          width: isCurrent || highlight ? 1.6 : 1,
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(plan.name, style: textTheme.titleLarge)),
              if (isCurrent)
                _Pill('Current', AppColors.primary)
              else if (highlight)
                const _Pill('Most visibility', AppColors.orange),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            plan.displayPrice,
            style: textTheme.headlineSmall?.copyWith(color: AppColors.primary),
          ),
          if (plan.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(plan.description, style: textTheme.bodySmall),
          ],
          const SizedBox(height: AppSpacing.sm),
          for (final f in plan.features)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: AppColors.verified,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(child: Text(f, style: textTheme.bodyMedium)),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: label,
            expand: true,
            variant: variant,
            onPressed: action,
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});

  final PaymentRecord payment;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = switch (payment.status) {
      PaymentStatus.success => AppColors.verified,
      PaymentStatus.failed => AppColors.error,
      _ => AppColors.orange,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.receipt_long_outlined, color: color),
      title: Text(
        '${payment.planName} · ${payment.currency} '
        '${Plan.formatAmount(payment.amount)}',
        style: textTheme.titleSmall,
      ),
      subtitle: Text(
        [
          Formatters.date(payment.createdAt),
          payment.provider?.label ?? '',
          if (payment.periodEnd != null)
            'until ${Formatters.date(payment.periodEnd!)}',
          if (payment.testMode) 'test',
        ].where((s) => s.isNotEmpty).join(' · '),
        style: textTheme.bodySmall,
      ),
      trailing: Text(
        payment.status.label,
        style: textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}
