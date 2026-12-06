import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../notifications/providers/notification_providers.dart';

/// Home app bar: a full-width blue gradient (running up under the status
/// bar) with the brand, notifications and the account button, finished
/// with an orange swoosh in the corner.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key});

  /// Shared with the status-bar strip so the two blend seamlessly.
  static const gradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    // Deep navy → brand blue, matching the hero banner and buttons.
    colors: [Color(0xFF0A1F44), Color(0xFF0D3275), Color(0xFF1250C4)],
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Container(
        decoration: const BoxDecoration(gradient: gradient),
        child: Stack(
          children: [
            // Faint "trade route" texture.
            const Positioned(right: 70, top: -30, child: _Ring(size: 150)),
            const Positioned(right: -40, top: 20, child: _Ring(size: 110)),
            // Orange swoosh sweeping up the bottom-right corner.
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _SwooshPainter()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.md + 4,
              ),
              child: Row(
                children: [
                  const GlobeMark(size: 50),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.homeGreeting,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          AppStrings.homeSubGreeting,
                          style: textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _HeaderIconButton(
                    icon: Icons.notifications_rounded,
                    tooltip: 'Notifications',
                    onPressed: () => context.push(AppRoutes.notifications),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Tooltip(
                    message: 'Profile',
                    child: Semantics(
                      button: true,
                      label: 'Open profile',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        onTap: () => context.go(AppRoutes.profile),
                        child: const Padding(
                          padding: EdgeInsets.all(AppSpacing.xxs),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.white,
                                child: Icon(
                                  Icons.person_rounded,
                                  color: AppColors.navyBrand,
                                  size: 22,
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 14,
        ),
      ),
    ),
  );
}

class _HeaderIconButton extends ConsumerWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider);
    return Tooltip(
      message: unread > 0 ? '$tooltip, $unread unread' : tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.16),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 24, color: Colors.white),
                if (unread > 0)
                  Positioned(
                    top: 9,
                    right: 10,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B47),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwooshPainter extends CustomPainter {
  const _SwooshPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Path curve(double lift) => Path()
      ..moveTo(w * 0.52, h + 6)
      ..quadraticBezierTo(
        w * 0.86,
        h * (0.98 - lift),
        w + 8,
        h * (0.30 - lift),
      );
    // Soft lighter blue band, then the orange stroke on top.
    canvas.drawPath(
      curve(0.12),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..color = Colors.white.withValues(alpha: 0.08),
    );
    canvas.drawPath(
      curve(0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 9
        ..shader = AppGradients.accent.createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_SwooshPainter oldDelegate) => false;
}
