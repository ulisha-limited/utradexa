import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/motion.dart';
import '../../../models/deal.dart';
import '../../messages/widgets/chat_widgets.dart';

/// Colour pair for a deal's status.
(Color, Color) dealStatusColors(DealStatus status) => switch (status) {
  DealStatus.active => (AppColors.primary, AppColors.primarySoft),
  DealStatus.completed => (AppColors.verified, AppColors.verifiedSoft),
  DealStatus.cancelled => (AppColors.error, AppColors.errorSoft),
};

class DealStatusChip extends StatelessWidget {
  const DealStatusChip({super.key, required this.deal, this.uid});

  final Deal deal;

  /// When given, an active deal waiting on this member says "Your turn".
  final String? uid;

  @override
  Widget build(BuildContext context) {
    final yourTurn = uid != null && deal.isTurnOf(uid!);
    final (fg, bg) = yourTurn
        ? (AppColors.navy, AppColors.orangeSoft)
        : dealStatusColors(deal.status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        yourTurn ? 'Your turn' : deal.status.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Six segments that fill in as the deal progresses.
class DealStepsBar extends StatelessWidget {
  const DealStepsBar({super.key, required this.deal, this.height = 6});

  final Deal deal;
  final double height;

  @override
  Widget build(BuildContext context) {
    final done = deal.stage.index;
    final cancelled = deal.status == DealStatus.cancelled;
    return Row(
      children: [
        for (final s in DealStage.values) ...[
          if (s.index > 0) const SizedBox(width: 3),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: s.index <= done ? 1 : 0),
              duration: Motion.reduced(context)
                  ? Duration.zero
                  : Motion.slow + Duration(milliseconds: 80 * s.index),
              curve: Motion.curve,
              builder: (context, t, _) => ClipRRect(
                borderRadius: BorderRadius.circular(height),
                child: Stack(
                  children: [
                    Container(height: height, color: AppColors.border),
                    FractionallySizedBox(
                      widthFactor: t,
                      child: Container(
                        height: height,
                        color: cancelled
                            ? AppColors.textSecondary
                            : deal.status == DealStatus.completed
                            ? AppColors.verified
                            : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Vertical timeline of every stage: done, current (next to confirm) and
/// upcoming, with who confirmed each step and any reference.
class DealTimeline extends StatelessWidget {
  const DealTimeline({super.key, required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final next = deal.nextStage;
    return Column(
      children: [
        for (final s in DealStage.values)
          FadeSlideIn(
            index: s.index,
            child: _TimelineRow(
              stage: s,
              step: deal.steps[s],
              done: s.index <= deal.stage.index,
              current: s == next,
              last: s.isLast,
              deal: deal,
              uid: uid,
            ),
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.stage,
    required this.step,
    required this.done,
    required this.current,
    required this.last,
    required this.deal,
    required this.uid,
  });

  final DealStage stage;
  final DealStep? step;
  final bool done;
  final bool current;
  final bool last;
  final Deal deal;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mine = deal.sideOf(uid) == stage.owner;
    final who = stage.owner == DealSide.buyer
        ? deal.buyerName
        : deal.supplierName;
    final color = done
        ? AppColors.verified
        : current
        ? AppColors.primary
        : AppColors.border;

    Widget dot = AnimatedContainer(
      duration: Motion.medium,
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? AppColors.verified : AppColors.background,
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(
        done ? Icons.check_rounded : _icon(stage),
        size: 16,
        color: done
            ? Colors.white
            : current
            ? AppColors.primary
            : AppColors.textSecondary,
      ),
    );
    if (current && deal.isActive) dot = _Glow(child: dot);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                dot,
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done ? AppColors.verified : AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          stage.label,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: done || current
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        mine ? 'You' : who,
                        style: textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  if (step != null)
                    Text(
                      '${chatDayLabel(step!.at)} at ${clockTime(step!.at)}'
                      '${step!.note.isEmpty ? '' : ' · Ref: ${step!.note}'}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.verified,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
                    Text(
                      current && deal.isActive
                          ? (mine
                                ? 'Waiting for you. ${stage.description}'
                                : 'Waiting for $who. ${stage.description}')
                          : stage.description,
                      style: textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _icon(DealStage s) => switch (s) {
    DealStage.accepted => Icons.handshake_outlined,
    DealStage.proforma => Icons.description_outlined,
    DealStage.deposit => Icons.payments_outlined,
    DealStage.production => Icons.precision_manufacturing_outlined,
    DealStage.shipped => Icons.local_shipping_outlined,
    DealStage.delivered => Icons.inventory_outlined,
  };
}

/// Soft pulsing ring around the step that's waiting.
class _Glow extends StatefulWidget {
  const _Glow({required this.child});

  final Widget child;

  @override
  State<_Glow> createState() => _GlowState();
}

class _GlowState extends State<_Glow> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A few pulses to draw the eye, then it rests on the glow.
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.repeat(reverse: true, count: 6);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18 + 0.22 * _c.value),
            blurRadius: 4 + 8 * _c.value,
            spreadRadius: 1 + 2 * _c.value,
          ),
        ],
      ),
      child: child,
    ),
    child: widget.child,
  );
}
