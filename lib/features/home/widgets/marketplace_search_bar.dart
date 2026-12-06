import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/providers/search_focus_provider.dart';
import '../../../core/constants/app_strings.dart';
import '../providers/home_providers.dart';
import 'filter_sheet.dart';

/// Search field plus filter button. Kept in sync with [productFilterProvider]
/// so filters cleared elsewhere (e.g. from an empty state) clear the text.
class MarketplaceSearchBar extends ConsumerStatefulWidget {
  const MarketplaceSearchBar({super.key});

  @override
  ConsumerState<MarketplaceSearchBar> createState() =>
      _MarketplaceSearchBarState();
}

class _MarketplaceSearchBarState extends ConsumerState<MarketplaceSearchBar> {
  late final TextEditingController _controller = TextEditingController(
    text: ref.read(productFilterProvider).query,
  );

  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    ref.read(productFilterProvider.notifier).clearQuery();
  }

  @override
  Widget build(BuildContext context) {
    // The centre search button in the phone navigation bar lands here.
    ref.listen(searchFocusRequestProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    });
    ref.listen(productFilterProvider.select((f) => f.query), (_, next) {
      if (_controller.text != next) {
        _controller.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
      }
    });

    final hasRefinements = ref.watch(
      productFilterProvider.select((f) => f.hasRefinements),
    );

    return Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) => TextField(
              controller: _controller,
              focusNode: _focus,
              onChanged: ref.read(productFilterProvider.notifier).setQuery,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              textInputAction: TextInputAction.search,
              style: Theme.of(context).textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: AppStrings.searchHint,
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: _clear,
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        _FilterButton(
          active: hasRefinements,
          onPressed: () => showFilterSheet(context),
        ),
      ],
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.active, required this.onPressed});

  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Badge(
      isLabelVisible: active,
      smallSize: 10,
      backgroundColor: AppColors.orange,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppGradients.primary,
          borderRadius: AppRadius.mdAll,
          boxShadow: AppShadows.glow(AppColors.primary, strength: 0.7),
        ),
        child: IconButton(
          tooltip: active ? 'Filters (active)' : 'Filters',
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            fixedSize: const Size(48, 48),
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
          ),
          icon: const Icon(Icons.tune_rounded),
        ),
      ),
    );
  }
}
