import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';

const _gold = Color(0xFFF5A524);

/// Read-only stars for an average rating (half stars supported).
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.rating, this.size = 14});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${rating.toStringAsFixed(1)} out of 5 stars',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star_rounded
                : rating >= i - 0.5
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: size,
            color: rating >= i - 0.5 ? _gold : AppColors.border,
          ),
      ],
    ),
  );
}

/// Compact "★ 4.8 (12)" label.
class RatingLabel extends StatelessWidget {
  const RatingLabel({
    super.key,
    required this.rating,
    required this.count,
    this.size = 12,
  });

  final double rating;
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.star_rounded, size: size + 2, color: _gold),
      const SizedBox(width: 2),
      Text(
        '${rating.toStringAsFixed(1)} ($count)',
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    ],
  );
}

/// Tappable 1–5 star input; the chosen star pops.
class StarInput extends StatelessWidget {
  const StarInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = 36,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final double size;

  static const labels = ['Poor', 'Fair', 'Good', 'Very good', 'Excellent'];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        IconButton(
          tooltip: '$i star${i == 1 ? '' : 's'}: ${labels[i - 1]}',
          onPressed: () => onChanged(i),
          icon: AnimatedScale(
            scale: i == value ? 1.25 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: Icon(
              i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i <= value ? _gold : AppColors.border,
            ),
          ),
        ),
    ],
  );
}
