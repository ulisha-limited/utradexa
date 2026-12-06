import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/category_icons.dart';
import '../../../core/widgets/state_views.dart';
import '../../../models/category.dart';
import '../providers/home_providers.dart';

/// Horizontally scrolling quick-access categories. Tapping a category
/// filters the product grid; tapping it again clears the filter.
class CategoryStrip extends ConsumerWidget {
  const CategoryStrip({super.key});

  static const double _height = 104;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider);
    final selectedId = ref.watch(
      productFilterProvider.select((f) => f.categoryId),
    );
    final notifier = ref.read(productFilterProvider.notifier);

    return SizedBox(
      height: _height,
      child: categories.when(
        loading: () => const _CategoryStripSkeleton(),
        error: (_, _) => Center(
          child: TextButton.icon(
            onPressed: () => ref.invalidate(categoriesProvider),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Couldn\'t load categories. Retry'),
          ),
        ),
        data: (all) => LayoutBuilder(
          builder: (context, constraints) {
            // Wide screens: every category, evenly spread across the row.
            if (constraints.maxWidth >= (all.length + 1) * 92.0) {
              return Padding(
                padding: AppSpacing.pagePadding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: CategoryTile(
                          label: 'All',
                          icon: Icons.apps_rounded,
                          selected: selectedId == null,
                          onTap: () => notifier.selectCategory(null),
                        ),
                      ),
                    ),
                    for (final category in all)
                      Expanded(
                        child: Center(
                          child: CategoryTile(
                            label: category.name,
                            icon: CategoryIcons.of(category.iconKey),
                            selected: category.id == selectedId,
                            onTap: () => notifier.toggleCategory(category.id),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }
            // Featured categories, plus the active one if it isn't featured.
            final visible = [
              ...all.where((c) => c.isFeatured),
              ...all.where((c) => !c.isFeatured && c.id == selectedId),
            ];
            return ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: AppSpacing.pagePadding,
              itemCount: visible.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return CategoryTile(
                    label: 'All',
                    icon: Icons.apps_rounded,
                    selected: selectedId == null,
                    onTap: () => notifier.selectCategory(null),
                  );
                }
                final category = visible[index - 1];
                return CategoryTile(
                  label: category.name,
                  icon: CategoryIcons.of(category.iconKey),
                  selected: category.id == selectedId,
                  onTap: () => notifier.toggleCategory(category.id),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Icon + label tile used in the strip and the all-categories sheet.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.width = 78,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label category',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdAll,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Column(
              children: [
                // Spring-y scale on its own: an overshooting curve must not
                // drive the shadow (negative blur).
                AnimatedScale(
                  scale: selected ? 1.06 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: selected ? AppGradients.primary : null,
                      color: selected ? null : AppColors.background,
                      borderRadius: AppRadius.lgAll,
                      border: selected
                          ? null
                          : Border.all(color: AppColors.border),
                      boxShadow: selected
                          ? AppShadows.glow(AppColors.primary)
                          : AppShadows.card,
                    ),
                    child: Icon(
                      icon,
                      size: 26,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.1),
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.primary : AppColors.textPrimary,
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

class _CategoryStripSkeleton extends StatelessWidget {
  const _CategoryStripSkeleton();

  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: AppSpacing.pagePadding,
        itemCount: 5,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
        itemBuilder: (_, _) => const SizedBox(
          width: 78,
          child: Column(
            children: [
              SkeletonBox(width: 56, height: 56, radius: AppRadius.lg),
              SizedBox(height: 8),
              SkeletonBox(width: 52, height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

/// Helper to look up a category name for display.
String? categoryNameFor(List<Category>? categories, String? id) {
  if (categories == null || id == null) return null;
  for (final c in categories) {
    if (c.id == id) return c.name;
  }
  return null;
}
