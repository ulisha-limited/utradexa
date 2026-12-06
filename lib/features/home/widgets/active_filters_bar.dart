import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../providers/home_providers.dart';
import 'category_strip.dart';

/// Summarises active category / verification filters with quick removal.
/// Renders nothing when no refinements are active.
class ActiveFiltersBar extends ConsumerWidget {
  const ActiveFiltersBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(productFilterProvider);
    if (!filter.hasRefinements) return const SizedBox.shrink();

    final notifier = ref.read(productFilterProvider.notifier);
    final categories = ref.watch(categoriesProvider).asData?.value;
    final categoryName = categoryNameFor(categories, filter.categoryId);
    final resultCount = ref
        .watch(filteredListingsProvider)
        .asData
        ?.value
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (resultCount != null)
                  Text(
                    Formatters.count(resultCount, 'product'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (categoryName != null)
                  _FilterChip(
                    label: categoryName,
                    onRemove: () => notifier.selectCategory(null),
                  ),
                if (filter.verifiedOnly)
                  _FilterChip(
                    label: 'Verified only',
                    onRemove: () => notifier.setVerifiedOnly(false),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () =>
                notifier.apply(categoryId: null, verifiedOnly: false),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      label: Text(label),
      onDeleted: onRemove,
      deleteButtonTooltipMessage: 'Remove $label filter',
      deleteIconColor: AppColors.primary,
      backgroundColor: AppColors.primarySoft,
      side: BorderSide.none,
      labelStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w700,
      ),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
