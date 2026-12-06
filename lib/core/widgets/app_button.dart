import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

enum AppButtonVariant {
  /// Brand blue, for primary actions.
  primary,

  /// Outlined blue, for secondary actions.
  secondary,

  /// Orange, reserved for selective emphasis. Uses navy text because white
  /// on #FF8A34 does not meet WCAG contrast requirements.
  accent,

  /// White fill, for use on dark/brand-coloured backgrounds.
  inverse,
}

enum AppButtonSize { small, medium, large }

/// The single button component used throughout the app.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.medium,
    this.icon,
    this.trailingIcon,
    this.expand = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool expand;
  final String? semanticLabel;

  double get _height => switch (size) {
    AppButtonSize.small => 38,
    AppButtonSize.medium => 46,
    AppButtonSize.large => 54,
  };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final textStyle = size == AppButtonSize.small
        ? textTheme.labelMedium
        : textTheme.labelLarge;
    final iconSize = size == AppButtonSize.small ? 16.0 : 20.0;
    final hPadding = size == AppButtonSize.small
        ? AppSpacing.xs
        : AppSpacing.lg;

    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: iconSize),
          const SizedBox(width: AppSpacing.xs),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: AppSpacing.xs),
          Icon(trailingIcon, size: iconSize),
        ],
      ],
    );

    final shape = RoundedRectangleBorder(
      borderRadius: size == AppButtonSize.small
          ? AppRadius.smAll
          : AppRadius.mdAll,
    );
    final minimumSize = Size(expand ? double.infinity : 0, _height);
    final padding = EdgeInsets.symmetric(horizontal: hPadding);

    final Widget button = switch (variant) {
      AppButtonVariant.secondary => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
          textStyle: textStyle,
          backgroundColor: AppColors.background,
        ),
        child: child,
      ),
      AppButtonVariant.inverse => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: _fill,
          foregroundColor: _foreground,
          minimumSize: minimumSize,
          padding: padding,
          shape: shape,
          textStyle: textStyle,
          elevation: 0,
        ),
        child: child,
      ),
      // Primary and accent: gradient fill with a soft coloured glow.
      _ => DecoratedBox(
        decoration: BoxDecoration(
          gradient: onPressed == null
              ? null
              : variant == AppButtonVariant.accent
              ? AppGradients.accent
              : AppGradients.primary,
          color: onPressed == null ? AppColors.border : null,
          borderRadius: shape.borderRadius,
          boxShadow: onPressed == null || size == AppButtonSize.small
              ? null
              : AppShadows.glow(_fill, strength: 0.8),
        ),
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: _foreground,
            disabledForegroundColor: AppColors.textSecondary,
            minimumSize: minimumSize,
            padding: padding,
            shape: shape,
            textStyle: textStyle?.copyWith(fontWeight: FontWeight.w700),
            elevation: 0,
          ),
          child: child,
        ),
      ),
    };

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: _PressScale(enabled: onPressed != null, child: button),
    );
  }

  Color get _fill => switch (variant) {
    AppButtonVariant.accent => AppColors.orange,
    AppButtonVariant.inverse => Colors.white,
    _ => AppColors.primary,
  };

  Color get _foreground => switch (variant) {
    AppButtonVariant.accent => AppColors.navyBrand,
    AppButtonVariant.inverse => AppColors.navyBrand,
    _ => Colors.white,
  };
}

/// Sinks slightly while pressed.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (widget.enabled && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 0.97 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}
