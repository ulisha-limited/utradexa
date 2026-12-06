import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_image.dart';

/// Navy promotional banner with a container-terminal photograph.
class HeroBanner extends StatelessWidget {
  const HeroBanner({super.key, required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: AppSpacing.pagePadding,
      child: Container(
        constraints: const BoxConstraints(minHeight: 200),
        decoration: const BoxDecoration(
          color: AppColors.navyBrand,
          borderRadius: AppRadius.xlAll,
          boxShadow: AppShadows.raised,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            const Positioned.fill(
              child: AppImage(
                source: AppAssets.homeBanner,
                alignment: Alignment(0.6, 0),
                fallbackIcon: Icons.directions_boat_outlined,
              ),
            ),
            // Navy gradient from the left keeps copy legible.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: [0, 0.55, 1],
                    colors: [
                      AppColors.navyBrand,
                      Color(0xE6102A43),
                      Color(0x33102A43),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg - 4),
              child: FractionallySizedBox(
                widthFactor: 0.78,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 18,
                          height: 3,
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            AppStrings.tagline,
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: textTheme.labelSmall?.copyWith(
                              color: Colors.white70,
                              letterSpacing: 0.9,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Semantics(
                      header: true,
                      child: Text(
                        AppStrings.heroHeadline,
                        style: textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          height: 1.22,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      AppStrings.heroBody,
                      style: textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppButton(
                      label: AppStrings.heroCta,
                      trailingIcon: Icons.arrow_forward_rounded,
                      variant: AppButtonVariant.accent,
                      size: AppButtonSize.small,
                      onPressed: onExplore,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
