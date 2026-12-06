import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/theme_toggle.dart';
import '../../../core/widgets/verification_badge.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../models/app_user.dart';
import '../../../models/plan.dart';
import '../../../models/user_profile.dart';
import '../../account/providers/account_providers.dart';
import '../../account/providers/plan_providers.dart';
import '../../admin/providers/admin_providers.dart';
import '../../auth/providers/auth_providers.dart';
import '../../deals/deal_providers.dart';
import '../../verification/verification_providers.dart';
import '../../home/providers/favourites_provider.dart';
import '../../notifications/providers/notification_providers.dart';
import '../../onboarding/providers/onboarding_provider.dart';

/// Account hub: identity, plan, business settings and app preferences.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend(AppUser user) => _run(() async {
    await ref.read(authRepositoryProvider).sendEmailVerification();
    if (mounted) {
      showAppSnackBar(
        context,
        'Verification email sent to ${user.email}.',
        icon: Icons.mark_email_unread_outlined,
      );
    }
  });

  Future<void> _refresh() => _run(() async {
    final user = await ref.read(authRepositoryProvider).reloadUser();
    if (!mounted) return;
    showAppSnackBar(
      context,
      user?.emailVerified ?? false
          ? 'Email verified. Thank you!'
          : 'Not verified yet. Open the link in your email, then try again.',
    );
  });

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You can keep browsing the marketplace as a guest.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() => signOutMember(ref));
    if (mounted) showAppSnackBar(context, 'Signed out');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider);
    final user = auth.value;
    final profile = ref.watch(currentProfileProvider);
    final plan = ref.watch(myPlanProvider);
    final dealsWaiting = ref.watch(dealsAwaitingMeProvider);
    final sellerStage = ref.watch(sellerStageProvider);
    final savedCount = ref.watch(favouritesProvider.select((s) => s.length));
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    final supplier = profile?.isSupplier ?? false
        ? ref.watch(mySupplierProvider).value
        : null;

    var i = 0;
    Widget enter(Widget child) => FadeSlideIn(index: i++, child: child);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: const PageTitle(
          title: 'Profile',
          subtitle: 'Your account, business and plan',
        ),
      ),
      body: auth.isLoading && user == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: [
                enter(
                  user == null
                      ? const _GuestHeader()
                      : _MemberHeader(user: user, profile: profile, plan: plan),
                ),
                if (user != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  enter(
                    _StatsRow(
                      stats: [
                        (
                          Icons.workspace_premium_outlined,
                          plan.name,
                          'Plan',
                          AppColors.orange,
                        ),
                        (
                          Icons.favorite_rounded,
                          '$savedCount',
                          'Saved',
                          AppColors.error,
                        ),
                        (
                          user.emailVerified
                              ? Icons.verified_rounded
                              : Icons.mark_email_unread_outlined,
                          user.emailVerified ? 'Verified' : 'Pending',
                          'Email',
                          user.emailVerified
                              ? AppColors.verified
                              : AppColors.orange,
                        ),
                      ],
                    ),
                  ),
                  // The stats row shows a verified email; only unverified
                  // accounts need the banner with its actions.
                  if (!user.emailVerified) ...[
                    const SizedBox(height: AppSpacing.md),
                    enter(
                      _VerifyEmailCard(
                        busy: _busy,
                        onResend: () => _resend(user),
                        onRefresh: _refresh,
                      ),
                    ),
                  ],
                ],
                if (profile != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  enter(
                    _Section(
                      title: 'Business',
                      tiles: [
                        _Tile(
                          icon: profile.isSupplier
                              ? Icons.storefront_rounded
                              : Icons.shopping_bag_outlined,
                          title: '${profile.role.label} account',
                          subtitle: profile.companyName ?? profile.country,
                        ),
                        if (profile.isSupplier)
                          _Tile(
                            icon: Icons.business_rounded,
                            title: 'Company profile',
                            subtitle: supplier?.name,
                            trailing: supplier == null
                                ? null
                                : VerificationBadge(
                                    status: supplier.verificationStatus,
                                    compact: true,
                                  ),
                            onTap: () => context.push(AppRoutes.companyProfile),
                          ),
                        if (profile.isSupplier)
                          _Tile(
                            icon: Icons.verified_user_outlined,
                            iconColor: sellerStage == SellerStage.verified
                                ? AppColors.verified
                                : AppColors.orange,
                            title: 'Business verification',
                            subtitle: switch (sellerStage) {
                              SellerStage.verified =>
                                'Verified: you can list products',
                              SellerStage.underReview =>
                                'Under review (1–2 business days)',
                              SellerStage.rejected =>
                                'Changes needed: tap to resubmit',
                              SellerStage.needsCompany =>
                                'Set up your company first',
                              _ => 'Verify your ID to start listing products',
                            },
                            trailing:
                                sellerStage == SellerStage.needsVerification ||
                                    sellerStage == SellerStage.rejected
                                ? const Badge(label: Text('!'))
                                : null,
                            onTap: () => context.push(AppRoutes.verification),
                          )
                        else
                          _Tile(
                            icon: Icons.storefront_outlined,
                            iconColor: AppColors.orange,
                            title: 'Become a supplier',
                            subtitle:
                                'List products and answer buying requests',
                            onTap: () => context.push(AppRoutes.becomeSupplier),
                          ),
                        _Tile(
                          icon: Icons.workspace_premium_outlined,
                          iconColor: AppColors.orange,
                          title: 'Plan: ${plan.name}',
                          subtitle: [
                            if (profile.isSupplier)
                              plan.maxProductsPerMonth == null
                                  ? Plan.limitLabel(
                                      plan.maxProducts,
                                      'products',
                                    )
                                  : '${plan.maxProductsPerMonth} uploads / month',
                            Plan.limitLabel(
                              plan.maxNewContactsPerWeek,
                              'new sellers / week',
                            ),
                            'AI assistant',
                          ].join(' · '),
                          onTap: () => context.push(AppRoutes.plans),
                        ),
                        _Tile(
                          icon: Icons.request_quote_outlined,
                          title: 'Buying requests',
                          subtitle: profile.isSupplier
                              ? 'Browse requests and send quotations'
                              : 'Post what you need and compare quotes',
                          onTap: () => context.go(AppRoutes.rfqs),
                        ),
                        _Tile(
                          icon: Icons.handshake_outlined,
                          title: 'My deals',
                          subtitle: dealsWaiting > 0
                              ? '$dealsWaiting waiting for you'
                              : 'Track orders from acceptance to delivery',
                          trailing: dealsWaiting > 0
                              ? Badge(label: Text('$dealsWaiting'))
                              : null,
                          onTap: () => context.push(AppRoutes.deals),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  enter(
                    _Section(
                      title: 'Account',
                      tiles: [
                        _Tile(
                          icon: Icons.manage_accounts_outlined,
                          title: 'Edit personal details',
                          subtitle: 'Name, company, country and phone',
                          onTap: () => context.push(AppRoutes.editProfile),
                        ),
                        _Tile(
                          icon: Icons.notifications_none_rounded,
                          title: 'Notifications',
                          subtitle: 'Message alerts and recent activity',
                          onTap: () => context.push(AppRoutes.notifications),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                enter(
                  const _Section(
                    title: 'Appearance',
                    tiles: [
                      Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ThemeModeSelector(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (isAdmin) ...[
                  const SizedBox(height: AppSpacing.md),
                  enter(
                    _Section(
                      title: 'Administration',
                      tiles: [
                        _Tile(
                          icon: Icons.admin_panel_settings_outlined,
                          iconColor: AppColors.navy,
                          title: 'Admin dashboard',
                          subtitle:
                              'Members, verification, listings, plans and '
                              'payments',
                          onTap: () => context.push(AppRoutes.admin),
                        ),
                      ],
                    ),
                  ),
                ],
                if (user != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: TextButton.icon(
                      onPressed: _busy ? null : _signOut,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sign Out'),
                    ),
                  ),
                ],
                // Development tools are hidden from release builds.
                if (!kReleaseMode) ...[
                  const SizedBox(height: AppSpacing.md),
                  _Section(
                    title: 'Developer tools',
                    tiles: [
                      _Tile(
                        icon: Icons.restart_alt_rounded,
                        iconColor: AppColors.textSecondary,
                        title: 'Reset onboarding',
                        onTap: () async {
                          await ref.read(onboardingProvider.notifier).reset();
                          if (!context.mounted) return;
                          showAppSnackBar(context, 'Onboarding reset');
                          context.go(AppRoutes.welcome);
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

/// Navy-to-blue cover shared by the guest and member headers.
class _Cover extends StatelessWidget {
  const _Cover({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.all(Radius.circular(24)),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.navyBrand, AppColors.primary],
      ),
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: 0.25),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        // Soft decorative globe.
        Positioned(
          right: -40,
          top: -40,
          child: Icon(
            Icons.public_rounded,
            size: 180,
            color: Colors.white.withValues(alpha: 0.06),
          ),
        ),
        child,
      ],
    ),
  );
}

class _GuestHeader extends StatelessWidget {
  const _GuestHeader();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _Cover(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white24,
            child: Icon(Icons.person_outline_rounded, color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'You\'re browsing as a guest',
            style: textTheme.titleLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Sign in to request quotations, message suppliers and manage '
            'your business profile.',
            style: textTheme.bodyMedium?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => context.push(
                    '${AppRoutes.login}?from=${AppRoutes.profile}',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.navyBrand,
                  ),
                  child: const Text('Sign In'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.push(
                    '${AppRoutes.signUp}?from=${AppRoutes.profile}',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                  ),
                  child: const Text('Create Account'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MemberHeader extends StatelessWidget {
  const _MemberHeader({
    required this.user,
    required this.profile,
    required this.plan,
  });

  final AppUser user;
  final UserProfile? profile;
  final Plan plan;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final p = profile;
    return _Cover(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                user.initials,
                style: textTheme.titleLarge?.copyWith(color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.label,
                  style: textTheme.titleLarge?.copyWith(color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (user.email != null)
                  Text(
                    user.email!,
                    style: textTheme.bodyMedium?.copyWith(
                      color: Colors.white70,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (p != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _GlassChip(
                        icon: p.isSupplier
                            ? Icons.storefront_rounded
                            : Icons.shopping_bag_outlined,
                        label: p.role.label,
                      ),
                      _GlassChip(
                        icon: Icons.workspace_premium_outlined,
                        label: '${plan.name} plan',
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      border: Border.all(color: Colors.white24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.white),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final List<(IconData, String, String, Color)> stats;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        for (final (i, (icon, value, label, color)) in stats.indexed) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm,
                horizontal: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: AppRadius.lgAll,
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(label, style: textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _VerifyEmailCard extends StatelessWidget {
  const _VerifyEmailCard({
    required this.busy,
    required this.onResend,
    required this.onRefresh,
  });

  final bool busy;
  final VoidCallback onResend;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: AppColors.orangeSoft,
      borderRadius: AppRadius.lgAll,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StatusRow(
          icon: Icons.mark_email_unread_outlined,
          color: Color(0xFFB8530B),
          background: Colors.transparent,
          text: 'Email not verified. Check your inbox for the link.',
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: busy ? null : onResend,
                child: const Text('Resend Email'),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: FilledButton(
                onPressed: busy ? null : onRefresh,
                child: const Text('I\'ve Verified'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.color,
    required this.background,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    decoration: BoxDecoration(color: background, borderRadius: AppRadius.mdAll),
    child: Row(
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

/// A titled card of tiles separated by dividers.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: AppSpacing.xs),
          child: Text(
            title.toUpperCase(),
            style: textTheme.labelSmall?.copyWith(
              color: AppColors.textSecondary,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Material(
          color: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.lgAll,
            side: BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, tile) in tiles.indexed) ...[
                if (i > 0) const Divider(indent: 60),
                tile,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    this.subtitle,
    Color? iconColor,
    this.trailing,
    this.onTap,
  }) : _iconColor = iconColor;

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? _iconColor;
  Color get iconColor => _iconColor ?? AppColors.primary;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: AppRadius.mdAll,
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: textTheme.titleSmall),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      style: textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.xs),
              trailing!,
            ],
            if (onTap != null) ...[
              const SizedBox(width: AppSpacing.xxs),
              Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
            ],
          ],
        ),
      ),
    );
  }
}
