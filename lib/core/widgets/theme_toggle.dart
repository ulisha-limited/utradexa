import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../providers/theme_mode_provider.dart';

/// Sun/moon button that flips between light and dark.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key, this.onDarkSurface = false});

  /// Uses light icon colours (e.g. on the navy home header).
  final bool onDarkSurface;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = AppColors.isDark;
    return IconButton(
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      onPressed: () =>
          ref.read(themeModeProvider.notifier).toggle(currentlyDark: dark),
      style: IconButton.styleFrom(
        backgroundColor: onDarkSurface
            ? Colors.white.withValues(alpha: 0.14)
            : AppColors.backgroundLight,
        foregroundColor: onDarkSurface ? Colors.white : AppColors.textPrimary,
        fixedSize: const Size(44, 44),
      ),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, a) => RotationTransition(
          turns: Tween(begin: 0.6, end: 1.0).animate(a),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Icon(
          dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          key: ValueKey(dark),
          size: 22,
        ),
      ),
    );
  }
}

/// System / Light / Dark choice (Profile → Appearance).
class ThemeModeSelector extends ConsumerWidget {
  const ThemeModeSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return SegmentedButton<ThemeMode>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: ThemeMode.system,
          icon: Icon(Icons.brightness_auto_rounded, size: 18),
          label: Text('System'),
        ),
        ButtonSegment(
          value: ThemeMode.light,
          icon: Icon(Icons.light_mode_rounded, size: 18),
          label: Text('Light'),
        ),
        ButtonSegment(
          value: ThemeMode.dark,
          icon: Icon(Icons.dark_mode_rounded, size: 18),
          label: Text('Dark'),
        ),
      ],
      selected: {mode},
      onSelectionChanged: (s) =>
          ref.read(themeModeProvider.notifier).set(s.first),
    );
  }
}
