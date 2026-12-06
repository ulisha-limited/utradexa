import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

/// Extended floating action button with the brand gradient and a glow.
class GradientFab extends StatelessWidget {
  const GradientFab({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: AppGradients.primary,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      boxShadow: AppShadows.glow(AppColors.primary),
    ),
    child: FloatingActionButton.extended(
      heroTag: null,
      onPressed: onPressed,
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      icon: Icon(icon),
      label: Text(label),
    ),
  );
}
