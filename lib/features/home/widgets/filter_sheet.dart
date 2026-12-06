import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../providers/home_providers.dart';

Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _FilterSheet(),
  );
}

/// Category and verification filters. Changes are staged locally and only
/// applied when the user confirms.
class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet();

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late String? _categoryId = ref.read(productFilterProvider).categoryId;
  late bool _verifiedOnly = ref.read(productFilterProvider).verifiedOnly;

  void _apply() {
    ref
        .read(productFilterProvider.notifier)
        .apply(categoryId: _categoryId, verifiedOnly: _verifiedOnly);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final categories = ref.watch(categoriesProvider);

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
          Text('Filter Products', style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.lg),
          Text('Category', style: textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Flexible(
            child: SingleChildScrollView(
              child: categories.when(
                loading: () => const Pulse(
                  child: SkeletonBox(height: 80, width: double.infinity),
                ),
                error: (_, _) => Text(
                  'Categories are unavailable right now.',
                  style: textTheme.bodySmall,
                ),
                data: (items) => Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _choice('All', _categoryId == null, () {
                      setState(() => _categoryId = null);
                    }),
                    for (final c in items)
                      _choice(c.name, _categoryId == c.id, () {
                        setState(() => _categoryId = c.id);
                      }),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _verifiedOnly,
            onChanged: (v) => setState(() => _verifiedOnly = v),
            title: Text('Verified suppliers only', style: textTheme.titleSmall),
            subtitle: Text(
              'Show only businesses whose verification has been completed.',
              style: textTheme.bodySmall,
            ),
          ),
          const Divider(),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Reset',
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: () => setState(() {
                    _categoryId = null;
                    _verifiedOnly = false;
                  }),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'Show Results',
                  expand: true,
                  onPressed: _apply,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
    );
  }
}
