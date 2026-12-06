import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/conversation.dart';
import '../../account/account_guard.dart';
import '../../account/providers/account_providers.dart';
import '../widgets/chat_widgets.dart';
import 'chat_screen.dart';

/// Conversations. On wide windows, the list and the open chat sit side by
/// side; on phones, tapping a conversation opens it full screen.
class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  ({String id, String name})? _open;

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const PageTitle(
            title: 'Messages',
            subtitle: 'Private chats with buyers and suppliers',
          ),
        ),
        body: const SignInPrompt(
          icon: Icons.forum_outlined,
          title: 'Your business conversations',
          message:
              'Sign in to message suppliers and buyers, and to receive '
              'enquiries and quotations.',
          returnTo: AppRoutes.messages,
        ),
      );
    }
    final twoPane = context.windowWidth >= 900;
    final list = _ConversationList(
      uid: uid,
      selectedId: twoPane ? _open?.id : null,
      onOpen: twoPane
          ? (id, name) => setState(() => _open = (id: id, name: name))
          : null,
    );
    if (!twoPane) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const PageTitle(
            title: 'Messages',
            subtitle: 'Private chats with buyers and suppliers',
          ),
        ),
        body: list,
      );
    }
    final open = _open;
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 360,
            child: Scaffold(
              appBar: AppBar(
                toolbarHeight: 68,
                title: const PageTitle(
                  title: 'Messages',
                  subtitle: 'Private chats with buyers and suppliers',
                ),
              ),
              body: list,
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.medium,
              child: open == null
                  ? const EmptyStateView(
                      key: ValueKey('none'),
                      icon: Icons.forum_outlined,
                      title: 'Select a conversation',
                      message:
                          'Choose a conversation on the left to read and '
                          'reply.',
                    )
                  : ChatScreen(
                      key: ValueKey(open.id),
                      conversationId: open.id,
                      name: open.name,
                      embedded: true,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationList extends ConsumerStatefulWidget {
  const _ConversationList({required this.uid, this.selectedId, this.onOpen});

  final String uid;
  final String? selectedId;

  /// Opens in place (two-pane); `null` pushes the chat screen.
  final void Function(String id, String name)? onOpen;

  @override
  ConsumerState<_ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends ConsumerState<_ConversationList> {
  final _search = TextEditingController();
  String _query = '';
  bool _unreadOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static TextStyle _chipLabel(bool selected) => TextStyle(
    color: selected ? Colors.white : AppColors.textPrimary,
    fontWeight: FontWeight.w600,
  );

  bool _matches(Conversation c) {
    if (_unreadOnly && !c.isUnreadFor(widget.uid)) return false;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      c.otherName(widget.uid),
      c.subject ?? '',
      c.lastMessage,
    ].any((s) => s.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final uid = widget.uid;
    final conversations = ref.watch(conversationsProvider);
    final isSupplier = ref.watch(
      currentProfileProvider.select((p) => p?.isSupplier ?? false),
    );
    return conversations.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorStateView(
        message: e is TradeException ? e.message : 'Couldn\'t load messages.',
        onRetry: () => ref.invalidate(conversationsProvider),
      ),
      data: (all) {
        if (all.isEmpty) {
          return EmptyStateView(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'No conversations yet',
            message: isSupplier
                ? 'Enquiries from buyers and your quotations will appear '
                      'here.'
                : 'Tap "Request a Quote" on a product to start a '
                      'conversation with its supplier.',
          );
        }
        final unread = all.where((c) => c.isUnreadFor(uid)).length;
        final items = all.where(_matches).toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search conversations',
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.backgroundLight,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: !_unreadOnly,
                        labelStyle: _chipLabel(!_unreadOnly),
                        onSelected: (_) => setState(() => _unreadOnly = false),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      ChoiceChip(
                        label: Text(
                          unread == 0 ? 'Unread' : 'Unread ($unread)',
                        ),
                        selected: _unreadOnly,
                        labelStyle: _chipLabel(_unreadOnly),
                        onSelected: (_) => setState(() => _unreadOnly = true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? EmptyStateView(
                      icon: _unreadOnly
                          ? Icons.mark_chat_read_outlined
                          : Icons.search_off_rounded,
                      title: _unreadOnly && _query.isEmpty
                          ? 'You\'re all caught up'
                          : 'No matching conversations',
                      message: _unreadOnly && _query.isEmpty
                          ? 'There are no unread messages.'
                          : 'Try a different name or product.',
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(indent: 76),
                      itemBuilder: (context, i) => FadeSlideIn(
                        index: i,
                        child: _ConversationTile(
                          conversation: items[i],
                          uid: uid,
                          selected: items[i].id == widget.selectedId,
                          onOpen: widget.onOpen,
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.uid,
    this.selected = false,
    this.onOpen,
  });

  final bool selected;
  final void Function(String id, String name)? onOpen;
  final Conversation conversation;
  final String uid;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = conversation.otherName(uid);
    final unread = conversation.isUnreadFor(uid);
    final other = conversation.otherId(uid);
    final typing = conversation.isTyping(other, DateTime.now());
    final mineLast = conversation.lastSenderId == uid;
    final seen = mineLast && conversation.seenBy(other, conversation.updatedAt);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xxs,
      ),
      selected: selected,
      selectedTileColor: AppColors.primarySoft,
      onTap: () => onOpen != null
          ? onOpen!(conversation.id, name)
          : context.push(AppRoutes.chat(conversation.id, name: name)),
      leading: ChatAvatar(name: name),
      title: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          Text(
            _when(conversation.updatedAt),
            style: textTheme.bodySmall?.copyWith(
              color: unread ? AppColors.primary : null,
            ),
          ),
        ],
      ),
      subtitle: Row(
        children: [
          if (mineLast && !typing)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                seen ? Icons.done_all_rounded : Icons.done_rounded,
                size: 15,
                color: seen ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
          Expanded(
            child: typing
                ? Text(
                    'typing…',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.verified,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : Text(
                    [
                      if (conversation.subject != null) conversation.subject!,
                      conversation.lastMessage,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: unread ? AppColors.textPrimary : null,
                    ),
                  ),
          ),
          if (unread)
            Container(
              margin: const EdgeInsets.only(left: AppSpacing.xs),
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }

  static String _when(DateTime t) {
    final now = DateTime.now();
    final local = t.toLocal();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:'
          '${local.minute.toString().padLeft(2, '0')}';
    }
    return Formatters.date(local);
  }
}
