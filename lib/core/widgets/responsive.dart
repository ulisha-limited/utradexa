import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';

/// Window-size breakpoints (Material 3 window classes).
abstract final class Breakpoints {
  /// Below this: phones (bottom navigation).
  static const double medium = 600;

  /// From here: desktop layout (top navigation bar, multi-column pages).
  static const double expanded = 1024;

  /// Content never grows wider than this on large monitors.
  static const double maxContent = 1240;
}

enum WindowSize { compact, medium, expanded }

extension ResponsiveContext on BuildContext {
  double get windowWidth => MediaQuery.sizeOf(this).width;

  WindowSize get windowSize {
    final w = windowWidth;
    if (w >= Breakpoints.expanded) return WindowSize.expanded;
    if (w >= Breakpoints.medium) return WindowSize.medium;
    return WindowSize.compact;
  }

  bool get isCompact => windowSize == WindowSize.compact;
  bool get isDesktop => windowSize == WindowSize.expanded;
}

/// Centres [child] and caps its width, so pages read well on wide screens.
class ResponsiveCenter extends StatelessWidget {
  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = Breakpoints.maxContent,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Horizontal page padding that grows with the window.
EdgeInsets pageGutter(BuildContext context) => EdgeInsets.symmetric(
  horizontal: switch (context.windowSize) {
    WindowSize.compact => 16,
    WindowSize.medium => 24,
    WindowSize.expanded => 32,
  },
);

/// Grid columns for product-style cards at a given content width.
int cardColumns(double width) {
  if (width >= 1180) return 5;
  if (width >= 900) return 4;
  if (width >= 600) return 3;
  return 2;
}

/// A whole page (including its app bar) centred at [maxWidth] on wide
/// windows, on a full-width background.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child, required this.maxWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.canvas,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    ),
  );
}
