import 'package:material_ui/material_ui.dart';

/// Official U-TRADE brand palette, in a light and a dark variant.
///
/// Never hardcode colours in widgets — reference these tokens so the brand
/// (and the dark theme) can evolve from a single place. The active variant
/// is chosen by the app root ([AppColors.useDark]) before the tree builds.
abstract final class AppColors {
  static bool _dark = false;

  /// Whether the dark palette is active.
  static bool get isDark => _dark;

  /// Switches palettes (call before building the widget tree).
  static void useDark(bool dark) => _dark = dark;

  static Color _pick(int light, int dark) => Color(_dark ? dark : light);

  // Brand
  static Color get primary => _pick(0xFF1769E0, 0xFF4C9AFF);

  /// Deep brand navy for headings (light) — a soft white in dark mode.
  static Color get navy => _pick(0xFF102A43, 0xFFE8EEF7);
  static const Color orange = Color(0xFFFF8A34);

  // Text
  static Color get textPrimary => _pick(0xFF142536, 0xFFE8EEF7);
  static Color get textSecondary => _pick(0xFF718096, 0xFF94A3B8);

  // Surfaces
  /// Cards, sheets and bars.
  static Color get background => _pick(0xFFFFFFFF, 0xFF111A2E);
  static Color get backgroundLight => _pick(0xFFF4F7FB, 0xFF172338);
  static Color get border => _pick(0xFFE4EAF1, 0xFF26344D);

  // Derived tints (kept here so they stay consistent across the app)
  static Color get primarySoft => _pick(0xFFE8F0FC, 0xFF1A2C4D);
  static Color get orangeSoft => _pick(0xFFFFF3E9, 0xFF3A2A1C);

  /// Always dark (hero panels, banners) in both themes.
  static const Color navyDeep = Color(0xFF0B1F33);

  /// The brand navy that stays dark in both themes (backgrounds, and text
  /// on white or orange).
  static const Color navyBrand = Color(0xFF102A43);

  /// Page background: a faint cool tint so cards stand out.
  static Color get canvas => _pick(0xFFF4F7FD, 0xFF0A1220);
  static const Color primaryDeep = Color(0xFF0F4FC2);
  static const Color violet = Color(0xFF6D4AFF);

  // Semantic
  static Color get verified => _pick(0xFF12855B, 0xFF34D399);
  static Color get verifiedSoft => _pick(0xFFE6F5EE, 0xFF133528);
  static Color get error => _pick(0xFFD64545, 0xFFF87171);
  static Color get errorSoft => _pick(0xFFFDECEC, 0xFF3B1C1F);
  static Color get skeleton => _pick(0xFFE9EEF4, 0xFF1E2A40);
}

/// Brand gradients for the bold, modern look.
abstract final class AppGradients {
  /// Primary actions.
  static LinearGradient get primary => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [const Color(0xFF2F86FF), AppColors.primary, AppColors.primaryDeep],
  );

  /// Accent actions (orange).
  static const accent = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFB067), AppColors.orange, Color(0xFFFF6A2B)],
  );

  /// Deep navy hero panels (the same in both themes).
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF071628), AppColors.navyDeep, Color(0xFF0F3A78)],
  );

  /// Blue → violet highlight (badges, progress, AI).
  static LinearGradient get aurora => LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [AppColors.primary, AppColors.violet],
  );
}
