import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/state_views.dart';
import '../providers/admin_providers.dart';
import '../widgets/activity_sections.dart';
import '../widgets/admin_common.dart';
import '../widgets/billing_sections.dart';
import '../widgets/members_section.dart';
import '../widgets/overview_section.dart';
import '../widgets/plans_section.dart';
import '../widgets/records_sections.dart';
import '../widgets/verification_section.dart';
import '../widgets/email_section.dart';

/// U-TRADE admin dashboard. Visible only to admins; the Firestore rules
/// enforce the same restriction on every read and write.
class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key, this.initialSection});

  final String? initialSection;

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  late AdminSection _section = AdminSection.fromName(widget.initialSection);

  void _open(AdminSection s) => setState(() => _section = s);

  Widget _body() => switch (_section) {
    AdminSection.overview => OverviewSection(onOpen: _open),
    AdminSection.members => const MembersSection(),
    AdminSection.verification => const VerificationSection(),
    AdminSection.products => const ProductsSection(),
    AdminSection.requests => const RequestsSection(),
    AdminSection.quotations => const QuotationsSection(),
    AdminSection.deals => const DealsAdminSection(),
    AdminSection.conversations => const ConversationsSection(),
    AdminSection.plans => const PlansSection(),
    AdminSection.payments => const PaymentsSection(),
    AdminSection.email => const EmailSection(),
    AdminSection.settings => const SettingsSection(),
    AdminSection.activity => const ActivitySection(),
    AdminSection.admins => const AdminsSection(),
  };

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    return isAdmin.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => const _NotAllowed(),
      data: (allowed) => allowed ? _dashboard(context) : const _NotAllowed(),
    );
  }

  Widget _dashboard(BuildContext context) {
    final pendingVerification =
        ref.watch(adminStatsProvider).value?.pendingVerification ?? 0;
    final pendingPlans =
        ref.watch(adminStatsProvider).value?.pendingPlanRequests ?? 0;
    int badge(AdminSection s) => switch (s) {
      AdminSection.verification => pendingVerification,
      AdminSection.plans => pendingPlans,
      _ => 0,
    };
    Widget icon(AdminSection s) => Badge(
      isLabelVisible: badge(s) > 0,
      label: Text('${badge(s)}'),
      child: Icon(s.icon),
    );

    final wide = MediaQuery.sizeOf(context).width >= 900;
    final exit = IconButton(
      tooltip: 'Back to the app',
      icon: const Icon(Icons.close_rounded),
      onPressed: () =>
          context.canPop() ? context.pop() : context.go(AppRoutes.profile),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: MediaQuery.sizeOf(context).width >= 1200,
              backgroundColor: AppColors.backgroundLight,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: GlobeMark(size: 36),
              ),
              trailing: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: exit,
              ),
              selectedIndex: _section.index,
              onDestinationSelected: (i) => _open(AdminSection.values[i]),
              labelType: MediaQuery.sizeOf(context).width >= 1200
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              destinations: [
                for (final s in AdminSection.values)
                  NavigationRailDestination(
                    icon: icon(s),
                    label: Text(s.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scaffold(
                appBar: AppBar(
                  title: Text('Admin · ${_section.label}'),
                  automaticallyImplyLeading: false,
                ),
                body: _body(),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_section.label), actions: [exit]),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: BrandLogo(markSize: 32, showDescriptor: false),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Text('Admin dashboard'),
              ),
              const Divider(),
              for (final s in AdminSection.values)
                ListTile(
                  leading: icon(s),
                  title: Text(s.label),
                  selected: s == _section,
                  onTap: () {
                    Navigator.of(context).pop();
                    _open(s);
                  },
                ),
            ],
          ),
        ),
      ),
      body: _body(),
    );
  }
}

class _NotAllowed extends StatelessWidget {
  const _NotAllowed();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Admin')),
    body: const EmptyStateView(
      icon: Icons.lock_outline_rounded,
      title: 'Admins only',
      message:
          'Sign in with an admin account to open the dashboard. The '
          'super-admin account must have a verified email.',
    ),
  );
}
