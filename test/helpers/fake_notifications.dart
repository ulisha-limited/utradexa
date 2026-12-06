import 'dart:async';

import 'package:utrade/core/services/push_messaging.dart';
import 'package:utrade/data/repositories/notification_repository.dart';
import 'package:utrade/models/app_notification.dart';

import 'fake_trade_repository.dart';

/// In-memory notifications sharing [FakeTradeRepository]'s change stream.
class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository(this.store);

  final FakeTradeRepository store;
  final notifications = <String, List<AppNotification>>{};
  final devices = <String, Map<String, String>>{};
  final pushDisabled = <String>{};
  final emailDisabled = <String>{};

  /// Simulates the Cloud Function delivering a notification.
  void deliver(String uid, AppNotification n) {
    (notifications[uid] ??= []).insert(0, n);
    store.notifyChanged();
  }

  void _update(String uid, bool Function(AppNotification) test) {
    final list = notifications[uid];
    if (list == null) return;
    notifications[uid] = [
      for (final n in list)
        test(n)
            ? AppNotification(
                id: n.id,
                type: n.type,
                title: n.title,
                body: n.body,
                createdAt: n.createdAt,
                conversationId: n.conversationId,
                senderName: n.senderName,
                read: true,
              )
            : n,
    ];
    store.notifyChanged();
  }

  @override
  Stream<List<AppNotification>> watchNotifications(String uid) =>
      store.watch(() => List.of(notifications[uid] ?? const []));
  @override
  Future<void> markRead(String uid, String id) async =>
      _update(uid, (n) => n.id == id);
  @override
  Future<void> markAllRead(String uid) async => _update(uid, (_) => true);
  @override
  Future<void> markConversationRead(String uid, String cid) async =>
      _update(uid, (n) => n.conversationId == cid);
  @override
  Future<void> delete(String uid, String id) async {
    notifications[uid]?.removeWhere((n) => n.id == id);
    store.notifyChanged();
  }

  @override
  Future<void> registerDevice(
    String uid, {
    required String token,
    required String platform,
  }) async => (devices[uid] ??= {})[token] = platform;
  @override
  Future<void> unregisterDevice(String uid, String token) async =>
      devices[uid]?.remove(token);
  @override
  Stream<bool> watchMessagePushEnabled(String uid) =>
      store.watch(() => !pushDisabled.contains(uid));
  @override
  Future<void> setMessagePushEnabled(String uid, bool enabled) async {
    enabled ? pushDisabled.remove(uid) : pushDisabled.add(uid);
    store.notifyChanged();
  }

  @override
  Stream<bool> watchMessageEmailEnabled(String uid) =>
      store.watch(() => !emailDisabled.contains(uid));

  @override
  Future<void> setMessageEmailEnabled(String uid, bool enabled) async {
    enabled ? emailDisabled.remove(uid) : emailDisabled.add(uid);
    store.notifyChanged();
  }
}

/// Push messaging that grants permission and returns a fixed token; tests
/// can inject foreground messages and taps.
class FakePushMessaging implements PushMessaging {
  FakePushMessaging({this.token = 'test-token', this.granted = true});

  final String token;
  final bool granted;
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();

  @override
  Future<bool> requestPermission() async => granted;
  final _registered = StreamController<String>.broadcast();

  @override
  Future<void> register() async => _registered.add(token);
  @override
  Stream<String> get onRegistered => _registered.stream;
  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;
  @override
  Stream<PushMessage> get onOpened => opened.stream;
  @override
  Future<PushMessage?> initialMessage() async => null;
  @override
  Future<void> unregister() async {}
  @override
  String get platform => 'android';
}
