import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/ai_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/conversation.dart';
import '../../../models/deal.dart';
import '../../account/providers/account_providers.dart';
import '../../account/providers/plan_providers.dart';
import '../../account/widgets/plan_limit_screen.dart';
import '../../ai/ai_widgets.dart';
import '../../deals/deal_providers.dart';
import '../../deals/widgets/deal_widgets.dart';
import '../widgets/chat_widgets.dart';

/// Ready-made openers for common trade questions.
const buyerQuickReplies = [
  'What is your best price?',
  'What is your minimum order quantity?',
  'Can you send samples?',
  'What are your payment terms?',
  'What is the lead time?',
];

const supplierQuickReplies = [
  'Thanks for your enquiry!',
  'What quantity do you need?',
  'Which port should we ship to?',
  'I\'ll send a quotation shortly.',
  'Would you like samples first?',
];

/// Messages from the same sender this close together are grouped.
const _groupGap = Duration(minutes: 5);

/// A private conversation between two members.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
    this.name,
    this.embedded = false,
  });

  /// Shown inside the Messages two-pane layout (no back button).
  final bool embedded;

  final String conversationId;

  /// Other person's display name, when known by the opener.
  final String? name;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  bool _sending = false;
  bool _uploading = false;
  bool _showJump = false;
  String? _lastMarkedId;
  DateTime? _lastTypingSent;
  Timer? _typingExpiry;

  /// Messages present when the chat opened (these don't animate in).
  Set<String>? _initialIds;

  // AI reply suggestions for the message with id [_suggestedFor].
  List<String>? _suggestions;
  String? _suggestedFor;
  bool _suggesting = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final show = _scroll.hasClients && _scroll.offset > 360;
      if (show != _showJump) setState(() => _showJump = show);
    });
  }

  @override
  void dispose() {
    _typingExpiry?.cancel();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Conversation? get _conversation => ref
      .read(conversationsProvider)
      .value
      ?.where((c) => c.id == widget.conversationId)
      .firstOrNull;

  String? _otherId(String me) {
    final ids = widget.conversationId.split('_');
    if (ids.length != 2 || !ids.contains(me)) return null;
    return ids.firstWhere((id) => id != me, orElse: () => me);
  }

  String _otherName(String me) =>
      _conversation?.otherName(me) ?? widget.name ?? 'U-TRADE member';

  ({ChatParty from, ChatParty to})? _parties() {
    final me = ref.read(currentUidProvider);
    final profile = ref.read(currentProfileProvider);
    if (me == null || profile == null) return null;
    final other = _otherId(me);
    if (other == null) return null;
    return (
      from: ChatParty(uid: me, name: profile.displayName),
      to: ChatParty(uid: other, name: _otherName(me)),
    );
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final parties = _parties();
    if (text.isEmpty || parties == null || _sending) return;
    if (_limitReached(parties.to.uid)) return;

    setState(() => _sending = true);
    try {
      await ref
          .read(tradeRepositoryProvider)
          .sendMessage(from: parties.from, to: parties.to, text: text);
      _input.clear();
      _lastTypingSent = null;
      _jumpToLatest();
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendPhoto() async {
    final parties = _parties();
    if (parties == null || _uploading) return;
    if (_limitReached(parties.to.uid)) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
    } catch (_) {
      if (mounted) showAppSnackBar(context, 'Couldn\'t open your photos.');
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      if (mounted) showAppSnackBar(context, 'Choose a photo under 5 MB.');
      return;
    }
    setState(() => _uploading = true);
    final repo = ref.read(tradeRepositoryProvider);
    try {
      final url = await repo.uploadChatImage(
        conversationId: widget.conversationId,
        uid: parties.from.uid,
        bytes: bytes,
        contentType: file.mimeType ?? 'image/jpeg',
      );
      final caption = _input.text.trim();
      await repo.sendMessage(
        from: parties.from,
        to: parties.to,
        text: caption.isEmpty ? 'Photo' : caption,
        kind: MessageKind.image,
        meta: {'url': url},
      );
      _input.clear();
      _jumpToLatest();
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Lets the other person see "typing…" (throttled to one write per 4s).
  void _onChanged(String text) {
    final me = ref.read(currentUidProvider);
    if (me == null || text.trim().isEmpty) return;
    final now = DateTime.now();
    if (_lastTypingSent != null &&
        now.difference(_lastTypingSent!) < const Duration(seconds: 4)) {
      return;
    }
    _lastTypingSent = now;
    ref
        .read(tradeRepositoryProvider)
        .setTyping(widget.conversationId, me)
        .catchError((_) {});
  }

  /// Shows the upgrade sheet if this would be one new seller too many.
  bool _limitReached(String otherUid) {
    final block = ref.read(newContactBlockProvider(otherUid));
    if (block == null) return false;
    unawaited(
      showPlanLimitSheet(
        context,
        title: 'Weekly seller limit reached',
        message: block,
      ),
    );
    return true;
  }

  void _insert(String text) {
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  void _jumpToLatest() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(0, duration: Motion.medium, curve: Motion.curve);
  }

  Future<void> _suggest(List<ChatMessage> items, ChatMessage last) async {
    final me = ref.read(currentUidProvider);
    if (me == null || _suggesting) return;
    setState(() => _suggesting = true);
    try {
      final result = await ref
          .read(aiRepositoryProvider)
          .suggestChatReplies(
            asSupplier: ref.read(currentProfileProvider)?.isSupplier ?? false,
            subject: _conversation?.subject,
            messages: [
              for (final m in items.skip(
                items.length > 12 ? items.length - 12 : 0,
              ))
                (mine: m.senderId == me, text: _plainText(m)),
            ],
          );
      if (!mounted) return;
      setState(() {
        _suggestions = result.value;
        _suggestedFor = last.id;
      });
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  static String _plainText(ChatMessage m) => switch (m.kind) {
    MessageKind.quote =>
      'Quotation — ${m.meta.entries.map((e) => '${e.key}: ${e.value}').join(', ')}. ${m.text}',
    MessageKind.inquiry => 'Enquiry: ${m.text}',
    MessageKind.image => '[sent a photo] ${m.text == 'Photo' ? '' : m.text}',
    MessageKind.deal => 'Deal update: ${m.text}',
    MessageKind.text => m.text,
  };

  // AI translation of individual messages (kept for this session).
  final _translations = <String, Translation>{};
  final _showOriginal = <String>{};
  final _translating = <String>{};

  Future<void> _translate(ChatMessage m) async {
    if (_translating.contains(m.id)) return;
    if (_translations.containsKey(m.id)) {
      setState(() => _showOriginal.remove(m.id));
      return;
    }
    setState(() => _translating.add(m.id));
    try {
      final result = await ref
          .read(aiRepositoryProvider)
          .translate(
            text: m.text,
            targetLanguage: preferredLanguage(
              View.of(context).platformDispatcher.locale.languageCode,
            ),
          );
      if (!mounted) return;
      setState(() => _translations[m.id] = result.value);
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _translating.remove(m.id));
    }
  }

  late final _translator = _Translator(
    translations: _translations,
    original: _showOriginal,
    busy: _translating,
    translate: _translate,
    toggle: (id) => setState(() {
      if (!_showOriginal.remove(id)) _showOriginal.add(id);
    }),
  );

  /// Marks the thread read when a new message from the other side arrives.
  void _markRead(String me, List<ChatMessage> messages) {
    if (messages.isEmpty) return;
    final last = messages.last;
    if (last.id == _lastMarkedId) return;
    _lastMarkedId = last.id;
    ref
        .read(notificationRepositoryProvider)
        .markConversationRead(me, widget.conversationId)
        .catchError((_) {});
    if (_conversation?.isUnreadFor(me) ?? last.senderId != me) {
      ref
          .read(tradeRepositoryProvider)
          .markConversationRead(widget.conversationId, me)
          .catchError((_) {});
    }
  }

  /// Re-checks the typing indicator once the signal would have expired.
  bool _otherTyping(Conversation? c, String other) {
    final now = DateTime.now();
    final typing = c?.isTyping(other, now) ?? false;
    _typingExpiry?.cancel();
    if (typing) {
      _typingExpiry = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() {});
      });
    }
    return typing;
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUidProvider);
    ref.watch(conversationsProvider);
    final other = me == null ? null : _otherId(me);
    if (me == null || other == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyStateView(
          icon: Icons.lock_outline_rounded,
          title: 'Conversation unavailable',
          message: 'Sign in with the account that owns this conversation.',
        ),
      );
    }
    final messages = ref.watch(messagesProvider(widget.conversationId));
    final conversation = _conversation;
    final subject = conversation?.subject;
    final typing = _otherTyping(conversation, other);
    final isSupplier = ref.watch(
      currentProfileProvider.select((p) => p?.isSupplier ?? false),
    );
    final name = _otherName(me);
    final textTheme = Theme.of(context).textTheme;
    final contactBlock = ref.watch(newContactBlockProvider(other));
    final contactAllowance = ref.watch(contactAllowanceProvider);

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        titleSpacing: widget.embedded ? AppSpacing.md : 0,
        title: Row(
          children: [
            ChatAvatar(name: name, radius: 19),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  AnimatedSwitcher(
                    duration: Motion.fast,
                    child: typing
                        ? Text(
                            'typing…',
                            key: const ValueKey('typing'),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.verified,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : subject != null
                        ? Text(
                            subject,
                            key: const ValueKey('subject'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Column(
        children: [
          _DealBanner(conversationId: widget.conversationId, uid: me),
          Expanded(
            child: messages.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorStateView(
                message: e is TradeException
                    ? e.message
                    : 'Couldn\'t load messages.',
                onRetry: () =>
                    ref.invalidate(messagesProvider(widget.conversationId)),
              ),
              data: (items) {
                _initialIds ??= {for (final m in items) m.id};
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _markRead(me, items),
                );
                if (items.isEmpty) {
                  return _EmptyChat(
                    name: name,
                    starters: isSupplier
                        ? supplierQuickReplies
                        : buyerQuickReplies,
                    onPick: _insert,
                  );
                }
                return Stack(
                  children: [
                    _MessageList(
                      controller: _scroll,
                      items: items,
                      me: me,
                      other: other,
                      conversation: conversation,
                      typing: typing,
                      animateIn: (id) => !_initialIds!.contains(id),
                      translator: _translator,
                    ),
                    Positioned(
                      right: AppSpacing.md,
                      bottom: AppSpacing.md,
                      child: AnimatedScale(
                        scale: _showJump ? 1 : 0,
                        duration: Motion.fast,
                        curve: Motion.curve,
                        child: FloatingActionButton.small(
                          heroTag: null,
                          tooltip: 'Latest messages',
                          backgroundColor: AppColors.background,
                          foregroundColor: AppColors.primary,
                          onPressed: _jumpToLatest,
                          child: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Starting a chat with a new seller uses the plan's weekly
          // allowance; when it's used up, offer an upgrade instead.
          AnimatedSwitcher(
            duration: Motion.medium,
            child: contactBlock != null
                ? _ContactLimitCard(
                    key: const ValueKey('limit'),
                    message: contactBlock,
                  )
                : Column(
                    key: const ValueKey('composer'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (conversation == null &&
                          contactAllowance.limit != null &&
                          (ref.watch(isSellerProvider(other)).value ?? false))
                        _ContactAllowanceHint(allowance: contactAllowance),
                      _Composer(
                        input: _input,
                        focus: _focus,
                        sending: _sending,
                        uploading: _uploading,
                        onSend: _send,
                        onPhoto: _sendPhoto,
                        onChanged: _onChanged,
                        suggestions: _buildSuggestions(me, isSupplier),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Quick replies and AI suggestions above the input (only while empty).
  Widget _buildSuggestions(String me, bool isSupplier) {
    final items = ref.watch(messagesProvider(widget.conversationId)).value;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    final last = items.last;
    final theirTurn = last.senderId != me;
    final ai = _suggestedFor == last.id ? _suggestions : null;

    return ValueListenableBuilder(
      valueListenable: _input,
      builder: (context, value, _) {
        final show = value.text.trim().isEmpty;
        final chips = <Widget>[
          if (theirTurn && ai == null)
            _AiChip(busy: _suggesting, onTap: () => _suggest(items, last)),
          if (ai != null)
            for (final s in ai)
              _ReplyChip(label: s, ai: true, onTap: () => _insert(s))
          else
            for (final s
                in isSupplier ? supplierQuickReplies : buyerQuickReplies)
              _ReplyChip(label: s, onTap: () => _insert(s)),
        ];
        return AnimatedSize(
          duration: Motion.fast,
          curve: Motion.curve,
          alignment: Alignment.bottomCenter,
          child: show
              ? SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                      0,
                    ),
                    itemCount: chips.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppSpacing.xs),
                    itemBuilder: (_, i) => chips[i],
                  ),
                )
              : const SizedBox(width: double.infinity),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- messages

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.controller,
    required this.items,
    required this.me,
    required this.other,
    required this.conversation,
    required this.typing,
    required this.animateIn,
    required this.translator,
  });

  final ScrollController controller;
  final List<ChatMessage> items;
  final String me;
  final String other;
  final Conversation? conversation;
  final bool typing;
  final bool Function(String id) animateIn;
  final _Translator translator;

  @override
  Widget build(BuildContext context) {
    final extra = typing ? 1 : 0;
    // The last of my messages the other person has seen gets "Seen".
    final lastMine = items.lastWhere(
      (m) => m.senderId == me,
      orElse: () => items.first,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxBubble = (constraints.maxWidth * 0.78).clamp(220.0, 560.0);
        // Reversed list keeps the newest message pinned at the bottom.
        return ListView.builder(
          controller: controller,
          reverse: true,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          itemCount: items.length + extra,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<String>) return null;
            if (key.value == '_typing') return typing ? 0 : null;
            final i = items.indexWhere((m) => m.id == key.value);
            return i < 0 ? null : items.length - 1 - i + extra;
          },
          itemBuilder: (context, index) {
            if (typing && index == 0) {
              return const KeyedSubtree(
                key: ValueKey('_typing'),
                child: _TypingBubble(),
              );
            }
            final idx = items.length - 1 - (index - extra);
            final m = items[idx];
            final prev = idx > 0 ? items[idx - 1] : null;
            final next = idx < items.length - 1 ? items[idx + 1] : null;
            final newDay =
                prev == null ||
                !sameDay(prev.createdAt.toLocal(), m.createdAt.toLocal());
            final first =
                newDay ||
                prev.senderId != m.senderId ||
                m.createdAt.difference(prev.createdAt) > _groupGap;
            final last =
                next == null ||
                next.senderId != m.senderId ||
                next.createdAt.difference(m.createdAt) > _groupGap ||
                !sameDay(next.createdAt.toLocal(), m.createdAt.toLocal());
            final mine = m.senderId == me;
            final seen =
                mine && (conversation?.seenBy(other, m.createdAt) ?? false);

            Widget bubble = m.kind == MessageKind.deal
                ? _DealUpdateCard(message: m, mine: mine)
                : _Bubble(
                    message: m,
                    mine: mine,
                    first: first,
                    last: last,
                    seen: seen,
                    showSeenLabel: mine && seen && identical(m, lastMine),
                    maxWidth: maxBubble,
                    translator: translator,
                  );
            if (animateIn(m.id)) bubble = _PopIn(mine: mine, child: bubble);
            return KeyedSubtree(
              key: ValueKey(m.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (newDay) _DaySeparator(label: chatDayLabel(m.createdAt)),
                  bubble,
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// New messages slide and fade in from their side.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.mine, required this.child});

  final bool mine;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.medium,
      curve: Motion.curve,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset((mine ? 24 : -24) * (1 - t), 8 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: AppSpacing.xs),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: const BorderRadius.all(Radius.circular(18)),
        ),
        child: const TypingDots(),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.first,
    required this.last,
    required this.seen,
    required this.showSeenLabel,
    required this.maxWidth,
    required this.translator,
  });

  final ChatMessage message;
  final bool mine;

  /// First / last of a run of messages from the same sender.
  final bool first;
  final bool last;
  final bool seen;
  final bool showSeenLabel;
  final double maxWidth;
  final _Translator translator;

  bool get _translatable =>
      message.text.trim().isNotEmpty &&
      !(message.kind == MessageKind.image && message.text == 'Photo');

  Future<void> _showActions(BuildContext context) async {
    final text = message.kind == MessageKind.image && message.text == 'Photo'
        ? null
        : message.text;
    unawaited(HapticFeedback.selectionClick());
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (text != null)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy text'),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: text));
                  Navigator.pop(sheetContext);
                  showAppSnackBar(context, 'Copied');
                },
              ),
            if (_translatable)
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: const Text('Translate'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  translator.translate(message);
                },
              ),
            if (message.kind == MessageKind.image)
              ListTile(
                leading: const Icon(Icons.open_in_full_rounded),
                title: const Text('View photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openPhoto(context, message.meta['url'] ?? '');
                },
              ),
            ListTile(
              leading: const Icon(Icons.schedule_rounded),
              title: Text(
                'Sent ${chatDayLabel(message.createdAt)} at '
                '${clockTime(message.createdAt)}',
              ),
              subtitle: mine ? Text(seen ? 'Seen' : 'Delivered') : null,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final fg = mine ? Colors.white : AppColors.textPrimary;
    final structured =
        message.kind == MessageKind.quote ||
        message.kind == MessageKind.inquiry;
    final image = message.kind == MessageKind.image;
    final caption = !(image && message.text == 'Photo');
    final translation = translator.translations[message.id];
    final showingOriginal = translator.original.contains(message.id);
    final translating = translator.busy.contains(message.id);
    // Offer translation up front for incoming text that doesn't look like
    // English; anything else can be translated from the long-press menu.
    final offer =
        !mine &&
        _translatable &&
        translation == null &&
        looksForeign(message.text);
    const big = Radius.circular(18);
    const small = Radius.circular(5);

    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          clockTime(message.createdAt),
          style: textTheme.labelSmall?.copyWith(
            color: fg.withValues(alpha: 0.7),
            fontSize: 10.5,
          ),
        ),
        if (mine) ...[
          const SizedBox(width: 3),
          Icon(
            seen ? Icons.done_all_rounded : Icons.done_rounded,
            size: 14,
            semanticLabel: seen ? 'Seen' : 'Delivered',
            color: seen ? const Color(0xFFA5F3FC) : Colors.white70,
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.only(top: first ? AppSpacing.xs : 2),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Material(
              color: mine ? AppColors.primary : AppColors.background,
              elevation: mine ? 0 : 0.5,
              shadowColor: Colors.black26,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: !mine && !first ? small : big,
                  topRight: mine && !first ? small : big,
                  bottomLeft: !mine && !last ? small : (mine ? big : small),
                  bottomRight: mine && !last ? small : (mine ? small : big),
                ),
              ),
              child: InkWell(
                onLongPress: () => _showActions(context),
                onTap: image
                    ? () => _openPhoto(context, message.meta['url'] ?? '')
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (image) _Photo(url: message.meta['url'] ?? ''),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (structured) ...[
                            _KindHeader(kind: message.kind, mine: mine),
                            const SizedBox(height: AppSpacing.xxs),
                            for (final e in message.meta.entries)
                              if (e.value.isNotEmpty)
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${e.key}: ',
                                        style: TextStyle(
                                          color: fg.withValues(alpha: 0.8),
                                        ),
                                      ),
                                      TextSpan(
                                        text: e.value,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: fg,
                                  ),
                                ),
                            const SizedBox(height: AppSpacing.xxs),
                          ],
                          // Time sits at the end of the last line.
                          Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.end,
                            spacing: AppSpacing.xs,
                            children: [
                              if (caption)
                                AnimatedSize(
                                  duration: Motion.fast,
                                  alignment: Alignment.topLeft,
                                  child: Text(
                                    translation != null && !showingOriginal
                                        ? translation.text
                                        : message.text,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: fg,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: meta,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (translating || translation != null || offer)
            _TranslateLink(
              translating: translating,
              translation: translation,
              showingOriginal: showingOriginal,
              onTranslate: () => translator.translate(message),
              onToggle: () => translator.toggle(message.id),
            ),
          if (showSeenLabel)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 4),
              child: Text(
                'Seen',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KindHeader extends StatelessWidget {
  const _KindHeader({required this.kind, required this.mine});

  final MessageKind kind;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final quote = kind == MessageKind.quote;
    final color = mine ? Colors.white : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: mine
            ? Colors.white.withValues(alpha: 0.16)
            : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            quote ? Icons.request_quote_outlined : Icons.help_outline_rounded,
            size: 14,
            color: color,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            quote ? 'QUOTATION' : 'ENQUIRY',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Hero(
        tag: url,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : ColoredBox(
                  color: AppColors.skeleton,
                  child: const Center(child: CircularProgressIndicator()),
                ),
          errorBuilder: (_, _, _) => ColoredBox(
            color: AppColors.skeleton,
            child: Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void _openPhoto(BuildContext context, String url) {
  if (url.isEmpty) return;
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black87,
      barrierDismissible: true,
      pageBuilder: (context, _, _) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Hero(tag: url, child: Image.network(url)),
          ),
        ),
      ),
      transitionsBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

// ---------------------------------------------------------------- composer

class _Composer extends StatelessWidget {
  const _Composer({
    required this.input,
    required this.focus,
    required this.sending,
    required this.uploading,
    required this.onSend,
    required this.onPhoto,
    required this.onChanged,
    required this.suggestions,
  });

  final TextEditingController input;
  final FocusNode focus;
  final bool sending;
  final bool uploading;
  final VoidCallback onSend;
  final VoidCallback onPhoto;
  final ValueChanged<String> onChanged;
  final Widget suggestions;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(height: 1),
            suggestions,
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxs,
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Send a photo',
                    onPressed: uploading ? null : onPhoto,
                    icon: uploading
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.add_photo_alternate_outlined,
                            color: AppColors.textSecondary,
                          ),
                  ),
                  Expanded(
                    child: CallbackShortcuts(
                      // Enter sends on desktop/web; Shift+Enter adds a line.
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.enter): onSend,
                      },
                      child: TextField(
                        controller: input,
                        focusNode: focus,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 4000,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: onChanged,
                        decoration: InputDecoration(
                          hintText: 'Write a message…',
                          counterText: '',
                          filled: true,
                          fillColor: AppColors.backgroundLight,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide(
                              color: AppColors.primary,
                              width: 1.4,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => onSend(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  ValueListenableBuilder(
                    valueListenable: input,
                    builder: (context, value, _) {
                      final ready = value.text.trim().isNotEmpty;
                      return AnimatedScale(
                        scale: ready || sending ? 1 : 0.88,
                        duration: Motion.fast,
                        curve: Motion.curve,
                        child: IconButton.filled(
                          tooltip: 'Send',
                          style: IconButton.styleFrom(
                            backgroundColor: ready
                                ? AppColors.primary
                                : AppColors.border,
                            foregroundColor: ready
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                          onPressed: sending ? null : onSend,
                          icon: sending
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      );
                    },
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

class _ReplyChip extends StatelessWidget {
  const _ReplyChip({required this.label, required this.onTap, this.ai = false});

  final String label;
  final VoidCallback onTap;
  final bool ai;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Material(
        color: ai ? const Color(0xFFF1EDFF) : AppColors.primarySoft,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (ai) ...[
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 14,
                    color: Color(0xFF6D4AFF),
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: ai ? const Color(0xFF4C2FD6) : AppColors.primary,
                      fontWeight: FontWeight.w600,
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

class _AiChip extends StatelessWidget {
  const _AiChip({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        gradient: aiGradient,
        shape: const StadiumBorder(),
      ),
      child: Material(
        color: Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                busy
                    ? const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                const SizedBox(width: 6),
                Text(
                  busy ? 'Thinking…' : 'Suggest replies',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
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

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({
    required this.name,
    required this.starters,
    required this.onPick,
  });

  final String name;
  final List<String> starters;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: FadeSlideIn(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChatAvatar(name: name, radius: 36),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Say hello',
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Start your conversation with $name. Messages are private '
                  'between the two of you.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final s in starters)
                      _ReplyChip(label: s, onTap: () => onPick(s)),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Keep payments and contracts on U-TRADE for protection.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- translation

/// Per-message translations held by the chat screen.
class _Translator {
  const _Translator({
    required this.translations,
    required this.original,
    required this.busy,
    required this.translate,
    required this.toggle,
  });

  final Map<String, Translation> translations;

  /// Messages switched back to their original text.
  final Set<String> original;
  final Set<String> busy;
  final void Function(ChatMessage) translate;
  final void Function(String id) toggle;
}

class _TranslateLink extends StatelessWidget {
  const _TranslateLink({
    required this.translating,
    required this.translation,
    required this.showingOriginal,
    required this.onTranslate,
    required this.onToggle,
  });

  final bool translating;
  final Translation? translation;
  final bool showingOriginal;
  final VoidCallback onTranslate;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: AppColors.primary,
      fontWeight: FontWeight.w700,
    );
    final t = translation;
    final String label;
    final VoidCallback? onTap;
    if (translating) {
      label = 'Translating…';
      onTap = null;
    } else if (t == null) {
      label = 'Translate';
      onTap = onTranslate;
    } else {
      final from = t.sourceLanguage.isEmpty ? '' : ' from ${t.sourceLanguage}';
      label = showingOriginal
          ? 'Show translation'
          : 'Translated$from · Show original';
      onTap = onToggle;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.translate_rounded, size: 13, color: style?.color),
              const SizedBox(width: 4),
              Text(label, style: style),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ deals

/// A deal-room update shown as a centred card in the chat.
class _DealUpdateCard extends StatelessWidget {
  const _DealUpdateCard({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dealId = message.meta['deal_id'];
    final completed = message.text.contains('Deal completed');
    final cancelled = message.meta['Stage'] == 'Cancelled';
    final color = completed
        ? AppColors.verified
        : cancelled
        ? AppColors.error
        : AppColors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: BorderSide(color: color.withValues(alpha: 0.35)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: dealId == null
                  ? null
                  : () => context.push(AppRoutes.deal(dealId)),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        completed
                            ? Icons.celebration_rounded
                            : cancelled
                            ? Icons.block_rounded
                            : message.meta.containsKey('Document')
                            ? Icons.description_outlined
                            : Icons.handshake_outlined,
                        size: 18,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DEAL UPDATE · ${clockTime(message.createdAt)}',
                            style: textTheme.labelSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            message.text,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if ((message.meta['Deal'] ?? '').isNotEmpty)
                            Text(
                              message.meta['Deal']!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (dealId != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pinned under the chat header while the two members have a deal: shows
/// its progress and whose turn it is, and opens the deal room.
class _DealBanner extends ConsumerWidget {
  const _DealBanner({required this.conversationId, required this.uid});

  final String conversationId;
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deals = ref.watch(conversationDealsProvider(conversationId));
    if (deals.isEmpty) return const SizedBox.shrink();
    // The deal needing attention: my turn, then any active, then latest.
    final deal =
        deals.where((d) => d.isTurnOf(uid)).firstOrNull ??
        deals.where((d) => d.isActive).firstOrNull ??
        deals.first;
    final textTheme = Theme.of(context).textTheme;
    final next = deal.nextStage;
    final yourTurn = deal.isTurnOf(uid);
    return FadeSlideIn(
      offset: 8,
      child: Material(
        color: yourTurn ? AppColors.orangeSoft : AppColors.primarySoft,
        child: InkWell(
          onTap: () => context.push(AppRoutes.deal(deal.id)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.handshake_outlined,
                  size: 20,
                  color: yourTurn ? AppColors.orange : AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          'Deal: ${deal.title}',
                          if (deals.length > 1) '+${deals.length - 1} more',
                        ].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 180,
                        child: DealStepsBar(deal: deal, height: 4),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        switch (deal.status) {
                          DealStatus.completed => 'Completed',
                          DealStatus.cancelled => 'Cancelled',
                          DealStatus.active =>
                            yourTurn
                                ? 'Your turn: ${next!.action}'
                                : 'Waiting: ${next!.label}',
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: yourTurn
                              ? AppColors.navy
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  'Open',
                  style: textTheme.labelLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ plan limits

/// "1 of 2 new seller contacts left this week" above the composer.
class _ContactAllowanceHint extends StatelessWidget {
  const _ContactAllowanceHint({required this.allowance});

  final Allowance allowance;

  @override
  Widget build(BuildContext context) {
    final left = allowance.remaining ?? 0;
    return Container(
      width: double.infinity,
      color: AppColors.primarySoft,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 6,
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'New seller: $left of ${allowance.limit} new contacts left this '
              'week. Replies are unlimited.',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactLimitCard extends StatelessWidget {
  const _ContactLimitCard({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.orangeSoft,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: AppColors.orange,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodySmall?.copyWith(color: AppColors.navy),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: () => context.push(AppRoutes.plans),
                child: const Text('Upgrade'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
