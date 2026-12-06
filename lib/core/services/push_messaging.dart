import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/firebase_provider.dart';

/// Public Web Push (VAPID) key from Firebase console → Project settings →
/// Cloud Messaging → Web Push certificates. Public by design; the private
/// half never leaves Firebase. Push on web is off if this is empty.
const String webPushVapidKey =
    'BB8tIt8F3T2Uvo6XNthAJJ1yBTne85jZ2AIssp39o1BmsxW5JNz93g9IBbrYEM5_3o9xVKWfXGk7kr-W8mP_d5s';

/// A push notification, reduced to what the app routes on.
@immutable
class PushMessage {
  const PushMessage({
    required this.title,
    required this.body,
    this.conversationId,
    this.senderName,
    this.notificationId,
    this.link,
  });

  final String title;
  final String body;
  final String? conversationId;
  final String? senderName;
  final String? notificationId;

  /// In-app route to open (e.g. /verify), for notifications that aren't
  /// about a conversation.
  final String? link;
}

/// Platform push messaging, behind an interface so tests can fake it.
abstract interface class PushMessaging {
  /// Asks for permission (Android 13+, iOS, web). Returns whether granted.
  Future<bool> requestPermission();

  /// Registers with FCM; the token (and later refreshes) arrive on
  /// [onRegistered]. Does nothing where push isn't available.
  Future<void> register();
  Stream<String> get onRegistered;

  /// Messages received while the app is open.
  Stream<PushMessage> get onForegroundMessage;

  /// Notifications the user tapped while the app was in the background.
  Stream<PushMessage> get onOpened;

  /// The notification that launched the app from a terminated state.
  Future<PushMessage?> initialMessage();

  Future<void> unregister();
  String get platform;
}

class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging() : _fm = FirebaseMessaging.instance;

  final FirebaseMessaging _fm;

  static PushMessage _map(RemoteMessage m) => PushMessage(
    title: m.notification?.title ?? 'U-TRADE',
    body: m.notification?.body ?? '',
    conversationId: m.data['conversation_id'] as String?,
    senderName: m.data['sender_name'] as String?,
    notificationId: m.data['notification_id'] as String?,
    link: m.data['link'] as String?,
  );

  bool get _supported => !kIsWeb || webPushVapidKey.isNotEmpty;

  @override
  String get platform => kIsWeb
      ? 'web'
      : defaultTargetPlatform == TargetPlatform.iOS
      ? 'ios'
      : 'android';

  /// Some browsers (and Flutter's debug Chrome profile) lack the Push API.
  Future<bool> _browserSupported() async => !kIsWeb || await _fm.isSupported();

  @override
  Future<bool> requestPermission() async {
    if (!_supported || !await _browserSupported()) return false;
    final settings = await _fm.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<void> register() async {
    if (!_supported || !await _browserSupported()) return;
    await _fm.register(vapidKey: kIsWeb ? webPushVapidKey : null);
  }

  @override
  Stream<String> get onRegistered =>
      _supported ? _fm.onRegistered : const Stream.empty();

  @override
  Stream<PushMessage> get onForegroundMessage =>
      FirebaseMessaging.onMessage.map(_map);

  @override
  Stream<PushMessage> get onOpened =>
      FirebaseMessaging.onMessageOpenedApp.map(_map);

  @override
  Future<PushMessage?> initialMessage() async {
    if (kIsWeb) return null;
    final m = await _fm.getInitialMessage();
    return m == null ? null : _map(m);
  }

  @override
  Future<void> unregister() async {
    if (_supported) await _fm.unregister();
  }
}

/// No push (tests, unconfigured builds).
class NoPushMessaging implements PushMessaging {
  const NoPushMessaging();

  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> register() async {}
  @override
  Stream<String> get onRegistered => const Stream.empty();
  @override
  Stream<PushMessage> get onForegroundMessage => const Stream.empty();
  @override
  Stream<PushMessage> get onOpened => const Stream.empty();
  @override
  Future<PushMessage?> initialMessage() async => null;
  @override
  Future<void> unregister() async {}
  @override
  String get platform => 'android';
}

final pushMessagingProvider = Provider<PushMessaging>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirebasePushMessaging()
      : const NoPushMessaging();
});
