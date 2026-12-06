import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../providers/admin_providers.dart';

enum AdminSection {
  overview('Overview', Icons.dashboard_outlined),
  members('Members', Icons.people_outline_rounded),
  verification('Verification', Icons.verified_outlined),
  products('Products', Icons.inventory_2_outlined),
  requests('Buying Requests', Icons.campaign_outlined),
  quotations('Quotations', Icons.request_quote_outlined),
  deals('Deals', Icons.handshake_outlined),
  conversations('Conversations', Icons.forum_outlined),
  plans('Plans', Icons.workspace_premium_outlined),
  payments('Payments', Icons.payments_outlined),
  email('Email', Icons.mail_outline_rounded),
  activity('Activity Log', Icons.history_rounded),
  admins('Admins', Icons.admin_panel_settings_outlined),
  settings('Settings', Icons.settings_outlined);

  const AdminSection(this.label, this.icon);

  final String label;
  final IconData icon;

  static AdminSection fromName(String? name) => AdminSection.values.firstWhere(
    (s) => s.name == name,
    orElse: () => AdminSection.overview,
  );
}

/// Runs an admin mutation with feedback. Returns `true` on success.
Future<bool> runAdminAction(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function(AdminRepository repo, AdminActor by) action, {
  required String done,
  String? confirm,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final by = ref.read(adminActorProvider);
  if (by == null) return false;
  if (confirm != null) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Are you sure?'),
        content: Text(confirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: AppColors.error)
                : null,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok != true) return false;
  }
  try {
    await action(ref.read(adminRepositoryProvider), by);
    if (context.mounted) showAppSnackBar(context, done);
    return true;
  } on TradeException catch (e) {
    if (context.mounted) showAppSnackBar(context, e.message);
    return false;
  }
}

/// Renders an admin stream with loading/error states.
class AdminAsync<T> extends StatelessWidget {
  const AdminAsync({super.key, required this.value, required this.builder});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (e, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(
          e is TradeException ? e.message : 'Couldn\'t load data: $e',
          textAlign: TextAlign.center,
        ),
      ),
    ),
    data: builder,
  );
}

/// Search box + optional filter chips + list, used by most sections.
class AdminListView<T> extends StatefulWidget {
  const AdminListView({
    super.key,
    required this.items,
    required this.searchText,
    required this.itemBuilder,
    this.filters = const {},
    this.emptyTitle = 'Nothing here yet',
    this.header,
  });

  final List<T> items;

  /// Text that search matches against for each item.
  final String Function(T item) searchText;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Chip label → predicate. "All" is added automatically.
  final Map<String, bool Function(T item)> filters;
  final String emptyTitle;
  final Widget? header;

  @override
  State<AdminListView<T>> createState() => _AdminListViewState<T>();
}

class _AdminListViewState<T> extends State<AdminListView<T>> {
  String _query = '';
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final predicate = _filter == null ? null : widget.filters[_filter];
    final visible = widget.items.where((item) {
      if (predicate != null && !predicate(item)) return false;
      return q.isEmpty || widget.searchText(item).toLowerCase().contains(q);
    }).toList();
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        ?widget.header,
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Search',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        if (widget.filters.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final label in [null, ...widget.filters.keys])
                ChoiceChip(
                  label: Text(label ?? 'All'),
                  selected: _filter == label,
                  labelStyle: textTheme.labelMedium?.copyWith(
                    color: _filter == label
                        ? Colors.white
                        : AppColors.textPrimary,
                  ),
                  onSelected: (_) => setState(() => _filter = label),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${visible.length} of ${widget.items.length}',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (visible.isEmpty)
          EmptyStateView(
            icon: Icons.inbox_outlined,
            title: widget.emptyTitle,
            message: q.isEmpty
                ? 'No records match this filter.'
                : 'No '
                      'records match "$_query".',
          )
        else
          for (final item in visible) ...[
            widget.itemBuilder(context, item),
            const SizedBox(height: AppSpacing.xs),
          ],
      ],
    );
  }
}

/// A bordered row with title, subtitle, chips and trailing actions.
class AdminTile extends StatelessWidget {
  const AdminTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.chips = const [],
    this.actions = const [],
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> chips;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: textTheme.bodySmall),
                    ],
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Wrap(spacing: 4, runSpacing: 4, children: chips),
                    ],
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(spacing: 6, runSpacing: 6, children: actions),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small coloured label.
class AdminChip extends StatelessWidget {
  const AdminChip(this.label, {super.key, Color? color}) : _color = color;

  final String label;
  final Color? _color;
  Color get color => _color ?? AppColors.primary;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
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

/// Compact action button for tiles.
class AdminAction extends StatelessWidget {
  const AdminAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.destructive = false,
    this.primary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      foregroundColor: destructive
          ? AppColors.error
          : primary
          ? Colors.white
          : AppColors.primary,
      backgroundColor: primary ? AppColors.primary : AppColors.backgroundLight,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
    );
    return TextButton(onPressed: onPressed, style: style, child: Text(label));
  }
}

/// A big number with a label for the overview.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.detail,
    Color? color,
    this.onTap,
  }) : _color = color;

  final String label;
  final int value;
  final IconData icon;
  final String? detail;
  final Color? _color;
  Color get color => _color ?? AppColors.primary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgAll,
        side: BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: AppSpacing.xs),
              AnimatedCount(value: value, style: textTheme.headlineSmall),
              Text(label, style: textTheme.titleSmall),
              if (detail != null)
                Text(
                  detail!,
                  style: textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
