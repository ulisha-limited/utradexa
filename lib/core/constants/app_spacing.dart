import 'package:flutter/widgets.dart';

/// Spacing scale: 4, 8, 12, 16, 24, 32, 48, 64 logical pixels.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double xxxl = 64;

  /// Horizontal page gutter used by every screen.
  static const double page = md;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(horizontal: page);
}

/// Corner radii used across components.
abstract final class AppRadius {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
}

/// Elevation is expressed as soft shadows rather than Material elevation to
/// keep the interface light and premium.
abstract final class AppShadows {
  /// Resting cards: soft, slightly blue.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D1D4ED8), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x08102A43), blurRadius: 3, offset: Offset(0, 1)),
  ];

  /// Hovered / floating surfaces.
  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x1F1D4ED8), blurRadius: 30, offset: Offset(0, 14)),
    BoxShadow(color: Color(0x0F102A43), blurRadius: 6, offset: Offset(0, 2)),
  ];

  /// Coloured glow under gradient buttons and badges.
  static List<BoxShadow> glow(Color color, {double strength = 1}) => [
    BoxShadow(
      color: color.withValues(alpha: 0.32 * strength),
      blurRadius: 18 * strength,
      offset: Offset(0, 6 * strength),
    ),
  ];
}
