import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/category_icons.dart';
import '../../../core/widgets/state_views.dart';
import '../providers/home_providers.dart';
import 'category_strip.dart';

/// Shows every category. Resolves to `true` when a selection was made.
Future<bool?> showAllCategoriesSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _AllCategoriesSheet(),
  );
}

class _AllCategoriesSheet extends ConsumerWidget {
  const _AllCategoriesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final categories = ref.watch(categoriesProvider);
    final selectedId = ref.watch(
      productFilterProvider.select((f) => f.categoryId),
    );

    void select(String? id) {
      ref.read(productFilterProvider.notifier).selectCategory(id);
      Navigator.of(context).pop(true);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text('All Categories', style: textTheme.headlineSmall),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Text(
              'Select an industry to filter featured products.',
              style: textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: categories.when(
              loading: () => const Pulse(
                child: SkeletonBox(height: 200, width: double.infinity),
              ),
              error: (_, _) => ErrorStateView(
                message: 'Categories could not be loaded.',
                onRetry: () => ref.invalidate(categoriesProvider),
              ),
              data: (items) => LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 520 ? 5 : 4;
                  final tileWidth = constraints.maxWidth / columns;
                  return SingleChildScrollView(
                    child: Wrap(
                      runSpacing: AppSpacing.sm,
                      children: [
                        CategoryTile(
                          label: 'All Categories',
                          icon: Icons.apps_rounded,
                          selected: selectedId == null,
                          width: tileWidth,
                          onTap: () => select(null),
                        ),
                        for (final c in items)
                          CategoryTile(
                            label: c.name,
                            icon: CategoryIcons.of(c.iconKey),
                            selected: selectedId == c.id,
                            width: tileWidth,
                            onTap: () => select(c.id),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
