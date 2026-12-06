import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/star_rating.dart';
import '../../../data/repositories/deal_repository.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../models/review.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/conversation.dart';
import '../../../models/deal.dart';
import '../../account/providers/account_providers.dart';
import '../../billing/billing_providers.dart' show urlOpenerProvider;
import '../../messages/widgets/chat_widgets.dart';
import '../deal_providers.dart';
import '../widgets/deal_widgets.dart';

/// Picks a file for a deal (overridable in tests).
typedef DealFilePicker =
    Future<({String name, Uint8List bytes, String contentType})?> Function();

final dealFilePickerProvider = Provider<DealFilePicker>(
  (ref) => () async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final ext = (file.extension ?? '').toLowerCase();
    return (
      name: file.name,
      bytes: bytes,
      contentType: switch (ext) {
        'pdf' => 'application/pdf',
        'png' => 'image/png',
        _ => 'image/jpeg',
      },
    );
  },
);

/// The deal room: progress, the member's next step, documents and chat.
class DealScreen extends ConsumerWidget {
  const DealScreen({super.key, required this.dealId});

  final String dealId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final deal = ref.watch(dealProvider(dealId));
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(title: const Text('Deal Room')),
      body: deal.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorStateView(
          message: e is TradeException ? e.message : 'Couldn\'t load the deal.',
          onRetry: () => ref.invalidate(myDealsProvider),
        ),
        data: (d) => d == null || uid == null
            ? const EmptyStateView(
                icon: Icons.handshake_outlined,
                title: 'Deal not found',
                message:
                    'It may still be opening, or it belongs to another '
                    'account.',
              )
            : _DealBody(deal: d, uid: uid),
      ),
    );
  }
}

