import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/deal_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/buying_request.dart';
import '../../../models/conversation.dart';
import '../../../models/quote.dart';
import '../../account/providers/account_providers.dart';
import '../../home/providers/home_providers.dart';
import '../widgets/quote_card.dart';

/// Buyer's view of their own request: details, status and quotations.
class RequestDetailScreen extends ConsumerWidget {
  const RequestDetailScreen({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(myRequestsProvider);
    return requests.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorStateView(
          message: e is TradeException ? e.message : 'Couldn\'t load request.',
          onRetry: () => ref.invalidate(myRequestsProvider),
        ),
      ),
      data: (items) {
        final request = items.where((r) => r.id == requestId).firstOrNull;
        if (request == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyStateView(
              icon: Icons.search_off_rounded,
              title: 'Request not found',
              message:
                  'It may have been removed, or belongs to another '
                  'account.',
            ),
          );
        }
        return _RequestDetail(request: request);
      },
    );
  }
}

class _RequestDetail extends ConsumerStatefulWidget {
  const _RequestDetail({required this.request});

  final BuyingRequest request;

  @override
  ConsumerState<_RequestDetail> createState() => _RequestDetailState();
}

class _RequestDetailState extends ConsumerState<_RequestDetail> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showAppSnackBar(context, done);
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleStatus() {
    final r = widget.request;
    final next = r.isOpen ? RequestStatus.closed : RequestStatus.open;
    return _run(() async {
      await ref.read(tradeRepositoryProvider).setRequestStatus(r.id, next);
      ref.invalidate(buyingRequestsProvider);
    }, r.isOpen ? 'Request closed to new quotations' : 'Request reopened');
  }

  /// Accepting opens the deal room where both sides track the order.
  Future<void> _accept(Quote q) async {
    final uid = ref.read(currentUidProvider);
    final profile = ref.read(currentProfileProvider);
    if (uid == null || profile == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        icon: Icon(Icons.handshake_outlined, color: AppColors.primary),
        title: Text('Accept ${q.supplierName}\'s quotation?'),
        content: Text(
          '${q.price} · ${q.leadTime}\n\n'
          'This opens a Deal Room where you and the supplier track the order '
          'step by step: proforma invoice, payment, production, shipping and '
          'delivery, with documents in one place.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Not yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Accept & open deal'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await ref
          .read(dealRepositoryProvider)
          .acceptQuote(
            q,
            buyer: ChatParty(uid: uid, name: profile.displayName),
          );
      if (!mounted) return;
      showAppSnackBar(context, 'Deal room opened with ${q.supplierName}');
      unawaited(context.push(AppRoutes.deal(id)));
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setQuote(Quote q, QuoteStatus status) => _run(
    () => ref.read(tradeRepositoryProvider).setQuoteStatus(q.id, status),
    switch (status) {
      QuoteStatus.accepted => 'Quotation from ${q.supplierName} accepted',
      QuoteStatus.declined => 'Quotation declined',
      QuoteStatus.submitted => 'Quotation reopened',
    },
  );

  void _message(Quote q) {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    context.push(
      AppRoutes.chat(
        Conversation.idFor(uid, q.supplierId),
        name: q.supplierName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final textTheme = Theme.of(context).textTheme;
    final quotes = ref.watch(receivedQuotesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Request')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(r.productName, style: textTheme.headlineSmall),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: r.isOpen
                      ? AppColors.verifiedSoft
                      : AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  r.status.label,
                  style: textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: r.isOpen
                        ? AppColors.verified
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Posted ${Formatters.date(r.postedAt)}',
            style: textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          for (final (label, value) in [
            ('Quantity', r.quantity),
            ('Destination', r.destination),
            ('Your location', r.buyerLocation),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: textTheme.bodySmall)),
                  Text(
                    value,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (r.details != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              r.details!,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: r.isOpen ? 'Close Request' : 'Reopen Request',
            icon: r.isOpen ? Icons.lock_outline_rounded : Icons.lock_open,
            variant: AppButtonVariant.secondary,
            expand: true,
            onPressed: _busy ? null : _toggleStatus,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('Quotations', style: textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          quotes.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(
              e is TradeException ? e.message : 'Couldn\'t load quotations.',
            ),
            data: (all) {
              final items = all.where((q) => q.rfqId == r.id).toList();
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.hourglass_empty_rounded,
                  title: 'No quotations yet',
                  message:
                      'Suppliers who can meet your request will send '
                      'quotations here. You\'ll also see them in Messages.',
                );
              }
              return Column(
                children: [
                  for (final q in items) ...[
                    QuoteCard(
                      quote: q,
                      actions: [
                        if (q.status == QuoteStatus.accepted)
                          AppButton(
                            label: 'Open Deal Room',
                            icon: Icons.handshake_outlined,
                            size: AppButtonSize.small,
                            onPressed: () => context.push(AppRoutes.deal(q.id)),
                          )
                        else
                          AppButton(
                            label: 'Accept',
                            size: AppButtonSize.small,
                            onPressed: _busy ? null : () => _accept(q),
                          ),
                        if (q.status == QuoteStatus.submitted)
                          AppButton(
                            label: 'Decline',
                            size: AppButtonSize.small,
                            variant: AppButtonVariant.secondary,
                            onPressed: _busy
                                ? null
                                : () => _setQuote(q, QuoteStatus.declined),
                          ),
                        AppButton(
                          label: 'Message',
                          icon: Icons.chat_bubble_outline_rounded,
                          size: AppButtonSize.small,
                          variant: AppButtonVariant.secondary,
                          onPressed: () => _message(q),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
