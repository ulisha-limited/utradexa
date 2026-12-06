import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/brand_logo.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/benefit_tile.dart';
import '../widgets/welcome_hero.dart';

/// First-launch welcome / onboarding screen.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  static const _revealGroups = 6;

  late final AnimationController _entrance;
  late final List<CurvedAnimation> _reveals;

  bool _navigating = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _reveals = List.generate(_revealGroups, (index) {
      final start = index * 0.08;
      return CurvedAnimation(
        parent: _entrance,
        curve: Interval(start, start + 0.55, curve: Curves.easeOutCubic),
      );
    });
    _entrance.forward();
  }

  @override
  void dispose() {
    for (final animation in _reveals) {
      animation.dispose();
    }
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _getStarted() async {
    if (_navigating) return;
    setState(() => _navigating = true);
    await ref.read(onboardingProvider.notifier).complete();
    if (!mounted) return;
    context.go(AppRoutes.home);
  }

  void _signIn() => context.push(AppRoutes.login);

  /// Staggered fade/slide-in for each content group.
  Widget _reveal(int index, Widget child) {
    final animation = _reveals[index];
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  /// Wide windows: full-height photo beside the content.
  Widget _desktop(BuildContext context, BoxConstraints constraints) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: _reveal(
              1,
              WelcomeHero(height: constraints.maxHeight - AppSpacing.lg * 2),
            ),
          ),
          const SizedBox(width: AppSpacing.xxl),
          Expanded(
            flex: 5,
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _reveal(0, const BrandLogo(markSize: 44)),
                      const SizedBox(height: AppSpacing.xl),
                      _reveal(
                        2,
                        Semantics(
                          header: true,
                          child: Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: '${AppStrings.welcomeHeadlineLine1}\n',
                                ),
                                TextSpan(
                                  text: AppStrings.welcomeHeadlineLine2,
                                  style: TextStyle(color: AppColors.primary),
                                ),
                              ],
                            ),
                            style: textTheme.displaySmall?.copyWith(
                              fontSize: 46,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _reveal(
                        3,
                        Text(
                          AppStrings.welcomeDescription,
                          style: textTheme.bodyLarge?.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _reveal(
                        4,
                        const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: BenefitTile(
                                icon: Icons.travel_explore_rounded,
                                label: 'Discover Global Suppliers',
                              ),
                            ),
                            SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: BenefitTile(
                                icon: Icons.handshake_outlined,
                                label: 'Connect With Real Buyers',
                              ),
                            ),
                            SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: BenefitTile(
                                icon: Icons.trending_up_rounded,
                                label: 'Grow Your Business',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      _reveal(
                        5,
                        Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: AppButton(
                                    label: AppStrings.getStarted,
                                    trailingIcon: Icons.arrow_forward_rounded,
                                    size: AppButtonSize.large,
                                    expand: true,
                                    onPressed: _navigating ? null : _getStarted,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: AppButton(
                                    label: AppStrings.haveAccount,
                                    variant: AppButtonVariant.secondary,
                                    size: AppButtonSize.large,
                                    expand: true,
                                    onPressed: _signIn,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              AppStrings.poweredBy,
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 960) {
              return _desktop(context, constraints);
            }
            // The hero absorbs the space left over by the fixed content, so
            // both CTAs stay above the fold on typical phones. Very small
            // screens fall back to a minimum hero height and scroll.
            final textScale = MediaQuery.textScalerOf(context).scale(15) / 15;
            final reservedForContent = 350 + 250 * textScale;
            final heroHeight = (constraints.maxHeight - reservedForContent)
                .clamp(130.0, 300.0);
            // Keep content at a readable width on tablets / landscape.
            final horizontalPadding = ((constraints.maxWidth - 520) / 2).clamp(
              AppSpacing.lg,
              double.infinity,
            );

            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPadding,
                    vertical: AppSpacing.sm,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _reveal(0, const BrandLogo(markSize: 40)),
                          const SizedBox(height: AppSpacing.sm),
                          _reveal(1, WelcomeHero(height: heroHeight)),
                          const SizedBox(height: AppSpacing.md + 4),
                          _reveal(
                            2,
                            Semantics(
                              header: true,
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(
                                      text:
                                          '${AppStrings.welcomeHeadlineLine1}\n',
                                    ),
                                    TextSpan(
                                      text: AppStrings.welcomeHeadlineLine2,
                                      style: TextStyle(
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                                style: textTheme.displaySmall,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _reveal(
                            3,
                            Text(
                              AppStrings.welcomeDescription,
                              style: textTheme.bodyLarge?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md + 4),
                          _reveal(
                            4,
                            const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: BenefitTile(
                                    icon: Icons.travel_explore_rounded,
                                    label: 'Discover Global Suppliers',
                                  ),
                                ),
                                SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: BenefitTile(
                                    icon: Icons.handshake_outlined,
                                    label: 'Connect With Real Buyers',
                                  ),
                                ),
                                SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: BenefitTile(
                                    icon: Icons.trending_up_rounded,
                                    label: 'Grow Your Business',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      _reveal(
                        5,
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.lg),
                          child: Column(
                            children: [
                              AppButton(
                                label: AppStrings.getStarted,
                                trailingIcon: Icons.arrow_forward_rounded,
                                size: AppButtonSize.large,
                                expand: true,
                                onPressed: _navigating ? null : _getStarted,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              AppButton(
                                label: AppStrings.haveAccount,
                                variant: AppButtonVariant.secondary,
                                size: AppButtonSize.large,
                                expand: true,
                                onPressed: _signIn,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                AppStrings.poweredBy,
                                style: textTheme.bodySmall,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
