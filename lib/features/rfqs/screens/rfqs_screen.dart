import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/gradient_fab.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/quote.dart';
import '../../account/providers/account_providers.dart';
import '../../home/providers/home_providers.dart';
import '../../home/widgets/buying_request_card.dart';
import '../widgets/how_it_works.dart';
import '../widgets/quote_card.dart';

/// RFQs tab. Buyers manage their requests; suppliers browse open requests
/// and track their quotations; guests browse.
class RfqsScreen extends ConsumerWidget {
  const RfqsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final isSupplier = profile?.isSupplier ?? false;
    final isMember = profile != null;

    if (!isMember) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const PageTitle(
            title: 'Buying Requests',
            subtitle: 'What businesses are sourcing right now',
          ),
        ),
        body: const _OpenRequestsList(showGuestBanner: true),
      );
    }

    final tabs = isSupplier
        ? const [Tab(text: 'Open Requests'), Tab(text: 'My Quotations')]
        : const [Tab(text: 'My Requests'), Tab(text: 'Browse')];

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const PageTitle(
            title: 'Buying Requests',
            subtitle: 'Post needs, receive and compare quotations',
          ),
          bottom: TabBar(
            tabs: tabs,
            labelStyle: Theme.of(context).textTheme.labelLarge,
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
          ),
        ),
        floatingActionButton: isSupplier
            ? null
            : GradientFab(
                onPressed: () => context.push(AppRoutes.newRequest),
                icon: Icons.add_rounded,
                label: 'Post Request',
              ),
        body: TabBarView(
          children: isSupplier
              ? const [_OpenRequestsList(), _MyQuotationsList()]
              : const [_MyRequestsList(), _OpenRequestsList()],
        ),
      ),
    );
  }
}

class _OpenRequestsList extends ConsumerWidget {
  const _OpenRequestsList({this.showGuestBanner = false});

  final bool showGuestBanner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(buyingRequestsProvider);
    final uid = ref.watch(currentUidProvider);
    final isSupplier = ref.watch(
      currentProfileProvider.select((p) => p?.isSupplier ?? false),
    );
    final sent = isSupplier
        ? ref.watch(sentQuotesProvider).value ?? const <Quote>[]
        : const <Quote>[];
    final quotedIds = {for (final q in sent) q.rfqId};

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(buyingRequestsProvider);
        await ref.read(buyingRequestsProvider.future);
      },
      child: requests.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ErrorStateView(
          message: 'Buying requests could not be loaded.',
          onRetry: () => ref.invalidate(buyingRequestsProvider),
        ),
        data: (items) {
          final visible = items.where((r) => r.buyerId != uid).toList();
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              if (showGuestBanner) ...[
                const _GuestBanner(),
                const SizedBox(height: AppSpacing.md),
                const HowRfqsWork(),
                const SizedBox(height: AppSpacing.md),
              ],
              if (visible.isEmpty)
                const EmptyStateView(
                  icon: Icons.request_quote_outlined,
                  title: 'No open requests',
                  message: 'New sourcing requests from buyers appear here.',
                ),
              for (final r in visible) ...[
                BuyingRequestCard(
                  request: r,
                  viewLabel: isSupplier
                      ? (quotedIds.contains(r.id)
                            ? 'View Your Quotation'
                            : 'Send Quotation')
                      : AppStrings.viewRequest,
                  onView: isSupplier
                      ? () => context.push(AppRoutes.quote(r.id))
                      : null,
                  note: quotedIds.contains(r.id) ? 'You quoted on this' : null,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _GuestBanner extends StatelessWidget {
  const _GuestBanner();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: AppRadius.lgAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Source smarter on U-TRADE', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Buyers post what they need and receive quotations from '
            'suppliers. Suppliers answer requests to win new business.',
            style: textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Sign In',
                  size: AppButtonSize.small,
                  onPressed: () =>
                      context.push('${AppRoutes.login}?from=${AppRoutes.rfqs}'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: AppButton(
                  label: 'Create Account',
                  size: AppButtonSize.small,
                  variant: AppButtonVariant.secondary,
                  onPressed: () => context.push(
                    '${AppRoutes.signUp}?from=${AppRoutes.rfqs}',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MyRequestsList extends ConsumerWidget {
  const _MyRequestsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(myRequestsProvider);
    final quotes = ref.watch(receivedQuotesProvider).value ?? const <Quote>[];

    return requests.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorStateView(
        message: e is TradeException ? e.message : 'Couldn\'t load requests.',
        onRetry: () => ref.invalidate(myRequestsProvider),
      ),
      data: (items) {
        if (items.isEmpty) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              96,
            ),
            children: const [
              HowRfqsWork(),
              EmptyStateView(
                icon: Icons.campaign_outlined,
                title: 'Post your first request',
                message:
                    'Tell suppliers what you need with the Post Request '
                    'button. Quotations arrive here and in Messages.',
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            96,
          ),
          children: [
            for (final r in items) ...[
              BuyingRequestCard(
                request: r,
                viewLabel: 'Manage Request',
                onView: () => context.push(AppRoutes.request(r.id)),
                note: _quoteNote(quotes.where((q) => q.rfqId == r.id).length),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        );
      },
    );
  }

  static String? _quoteNote(int n) =>
      n == 0 ? null : '${Formatters.count(n, 'quotation')} received';
}

class _MyQuotationsList extends ConsumerWidget {
  const _MyQuotationsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quotes = ref.watch(sentQuotesProvider);
    return quotes.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorStateView(
        message: e is TradeException ? e.message : 'Couldn\'t load quotations.',
        onRetry: () => ref.invalidate(sentQuotesProvider),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyStateView(
            icon: Icons.send_outlined,
            title: 'No quotations yet',
            message:
                'Browse open requests and send quotations to buyers looking '
                'for your products.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            for (final q in items) ...[
              QuoteCard(
                quote: q,
                title: q.rfqTitle,
                actions: [
                  if (q.status == QuoteStatus.submitted)
                    AppButton(
                      label: 'Revise',
                      size: AppButtonSize.small,
                      variant: AppButtonVariant.secondary,
                      onPressed: () => context.push(AppRoutes.quote(q.rfqId)),
                    ),
                  if (q.status == QuoteStatus.accepted)
                    AppButton(
                      label: 'Open Deal Room',
                      icon: Icons.handshake_outlined,
                      size: AppButtonSize.small,
                      onPressed: () => context.push(AppRoutes.deal(q.id)),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        );
      },
    );
  }
}
