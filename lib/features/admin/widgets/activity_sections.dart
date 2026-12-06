import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/admin_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/admin_records.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

class ActivitySection extends ConsumerWidget {
  const ActivitySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(adminLogsProvider),
      builder: (logs) => AdminListView<AdminLogEntry>(
        items: logs,
        emptyTitle: 'No admin activity yet',
        header: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Every admin change is recorded here automatically and can\'t be '
            'edited or deleted.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        searchText: (e) =>
            '${e.action} ${e.target} ${e.adminEmail} ${e.details ?? ''}',
        itemBuilder: (context, e) {
          final t = e.at.toLocal();
          return AdminTile(
            leading: Icon(Icons.history_rounded, color: AppColors.navy),
            title: e.action,
            subtitle: [
              e.target,
              ?e.details,
              '${e.adminEmail} · ${Formatters.date(t)} '
                  '${t.hour.toString().padLeft(2, '0')}:'
                  '${t.minute.toString().padLeft(2, '0')}',
            ].join('\n'),
          );
        },
      ),
    );
  }
}

class AdminsSection extends ConsumerWidget {
  const AdminsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSuper = ref.watch(isSuperAdminProvider);
    final textTheme = Theme.of(context).textTheme;
    return AdminAsync(
      value: ref.watch(adminMembersProvider),
      builder: (admins) => ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AdminTile(
            leading: Icon(Icons.shield_outlined, color: AppColors.verified),
            title: superAdminEmail,
            subtitle:
                'Super-admin (built in). Can grant and revoke admin access.',
            chips: [AdminChip('Super-admin', color: AppColors.verified)],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final a in admins) ...[
            AdminTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: a.email,
              subtitle: [
                a.name,
                if (a.grantedAt != null)
                  'since ${Formatters.date(a.grantedAt!)}',
              ].join(' · '),
              actions: [
                if (isSuper)
                  AdminAction(
                    'Revoke',
                    destructive: true,
                    onPressed: () => runAdminAction(
                      context,
                      ref,
                      (repo, by) => repo.revokeAdmin(by, a),
                      done: '${a.email} is no longer an admin',
                      confirm: 'Remove admin access for ${a.email}?',
                      confirmLabel: 'Revoke',
                      destructive: true,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(
            isSuper
                ? 'To add an admin, open Members, choose the person and tap '
                      '"Make Admin".'
                : 'Only the super-admin can add or remove admins.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
