import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/services/push_messaging.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../models/app_notification.dart';
import '../../account/providers/account_providers.dart';

/// Lets non-widget code (push handling) show snackbars.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

final notificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(notificationRepositoryProvider).watchNotifications(uid);
});

final unreadNotificationsProvider = Provider<int>((ref) {
  final items = ref.watch(notificationsProvider).value ?? const [];
  return items.where((n) => !n.read).length;
});

final messageEmailEnabledProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(true);
  return ref
      .watch(notificationRepositoryProvider)
      .watchMessageEmailEnabled(uid);
});

final messagePushEnabledProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(true);
  return ref.watch(notificationRepositoryProvider).watchMessagePushEnabled(uid);
});

/// Wires platform push into the app. Created once by [UTradeApp].
final pushCoordinatorProvider = Provider<PushCoordinator>((ref) {
  final coordinator = PushCoordinator(ref);
  ref.onDispose(coordinator.dispose);
  coordinator.start();
  return coordinator;
});

class PushCoordinator {
  PushCoordinator(this._ref);

  final Ref _ref;
  final _subs = <StreamSubscription<Object?>>[];
  String? _uid;
  String? _token;

  PushMessaging get _push => _ref.read(pushMessagingProvider);
  NotificationRepository get _repo => _ref.read(notificationRepositoryProvider);

  void start() {
    _ref.listen<String?>(
      currentUidProvider,
      (_, uid) => unawaited(_onUser(uid)),
      fireImmediately: true,
    );
    _subs
      ..add(_push.onRegistered.listen(_onToken))
      ..add(_push.onForegroundMessage.listen(_onForeground))
      ..add(_push.onOpened.listen(open));
    unawaited(
      _guard(() async {
        final initial = await _push.initialMessage();
        if (initial != null) open(initial);
      }),
    );
  }

  Future<void> _onUser(String? uid) async {
    _uid = uid;
    if (uid == null) return;
    await _guard(() async {
      if (!await _push.requestPermission()) return;
      // A token may already be known (e.g. after switching accounts).
      final known = _token;
      if (known != null) await _register(uid, known);
      await _push.register();
    });
  }

  Future<void> _onToken(String token) async {
    _token = token;
    final uid = _uid;
    if (uid != null) await _guard(() => _register(uid, token));
  }

  Future<void> _register(String uid, String token) async {
    _token = token;
    await _repo.registerDevice(uid, token: token, platform: _push.platform);
  }

  /// Stops this device receiving the current account's notifications.
  /// Must run while still signed in (the rules require it).
  Future<void> beforeSignOut() async {
    final uid = _uid;
    final token = _token;
    if (uid == null || token == null) return;
    await _guard(() => _repo.unregisterDevice(uid, token));
  }

  String? get _currentPath {
    try {
      return _ref
          .read(appRouterProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .path;
    } catch (_) {
      return null;
    }
  }

  void _onForeground(PushMessage m) {
    final cid = m.conversationId;
    // Already looking at this conversation: nothing to announce.
    if (cid != null && _currentPath == '/chat/$cid') return;
    rootMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(m.body.isEmpty ? m.title : '${m.title}: ${m.body}'),
          action: cid == null && m.link == null
              ? null
              : SnackBarAction(label: 'Open', onPressed: () => open(m)),
        ),
      );
  }

  /// Opens the conversation a notification is about.
  void open(PushMessage m) {
    final cid = m.conversationId;
    final link = m.link;
    if (cid == null) {
      if (link != null && link.startsWith('/')) {
        unawaited(_ref.read(appRouterProvider).push(link));
      }
      return;
    }
    final uid = _uid;
    if (uid != null && m.notificationId != null) {
      unawaited(_guard(() => _repo.markRead(uid, m.notificationId!)));
    }
    unawaited(
      _ref
          .read(appRouterProvider)
          .push(AppRoutes.chat(cid, name: m.senderName)),
    );
  }

  static Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      // Push is best-effort: never let it break the app.
      debugPrint('Push notifications: $error');
    }
  }

  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
  }
}

/// Signs out after unregistering this device from push notifications.
Future<void> signOutMember(WidgetRef ref) async {
  await ref.read(pushCoordinatorProvider).beforeSignOut();
  await ref.read(authRepositoryProvider).signOut();
}
