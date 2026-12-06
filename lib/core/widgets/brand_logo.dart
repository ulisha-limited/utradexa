import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_strings.dart';

/// U-TRADE logo: the brand mark followed by the wordmark and (optionally)
/// the brand descriptor.
class BrandLogo extends StatelessWidget {
  const BrandLogo({
    super.key,
    this.markSize = 40,
    this.showWordmark = true,
    this.showDescriptor = true,
    this.onDark = false,
  });

  final double markSize;
  final bool showWordmark;
  final bool showDescriptor;

  /// Use light colours for placement on dark backgrounds.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final mark = GlobeMark(size: markSize, onDark: onDark);
    if (!showWordmark) return mark;

    final wordSize = markSize * 0.5;
    return Semantics(
      label: '${AppStrings.brandName}, ${AppStrings.brandDescriptor}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          SizedBox(width: markSize * 0.24),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'U',
                      style: TextStyle(
                        color: onDark ? Colors.white : AppColors.primary,
                      ),
                    ),
                    const TextSpan(
                      text: '-',
                      style: TextStyle(color: AppColors.orange),
                    ),
                    TextSpan(
                      text: 'TRADE',
                      style: TextStyle(
                        color: onDark ? Colors.white : AppColors.navy,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: wordSize,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
                textScaler: TextScaler.noScaling,
              ),
              if (showDescriptor) ...[
                SizedBox(height: markSize * 0.1),
                Text(
                  AppStrings.brandDescriptor,
                  style: TextStyle(
                    fontSize: math.max(8, markSize * 0.2),
                    height: 1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                    color: onDark ? Colors.white70 : AppColors.textSecondary,
                  ),
                  textScaler: TextScaler.noScaling,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The U-TRADE mark on its own (assets/images/logo.png, with 2x–4x variants).
///
/// The artwork sits on white, so it's drawn as a rounded white tile: invisible
/// on white surfaces and a neat badge on tinted or dark ones.
class GlobeMark extends StatelessWidget {
  const GlobeMark({super.key, this.size = 40, this.onDark = false});

  static const asset = 'assets/images/logo.png';

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final inset = onDark ? size * 0.08 : 0.0;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        asset,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        // Keeps layout stable if the asset is ever missing.
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}
