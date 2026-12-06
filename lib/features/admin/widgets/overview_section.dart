import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/admin_records.dart';
import '../../../models/plan.dart';
import '../../account/providers/plan_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

class OverviewSection extends ConsumerWidget {
  const OverviewSection({super.key, required this.onOpen});

  final ValueChanged<AdminSection> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    final logs = ref.watch(adminLogsProvider).value ?? const <AdminLogEntry>[];
    final plans = ref.watch(plansProvider).value ?? const <Plan>[];
    final textTheme = Theme.of(context).textTheme;

    return AdminAsync(
      value: stats,
      builder: (s) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 1100
              ? 4
              : constraints.maxWidth >= 700
              ? 3
              : 2;
          final cards = [
            StatCard(
              label: 'Members',
              value: s.members,
              icon: Icons.people_outline_rounded,
              detail: '${s.buyers} buyers · ${s.suppliers} suppliers',
              onTap: () => onOpen(AdminSection.members),
            ),
            StatCard(
              label: 'Awaiting verification',
              value: s.pendingVerification,
              icon: Icons.pending_actions_outlined,
              color: AppColors.orange,
              detail: '${s.verifiedSuppliers} verified',
              onTap: () => onOpen(AdminSection.verification),
            ),
            StatCard(
              label: 'Products',
              value: s.products,
              icon: Icons.inventory_2_outlined,
              detail: '${s.activeProducts} visible',
              onTap: () => onOpen(AdminSection.products),
            ),
            StatCard(
              label: 'Buying requests',
              value: s.requests,
              icon: Icons.campaign_outlined,
              detail: '${s.openRequests} open',
              onTap: () => onOpen(AdminSection.requests),
            ),
            StatCard(
              label: 'Quotations',
              value: s.quotes,
              icon: Icons.request_quote_outlined,
              detail: '${s.acceptedQuotes} accepted',
              onTap: () => onOpen(AdminSection.quotations),
            ),
            StatCard(
              label: 'Conversations',
              value: s.conversations,
              icon: Icons.forum_outlined,
              onTap: () => onOpen(AdminSection.conversations),
            ),
            StatCard(
              label: 'Plan requests',
              value: s.pendingPlanRequests,
              icon: Icons.workspace_premium_outlined,
              color: AppColors.orange,
              detail: 'pending review',
              onTap: () => onOpen(AdminSection.plans),
            ),
            StatCard(
              label: 'Suspended',
              value: s.suspended,
              icon: Icons.block_outlined,
              color: AppColors.error,
              onTap: () => onOpen(AdminSection.members),
            ),
          ];

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                childAspectRatio: columns == 2 ? 1.25 : 1.6,
                children: cards,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Members by plan', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              for (final plan in plans)
                _PlanBar(
                  label: plan.name,
                  count: s.membersByPlan[plan.id] ?? 0,
                  total: s.members,
                ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent admin activity',
                      style: textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => onOpen(AdminSection.activity),
                    child: const Text('View all'),
                  ),
                ],
              ),
              if (logs.isEmpty)
                Text('No admin actions yet.', style: textTheme.bodySmall)
              else
                for (final e in logs.take(6))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history_rounded, size: 20),
                    title: Text('${e.action}: ${e.target}'),
                    subtitle: Text(
                      '${e.adminEmail} · ${Formatters.date(e.at)}',
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _PlanBar extends StatelessWidget {
  const _PlanBar({
    required this.label,
    required this.count,
    required this.total,
  });

  final String label;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 90, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: AppRadius.smAll,
              child: LinearProgressIndicator(
                value: share,
                minHeight: 10,
                backgroundColor: AppColors.backgroundLight,
              ),
            ),
          ),
          SizedBox(width: 48, child: Text('$count', textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}