class _DealBody extends StatelessWidget {
  const _DealBody({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final wide = context.windowWidth >= 960;
    final timeline = _Card(
      title: 'Progress',
      child: DealTimeline(deal: deal, uid: uid),
    );
    final side = [
      _NextStepCard(deal: deal, uid: uid),
      const SizedBox(height: AppSpacing.md),
      if (deal.status == DealStatus.completed) ...[
        _ReviewCard(deal: deal, uid: uid),
        const SizedBox(height: AppSpacing.md),
      ],
      _DocumentsCard(deal: deal, uid: uid),
      const SizedBox(height: AppSpacing.md),
      _MoreActions(deal: deal, uid: uid),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(
        pageGutter(context).left,
        AppSpacing.md,
        pageGutter(context).right,
        AppSpacing.xl,
      ),
      children: [
        ResponsiveCenter(
          maxWidth: 1100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn(
                child: _Header(deal: deal, uid: uid),
              ),
              const SizedBox(height: AppSpacing.md),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: timeline),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: side,
                      ),
                    ),
                  ],
                )
              else ...[
                side.first,
                const SizedBox(height: AppSpacing.md),
                timeline,
                const SizedBox(height: AppSpacing.md),
                ...side.skip(2),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final other = deal.otherName(uid);
    final mySide = deal.sideOf(uid) == DealSide.buyer ? 'Buying' : 'Selling';
    final step = deal.stage.index + 1;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navyDeep, AppColors.navyBrand, Color(0xFF1B4F8C)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ChatAvatar(name: other, radius: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$mySide · with $other',
                      style: textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    Text(
                      deal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              DealStatusChip(deal: deal, uid: uid),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              _Pill(icon: Icons.sell_outlined, text: deal.price),
              if (deal.leadTime.isNotEmpty)
                _Pill(icon: Icons.schedule_rounded, text: deal.leadTime),
              _Pill(
                icon: Icons.event_outlined,
                text: 'Opened ${chatDayLabel(deal.createdAt)}',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Text(switch (deal.status) {
                DealStatus.completed => 'All 6 steps complete',
                DealStatus.cancelled => 'Cancelled at step $step of 6',
                DealStatus.active => 'Step $step of 6 · ${deal.stage.label}',
              }, style: textTheme.labelLarge?.copyWith(color: Colors.white)),
              const Spacer(),
              AnimatedCount(
                value: (deal.progress * 100).round(),
                style: textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '%',
                style: textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          DealStepsBar(deal: deal, height: 8),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white70),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    // A Material (not a decorated box) so list rows inside keep their ink.
    color: AppColors.background,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: AppColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    ),
  );
}

// ------------------------------------------------------------- next step

class _NextStepCard extends ConsumerStatefulWidget {
  const _NextStepCard({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  ConsumerState<_NextStepCard> createState() => _NextStepCardState();
}

class _NextStepCardState extends ConsumerState<_NextStepCard> {
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm(DealStage next) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(dealRepositoryProvider)
          .advance(
            widget.deal,
            by: ChatParty(uid: widget.uid, name: profile.displayName),
            note: _note.text,
          );
      _note.clear();
      if (mounted) {
        showAppSnackBar(
          context,
          next.isLast
              ? 'Deal completed. Great trading!'
              : '${next.label} confirmed',
        );
      }
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String? _noteHint(DealStage s) => switch (s) {
    DealStage.proforma => 'Invoice number (optional)',
    DealStage.deposit => 'Payment reference (optional)',
    DealStage.shipped => 'Tracking or B/L number (optional)',
    DealStage.production => 'Inspection or batch note (optional)',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final deal = widget.deal;
    final textTheme = Theme.of(context).textTheme;
    final next = deal.nextStage;

    final Widget content;
    if (deal.status == DealStatus.completed) {
      content = _Banner(
        icon: Icons.celebration_rounded,
        color: AppColors.verified,
        title: 'Deal completed',
        message:
            'Delivered and confirmed. This deal now counts towards '
            '${deal.supplierName}\'s track record on U-TRADE.',
      );
    } else if (deal.status == DealStatus.cancelled) {
      content = _Banner(
        icon: Icons.block_rounded,
        color: AppColors.error,
        title: 'Deal cancelled',
        message: [
          deal.cancelledBy == widget.uid
              ? 'You cancelled this deal.'
              : '${deal.otherName(widget.uid)} cancelled this deal.',
          if ((deal.cancelReason ?? '').isNotEmpty)
            'Reason: ${deal.cancelReason}',
        ].join(' '),
      );
    } else if (next != null && deal.isTurnOf(widget.uid)) {
      final hint = _noteHint(next);
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your turn',
            style: textTheme.labelLarge?.copyWith(color: AppColors.orange),
          ),
          const SizedBox(height: 2),
          Text(
            next.label,
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            next.description,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _note,
              maxLength: 200,
              decoration: InputDecoration(hintText: hint, counterText: ''),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: next.action,
            icon: next.isLast
                ? Icons.verified_rounded
                : Icons.check_circle_outline_rounded,
            expand: true,
            onPressed: _busy ? null : () => _confirm(next),
          ),
        ],
      );
    } else {
      final who = next?.owner == DealSide.buyer
          ? deal.buyerName
          : deal.supplierName;
      content = _Banner(
        icon: Icons.hourglass_top_rounded,
        color: AppColors.primary,
        title: 'Waiting for $who',
        message: next == null
            ? ''
            : '${next.label}: ${next.description} You\'ll get a notification '
                  'when it\'s done.',
      );
    }

    return AnimatedSwitcher(
      duration: Motion.medium,
      child: _Card(
        key: ValueKey('${deal.stage}-${deal.status}'),
        title: 'Next step',
        child: content,
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- documents

class _DocumentsCard extends ConsumerStatefulWidget {
  const _DocumentsCard({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  ConsumerState<_DocumentsCard> createState() => _DocumentsCardState();
}

class _DocumentsCardState extends ConsumerState<_DocumentsCard> {
  bool _uploading = false;

  /// Sensible default document type for the side and stage.
  DealDocumentKind _suggestedKind() {
    final deal = widget.deal;
    final buyer = deal.sideOf(widget.uid) == DealSide.buyer;
    if (buyer) return DealDocumentKind.paymentProof;
    return switch (deal.nextStage) {
      DealStage.proforma => DealDocumentKind.proforma,
      DealStage.shipped => DealDocumentKind.billOfLading,
      DealStage.production => DealDocumentKind.photo,
      _ => DealDocumentKind.invoice,
    };
  }

  Future<void> _add() async {
    final kind = await showModalBottomSheet<DealDocumentKind>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'What are you sharing?',
                style: Theme.of(sheet).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'PDF or photo, up to 10 MB. Only you and '
                '${widget.deal.otherName(widget.uid)} can see it.',
                style: Theme.of(sheet).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final k in DealDocumentKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: k == _suggestedKind(),
                      onSelected: (_) => Navigator.of(sheet).pop(k),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (kind == null || !mounted) return;
    final picked = await ref.read(dealFilePickerProvider)();
    if (picked == null || !mounted) return;
    if (picked.bytes.lengthInBytes > 10 * 1024 * 1024) {
      showAppSnackBar(context, 'Choose a file under 10 MB.');
      return;
    }
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
    setState(() => _uploading = true);
    final repo = ref.read(dealRepositoryProvider);
    try {
      final url = await repo.uploadDocument(
        deal: widget.deal,
        uid: widget.uid,
        fileName: picked.name,
        bytes: picked.bytes,
        contentType: picked.contentType,
      );
      await repo.addDocument(
        widget.deal,
        by: ChatParty(uid: widget.uid, name: profile.displayName),
        name: picked.name,
        url: url,
        kind: kind,
        contentType: picked.contentType,
      );
      if (mounted) showAppSnackBar(context, '${kind.label} shared');
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(dealDocumentsProvider(widget.deal.id));
    final textTheme = Theme.of(context).textTheme;
    final open = widget.deal.status != DealStatus.cancelled;
    return _Card(
      title: 'Documents',
      trailing: open
          ? TextButton.icon(
              onPressed: _uploading ? null : _add,
              icon: _uploading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(_uploading ? 'Uploading…' : 'Add'),
            )
          : null,
      child: docs.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) =>
            Text('Couldn\'t load documents.', style: textTheme.bodySmall),
        data: (items) => items.isEmpty
            ? Text(
                'Share the proforma invoice, payment proof, packing list, '
                'certificates or shipping documents here so everything about '
                'this order is in one place.',
                style: textTheme.bodySmall,
              )
            : Column(
                children: [
                  for (final (i, d) in items.indexed)
                    FadeSlideIn(
                      index: i,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primarySoft,
                          child: Icon(
                            d.isImage
                                ? Icons.image_outlined
                                : Icons.picture_as_pdf_outlined,
                            color: AppColors.primary,
                          ),
                        ),
                        title: Text(
                          d.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${d.kind.label} · '
                          '${d.uploadedBy == widget.uid ? 'You' : widget.deal.otherName(widget.uid)}'
                          ' · ${chatDayLabel(d.createdAt)}',
                        ),
                        trailing: const Icon(
                          Icons.open_in_new_rounded,
                          size: 18,
                        ),
                        onTap: () => ref.read(urlOpenerProvider)(
                          Uri.parse(d.url),
                          sameTab: false,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------- actions

class _MoreActions extends ConsumerWidget {
  const _MoreActions({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _CancelDialog(otherName: deal.otherName(uid)),
    );
    if (text == null) return;
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
    try {
      await ref
          .read(dealRepositoryProvider)
          .cancel(
            deal,
            by: ChatParty(uid: uid, name: profile.displayName),
            reason: text,
          );
      if (context.mounted) showAppSnackBar(context, 'Deal cancelled');
    } on TradeException catch (e) {
      if (context.mounted) showAppSnackBar(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = deal.otherName(uid);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: 'Message $other',
          icon: Icons.chat_bubble_outline_rounded,
          variant: AppButtonVariant.secondary,
          expand: true,
          onPressed: () => unawaited(
            context.push(AppRoutes.chat(deal.conversationId, name: other)),
          ),
        ),
        if (deal.canCancel)
          TextButton(
            onPressed: () => _cancel(context, ref),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Cancel deal'),
          ),
      ],
    );
  }
}

/// Asks for confirmation (and an optional reason); pops the reason, or
/// `null` to keep the deal.
class _CancelDialog extends StatefulWidget {
  const _CancelDialog({required this.otherName});

  final String otherName;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cancel this deal?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.otherName} will be notified. Deals can be cancelled '
          'until the goods ship.',
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _reason,
          maxLength: 300,
          decoration: const InputDecoration(hintText: 'Reason (optional)'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Keep deal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.error),
        onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
        child: const Text('Cancel deal'),
      ),
    ],
  );
}

// ------------------------------------------------------------------ review

/// After delivery the buyer rates the supplier (one review per deal); the
/// supplier sees what they were given.
class _ReviewCard extends ConsumerStatefulWidget {
  const _ReviewCard({required this.deal, required this.uid});

  final Deal deal;
  final String uid;

  @override
  ConsumerState<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends ConsumerState<_ReviewCard> {
  int _stars = 0;
  final _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final profile = ref.read(currentProfileProvider);
    if (_stars == 0 || profile == null) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(reviewRepositoryProvider)
          .submit(
            Review(
              dealId: widget.deal.id,
              supplierId: widget.deal.supplierId,
              buyerId: widget.uid,
              buyerName: profile.displayName,
              rating: _stars,
              comment: _comment.text,
              dealTitle: widget.deal.title,
              createdAt: DateTime.now(),
            ),
          );
      if (mounted) showAppSnackBar(context, 'Thanks for your review!');
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deal = widget.deal;
    final buyer = deal.sideOf(widget.uid) == DealSide.buyer;
    final review = ref.watch(dealReviewProvider(deal.id)).value;
    final textTheme = Theme.of(context).textTheme;

    final Widget body;
    if (review != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StarRating(rating: review.rating.toDouble(), size: 22),
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('“${review.comment}”', style: textTheme.bodyMedium),
          ],
          const SizedBox(height: 4),
          Text(
            buyer ? 'Your review' : 'From ${review.buyerName}',
            style: textTheme.bodySmall,
          ),
        ],
      );
    } else if (!buyer) {
      body = Text(
        '${deal.buyerName} can rate this deal. Reviews show on your company '
        'page and help new buyers trust you.',
        style: textTheme.bodySmall,
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How was trading with ${deal.supplierName}?',
            style: textTheme.titleSmall,
          ),
          StarInput(
            value: _stars,
            onChanged: (v) => setState(() => _stars = v),
          ),
          AnimatedSize(
            duration: Motion.medium,
            child: _stars == 0
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        StarInput.labels[_stars - 1],
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.orange,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextField(
                        controller: _comment,
                        maxLines: 3,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          hintText:
                              'Quality, communication, delivery… (optional)',
                        ),
                      ),
                      AppButton(
                        label: _sending ? 'Sending…' : 'Submit Review',
                        icon: Icons.rate_review_outlined,
                        onPressed: _sending ? null : _submit,
                      ),
                    ],
                  ),
          ),
        ],
      );
    }
    return _Card(title: 'Review', child: body);
  }
}
