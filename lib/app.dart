import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_strings.dart';
import 'core/router/app_router.dart';
import 'core/providers/theme_mode_provider.dart';
import 'core/theme/app_theme.dart';
import 'features/notifications/providers/notification_providers.dart';

class UTradeApp extends ConsumerWidget {
  const UTradeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    // Registers this device for push and routes notification taps.
    ref.watch(pushCoordinatorProvider);

    final mode = ref.watch(themeModeProvider);
    final dark = switch (mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    // Builds the theme and switches the colour tokens to match. The key
    // rebuilds the whole tree when the palette changes, so every widget
    // (including those using AppColors directly) picks up the new colours.
    final theme = AppTheme.build(dark: dark);

    return MaterialApp.router(
      key: ValueKey(dark),
      title: AppStrings.brandName,
      debugShowCheckedModeBanner: false,
      theme: theme,
      themeMode: ThemeMode.light,
      routerConfig: router,
      scaffoldMessengerKey: rootMessengerKey,
      builder: (context, child) {
        // Respect the user's text size preference while keeping extreme
        // scale factors from breaking dense marketplace layouts.
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: mediaQuery.textScaler.clamp(
              minScaleFactor: 0.9,
              maxScaleFactor: 1.3,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
