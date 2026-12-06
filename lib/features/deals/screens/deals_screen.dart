import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/deal.dart';
import '../../account/providers/account_providers.dart';
import '../../messages/widgets/chat_widgets.dart';
import '../deal_providers.dart';
import '../widgets/deal_widgets.dart';

/// All of the member's deals: in progress (those waiting on them first),
/// completed and cancelled.
class DealsScreen extends ConsumerStatefulWidget {
  const DealsScreen({super.key});

  @override
  ConsumerState<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends ConsumerState<DealsScreen> {
  DealStatus _tab = DealStatus.active;

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final deals = ref.watch(myDealsProvider);
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(title: const Text('My Deals')),
      body: deals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorStateView(
          message: e is TradeException ? e.message : 'Couldn\'t load deals.',
          onRetry: () => ref.invalidate(myDealsProvider),
        ),
        data: (all) {
          if (all.isEmpty || uid == null) {
            return const EmptyStateView(
              icon: Icons.handshake_outlined,
              title: 'No deals yet',
              message:
                  'When a buyer accepts a quotation, a Deal Room opens where '
                  'both sides track payment, production, shipping and '
                  'delivery.',
            );
          }
          final count = {
            for (final s in DealStatus.values)
              s: all.where((d) => d.status == s).length,
          };
          final items = all.where((d) => d.status == _tab).toList()
            ..sort((a, b) {
              // Deals waiting on me first.
              final t = (b.isTurnOf(uid) ? 1 : 0) - (a.isTurnOf(uid) ? 1 : 0);
              return t != 0
                  ? t
                  : (b.updatedAt ?? b.createdAt).compareTo(
                      a.updatedAt ?? a.createdAt,
                    );
            });
          return ListView(
            padding: EdgeInsets.fromLTRB(
              pageGutter(context).left,
              AppSpacing.md,
              pageGutter(context).right,
              AppSpacing.xl,
            ),
            children: [
              ResponsiveCenter(
                maxWidth: 860,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Summary(deals: all, uid: uid),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: [
                        for (final s in DealStatus.values)
                          ChoiceChip(
                            label: Text('${s.label} (${count[s]})'),
                            selected: _tab == s,
                            labelStyle: TextStyle(
                              color: _tab == s
                                  ? Colors.white
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) => setState(() => _tab = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xl),
                        child: Text(
                          'No ${_tab.label.toLowerCase()} deals.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    else
                      for (final (i, d) in items.indexed)
                        FadeSlideIn(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            child: DealCard(deal: d, uid: uid),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.deals, required this.uid});

  final List<Deal> deals;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final yourTurn = deals.where((d) => d.isTurnOf(uid)).length;
    final active = deals.where((d) => d.isActive).length;
    final done = deals.where((d) => d.status == DealStatus.completed).length;
    Widget stat(String label, int value, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedCount(
              value: value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
    return Row(
      children: [
        stat('Your turn', yourTurn, AppColors.orange),
        const SizedBox(width: AppSpacing.sm),
        stat('In progress', active, AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        stat('Completed', done, AppColors.verified),
      ],
    );
  }
}

/// A deal summary card (used in My Deals and the chat banner list).
class DealCard extends StatelessWidget {
  const DealCard({super.key, required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final other = deal.otherName(uid);
    final next = deal.nextStage;
    return HoverLift(
      child: Material(
        color: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(
            color: deal.isTurnOf(uid) ? AppColors.orange : AppColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => context.push(AppRoutes.deal(deal.id)),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ChatAvatar(name: other, radius: 20),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            deal.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'with $other · ${deal.price}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    DealStatusChip(deal: deal, uid: uid),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                DealStepsBar(deal: deal),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  switch (deal.status) {
                    DealStatus.completed =>
                      'Delivered ${chatDayLabel(deal.updatedAt ?? deal.createdAt)}',
                    DealStatus.cancelled => 'Cancelled',
                    DealStatus.active =>
                      deal.isTurnOf(uid)
                          ? 'Next: ${next!.action}'
                          : 'Next: ${next!.label} by '
                                '${next.owner == DealSide.buyer ? deal.buyerName : deal.supplierName}',
                  },
                  style: textTheme.labelMedium?.copyWith(
                    color: deal.isTurnOf(uid)
                        ? AppColors.orange
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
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
