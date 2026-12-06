import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/section_header.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/app_notification.dart';
import '../../account/account_guard.dart';
import '../../account/providers/account_providers.dart';
import '../providers/notification_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final unread = ref.watch(unreadNotificationsProvider);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        title: const PageTitle(
          title: 'Notifications',
          subtitle: 'Messages, quotations and account updates',
        ),
        actions: [
          if (uid != null && unread > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationRepositoryProvider).markAllRead(uid),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: uid == null
          ? const SignInPrompt(
              icon: Icons.notifications_none_rounded,
              title: 'Stay on top of your trade',
              message:
                  'Sign in to get notified about new messages, enquiries and '
                  'quotations.',
              returnTo: AppRoutes.notifications,
            )
          : _NotificationList(uid: uid),
    );
  }
}

class _NotificationList extends ConsumerWidget {
  const _NotificationList({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider);
    final pushOn = ref.watch(messagePushEnabledProvider).value ?? true;
    final emailOn = ref.watch(messageEmailEnabledProvider).value ?? true;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: Text('Message alerts', style: textTheme.titleSmall),
          subtitle: Text(
            'Push notifications for new messages, enquiries and quotations '
            'on this account\'s devices.',
            style: textTheme.bodySmall,
          ),
          value: pushOn,
          onChanged: (v) async {
            try {
              await ref
                  .read(notificationRepositoryProvider)
                  .setMessagePushEnabled(uid, v);
            } on TradeException catch (e) {
              if (context.mounted) showAppSnackBar(context, e.message);
            }
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.mail_outline_rounded),
          title: Text('Email alerts', style: textTheme.titleSmall),
          subtitle: Text(
            'An email when someone messages you (at most one every 30 '
            'minutes per conversation).',
            style: textTheme.bodySmall,
          ),
          value: emailOn,
          onChanged: (v) async {
            final uid = ref.read(currentUidProvider);
            if (uid == null) return;
            try {
              await ref
                  .read(notificationRepositoryProvider)
                  .setMessageEmailEnabled(uid, v);
            } on TradeException catch (e) {
              if (context.mounted) showAppSnackBar(context, e.message);
            }
          },
        ),
        const Divider(),
        ...items.when(
          loading: () => const [
            Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (e, _) => [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                e is TradeException ? e.message : 'Couldn\'t load.',
                textAlign: TextAlign.center,
              ),
            ),
          ],
          data: (list) => list.isEmpty
              ? const [
                  Padding(
                    padding: EdgeInsets.only(top: AppSpacing.xl),
                    child: EmptyStateView(
                      icon: Icons.notifications_none_rounded,
                      title: 'No notifications yet',
                      message:
                          'New messages, enquiries and quotations will '
                          'appear here.',
                    ),
                  ),
                ]
              : [
                  for (final n in list)
                    _NotificationTile(notification: n, uid: uid),
                ],
        ),
      ],
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.notification, required this.uid});

  final AppNotification notification;
  final String uid;

  IconData get _icon => switch (notification.type) {
    'inquiry' => Icons.help_outline_rounded,
    'quote' => Icons.request_quote_outlined,
    _ => Icons.chat_bubble_outline_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = notification;
    final textTheme = Theme.of(context).textTheme;
    final repo = ref.read(notificationRepositoryProvider);

    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.errorSoft,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppSpacing.lg),
        child: Icon(Icons.delete_outline_rounded, color: AppColors.error),
      ),
      onDismissed: (_) => repo.delete(uid, n.id),
      child: ListTile(
        tileColor: n.read ? null : AppColors.primarySoft.withValues(alpha: 0.5),
        leading: CircleAvatar(
          backgroundColor: AppColors.primarySoft,
          child: Icon(_icon, color: AppColors.primary, size: 20),
        ),
        title: Text(
          n.title,
          style: textTheme.titleSmall?.copyWith(
            fontWeight: n.read ? FontWeight.w600 : FontWeight.w800,
          ),
        ),
        subtitle: Text(
          '${n.body}\n${Formatters.date(n.createdAt)}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodySmall,
        ),
        isThreeLine: true,
        trailing: n.read
            ? null
            : Icon(Icons.circle, size: 10, color: AppColors.primary),
        onTap: () {
          if (!n.read) repo.markRead(uid, n.id);
          final cid = n.conversationId;
          if (cid != null) {
            context.push(AppRoutes.chat(cid, name: n.senderName));
          } else if (n.link != null && n.link!.startsWith('/')) {
            context.push(n.link!);
          }
        },
      ),
    );
  }
}
