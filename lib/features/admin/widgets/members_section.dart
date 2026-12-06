import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/admin_records.dart';
import '../../../models/plan.dart';
import '../../../models/user_profile.dart';
import '../../account/providers/plan_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

class MembersSection extends ConsumerWidget {
  const MembersSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admins = {
      for (final a
          in ref.watch(adminMembersProvider).value ?? const <AdminMember>[])
        a.uid,
    };
    return AdminAsync(
      value: ref.watch(adminUsersProvider),
      builder: (users) => AdminListView<UserProfile>(
        items: users,
        emptyTitle: 'No members',
        searchText: (u) =>
            '${u.fullName} ${u.email} ${u.companyName ?? ''} ${u.country}',
        filters: {
          'Buyers': (u) => u.isBuyer,
          'Suppliers': (u) => u.isSupplier,
          'Suspended': (u) => u.isSuspended,
          'Paid plans': (u) => u.planId != Plan.freeId,
        },
        itemBuilder: (context, u) =>
            _MemberTile(user: u, isAdmin: admins.contains(u.uid)),
      ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({required this.user, required this.isAdmin});

  final UserProfile user;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planByIdProvider(user.planId));
    return AdminTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.primarySoft,
        child: Text(
          user.fullName.isEmpty ? '?' : user.fullName[0].toUpperCase(),
          style: TextStyle(color: AppColors.primary),
        ),
      ),
      title: user.displayName,
      subtitle: [
        if (user.companyName != null) user.fullName,
        user.email,
        user.country,
        if (user.createdAt != null)
          'joined ${Formatters.date(user.createdAt!)}',
      ].join(' · '),
      chips: [
        AdminChip(user.role.label),
        AdminChip(plan.name, color: AppColors.navy),
        if (user.isSuspended) AdminChip('Suspended', color: AppColors.error),
        if (isAdmin) AdminChip('Admin', color: AppColors.verified),
      ],
      onTap: () => showMemberSheet(context, user: user, isAdmin: isAdmin),
    );
  }
}

/// Member details and actions: role, plan, suspension, admin access.
Future<void> showMemberSheet(
  BuildContext context, {
  required UserProfile user,
  required bool isAdmin,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MemberSheet(user: user, isAdmin: isAdmin),
  );
}

class _MemberSheet extends ConsumerWidget {
  const _MemberSheet({required this.user, required this.isAdmin});

  final UserProfile user;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final plans = ref.watch(plansProvider).value ?? DefaultPlans.all;
    final isSuper = ref.watch(isSuperAdminProvider);
    final me = ref.watch(adminActorProvider)?.uid;

    Future<void> done(Future<bool> run) async {
      if (await run && context.mounted) Navigator.of(context).pop();
    }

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
          Text(user.displayName, style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.xxs),
          SelectableText(
            [user.fullName, user.email, user.country, ?user.phone].join('\n'),
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 2),
          SelectableText('UID: ${user.uid}', style: textTheme.bodySmall),
          const Divider(height: AppSpacing.xl),
          Text('Role', style: textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          SegmentedButton<UserRole>(
            segments: const [
              ButtonSegment(value: UserRole.buyer, label: Text('Buyer')),
              ButtonSegment(value: UserRole.supplier, label: Text('Supplier')),
            ],
            selected: {user.role},
            onSelectionChanged: (s) => done(
              runAdminAction(
                context,
                ref,
                (repo, by) => repo.setUserRole(by, user, s.first),
                done: 'Role changed to ${s.first.label}',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Plan', style: textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final p in plans)
                ChoiceChip(
                  label: Text(p.name),
                  selected: p.id == user.planId,
                  labelStyle: textTheme.labelMedium?.copyWith(
                    color: p.id == user.planId
                        ? Colors.white
                        : AppColors.textPrimary,
                  ),
                  onSelected: p.id == user.planId
                      ? null
                      : (_) => done(
                          runAdminAction(
                            context,
                            ref,
                            (repo, by) => repo.assignPlan(
                              by,
                              uid: user.uid,
                              memberName: user.displayName,
                              plan: p,
                            ),
                            done: '${p.name} plan assigned',
                          ),
                        ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (user.uid != me)
                AdminAction(
                  user.isSuspended ? 'Reinstate Member' : 'Suspend Member',
                  destructive: !user.isSuspended,
                  onPressed: () => done(
                    runAdminAction(
                      context,
                      ref,
                      (repo, by) => repo.setUserStatus(
                        by,
                        user,
                        user.isSuspended
                            ? AccountStatus.active
                            : AccountStatus.suspended,
                      ),
                      done: user.isSuspended
                          ? 'Member reinstated'
                          : 'Member suspended',
                      confirm: user.isSuspended
                          ? null
                          : 'Suspended members can still sign in and browse, '
                                'but can\'t list products, post requests, '
                                'quote or send messages.',
                      confirmLabel: 'Suspend',
                      destructive: true,
                    ),
                  ),
                ),
              if (isSuper && !isAdmin && user.uid != me)
                AdminAction(
                  'Make Admin',
                  onPressed: () => done(
                    runAdminAction(
                      context,
                      ref,
                      (repo, by) => repo.grantAdmin(by, user),
                      done: '${user.email} is now an admin',
                      confirm:
                          '${user.email} will be able to manage members, '
                          'listings, plans and verification.',
                      confirmLabel: 'Make Admin',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
