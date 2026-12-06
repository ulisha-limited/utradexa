import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/providers/account_providers.dart';
import '../../features/notifications/providers/notification_providers.dart';
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../router/app_routes.dart';
import 'brand_logo.dart';
import 'motion.dart';
import 'theme_toggle.dart';
import 'responsive.dart';

/// Hosts the five primary destinations. Each tab keeps its own navigation
/// stack and scroll state.
///
/// Navigation adapts to the window: bottom bar on phones, a side rail on
/// tablets / small windows, and a top bar on desktop.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Products'),
    (Icons.request_quote_outlined, Icons.request_quote_rounded, 'RFQs'),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Messages'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  static const _messagesIndex = 3;

  void _onSelect(int index) {
    // Re-selecting the current tab returns it to its root.
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  static Widget _badged(IconData icon, int count) => Badge(
    isLabelVisible: count > 0,
    label: Text(count > 99 ? '99+' : '$count'),
    child: Icon(icon),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadConversationsProvider);
    final suspended = ref.watch(
      currentProfileProvider.select((p) => p?.isSuspended ?? false),
    );

    final content = Column(
      children: [
        if (suspended)
          MaterialBanner(
            backgroundColor: AppColors.errorSoft,
            leading: Icon(Icons.block_outlined, color: AppColors.error),
            content: const Text(
              'Your account is suspended. You can browse, but listing, '
              'quoting and messaging are disabled. Contact U-TRADE support.',
            ),
            actions: const [SizedBox.shrink()],
          ),
        Expanded(child: navigationShell),
      ],
    );

    switch (context.windowSize) {
      case WindowSize.expanded:
        return Scaffold(
          body: Column(
            children: [
              _DesktopTopBar(
                currentIndex: navigationShell.currentIndex,
                unreadMessages: unread,
                onSelect: _onSelect,
              ),
              Expanded(child: content),
            ],
          ),
        );
      case WindowSize.medium:
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: _onSelect,
                labelType: NavigationRailLabelType.all,
                backgroundColor: AppColors.background,
                indicatorColor: AppColors.primarySoft,
                leading: const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: GlobeMark(size: 36),
                ),
                destinations: [
                  for (final (i, item) in _items.indexed)
                    NavigationRailDestination(
                      icon: i == _messagesIndex
                          ? _badged(item.$1, unread)
                          : Icon(item.$1),
                      selectedIcon: i == _messagesIndex
                          ? _badged(item.$2, unread)
                          : Icon(item.$2),
                      label: Text(item.$3),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          ),
        );
      case WindowSize.compact:
        return Scaffold(
          body: content,
          bottomNavigationBar: _FloatingNavBar(
            currentIndex: navigationShell.currentIndex,
            unreadMessages: unread,
            onSelect: _onSelect,
          ),
        );
    }
  }
}

/// Phone navigation: a floating, rounded glass bar. The selected tab gets a
/// gradient pill that slides between items.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({
    required this.currentIndex,
    required this.unreadMessages,
    required this.onSelect,
  });

  final int currentIndex;
  final int unreadMessages;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    const items = AppShell._items;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: AppShadows.raised,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.background.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: AppColors.border),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth / items.length;
                    return Stack(
                      children: [
                        // Sliding highlight behind the selected icon.
                        AnimatedPositioned(
                          duration: Motion.medium,
                          curve: Curves.easeOutBack,
                          left: w * currentIndex + (w - 52) / 2,
                          top: 7,
                          child: Container(
                            width: 52,
                            height: 32,
                            decoration: BoxDecoration(
                              gradient: AppGradients.primary,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: AppShadows.glow(AppColors.primary),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final (i, item) in items.indexed)
                              Expanded(
                                child: _NavItem(
                                  icon: i == currentIndex ? item.$2 : item.$1,
                                  label: item.$3,
                                  selected: i == currentIndex,
                                  badge: i == AppShell._messagesIndex
                                      ? unreadMessages
                                      : 0,
                                  tooltip:
                                      i == AppShell._messagesIndex &&
                                          unreadMessages > 0
                                      ? 'Messages, $unreadMessages unread'
                                      : item.$3,
                                  onTap: () => onSelect(i),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.badge,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkResponse(
          onTap: onTap,
          radius: 34,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 32,
                child: Center(
                  child: Badge(
                    isLabelVisible: badge > 0,
                    label: Text(badge > 99 ? '99+' : '$badge'),
                    child: AnimatedScale(
                      scale: selected ? 1.08 : 1,
                      duration: Motion.fast,
                      child: Icon(
                        icon,
                        size: 22,
                        color: selected ? Colors.white : color,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: Motion.fast,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  color: color,
                ),
                child: Text(label, maxLines: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Desktop navigation: brand, section links, notifications and account.
class _DesktopTopBar extends ConsumerWidget {
  const _DesktopTopBar({
    required this.currentIndex,
    required this.unreadMessages,
    required this.onSelect,
  });

  final int currentIndex;
  final int unreadMessages;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadNotes = ref.watch(unreadNotificationsProvider);
    final profile = ref.watch(currentProfileProvider);
    final signedIn = ref.watch(currentUidProvider) != null;

    return Material(
      color: AppColors.background,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        // Same max width and side padding as page content, so the bar's
        // edges line up with what's below it.
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Breakpoints.maxContent),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: Row(
                children: [
                  // Brand
                  Tooltip(
                    message: 'U-TRADE home',
                    child: InkWell(
                      borderRadius: AppRadius.mdAll,
                      onTap: () => onSelect(0),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                        child: BrandLogo(markSize: 32, showDescriptor: false),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  // Primary sections, grouped in one segmented pill.
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundLight,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, item) in AppShell._items.indexed.take(4))
                          _NavLink(
                            icon: item.$1,
                            label: item.$3,
                            selected: i == currentIndex,
                            badge: i == AppShell._messagesIndex
                                ? unreadMessages
                                : 0,
                            onTap: () => onSelect(i),
                          ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Account actions, one tight cluster.
                  if (profile?.isSupplier != true) ...[
                    OutlinedButton.icon(
                      onPressed: () => context.push(AppRoutes.becomeSupplier),
                      icon: const Icon(Icons.storefront_outlined, size: 18),
                      label: const Text('Sell on U-TRADE'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: const StadiumBorder(),
                        side: BorderSide(color: AppColors.border),
                        foregroundColor: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  IconButton(
                    tooltip: unreadNotes > 0
                        ? 'Notifications, $unreadNotes unread'
                        : 'Notifications',
                    onPressed: () => context.push(AppRoutes.notifications),
                    style: IconButton.styleFrom(
                      fixedSize: const Size(40, 40),
                      backgroundColor: AppColors.backgroundLight,
                    ),
                    icon: AppShell._badged(
                      Icons.notifications_none_rounded,
                      unreadNotes,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const ThemeToggleButton(),
                  const SizedBox(width: AppSpacing.xs),
                  _NavLink(
                    icon: Icons.person_outline_rounded,
                    label: 'Profile',
                    selected: currentIndex == 4,
                    outlined: true,
                    avatarText: signedIn && profile != null
                        ? (profile.displayName.isEmpty
                              ? '?'
                              : profile.displayName[0].toUpperCase())
                        : null,
                    onTap: () => onSelect(4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A top-bar link with hover and selected states.
class _NavLink extends StatefulWidget {
  const _NavLink({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
    this.avatarText,
    this.outlined = false,
  });

  /// Bordered chip style (used for the profile button).
  final bool outlined;

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;
  final String? avatarText;

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected;
    // Section links: gradient pill when selected.
    final pill = active && !widget.outlined;
    final color = pill
        ? Colors.white
        : active
        ? AppColors.primary
        : AppColors.textPrimary;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      selected: active,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 40,
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(
              horizontal: widget.avatarText != null ? 6 : 14,
            ).copyWith(right: 14),
            decoration: BoxDecoration(
              gradient: pill ? AppGradients.primary : null,
              color: pill
                  ? null
                  : active
                  ? AppColors.primarySoft
                  : _hover
                  ? (widget.outlined
                        ? AppColors.backgroundLight
                        : Colors.white70)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: widget.outlined
                  ? Border.all(color: AppColors.border)
                  : null,
              boxShadow: pill
                  ? AppShadows.glow(AppColors.primary, strength: 0.7)
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.avatarText != null)
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      widget.avatarText!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  Badge(
                    isLabelVisible: widget.badge > 0,
                    label: Text('${widget.badge}'),
                    child: Icon(
                      widget.icon,
                      size: 20,
                      color: pill
                          ? Colors.white
                          : active
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(width: 8),
                Text(
                  widget.label,
                  style: textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
