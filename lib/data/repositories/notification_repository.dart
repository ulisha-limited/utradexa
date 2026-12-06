import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/app_notification.dart';
import 'trade_repository.dart';

/// In-app notifications, push device registration and notification
/// preferences for the signed-in member.
abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchNotifications(String uid);
  Future<void> markRead(String uid, String notificationId);
  Future<void> markAllRead(String uid);

  /// Marks every notification from [conversationId] read (on opening a chat).
  Future<void> markConversationRead(String uid, String conversationId);
  Future<void> delete(String uid, String notificationId);

  Future<void> registerDevice(
    String uid, {
    required String token,
    required String platform,
  });
  Future<void> unregisterDevice(String uid, String token);

  /// Push notifications for new messages (default on).
  Stream<bool> watchMessagePushEnabled(String uid);
  Future<void> setMessagePushEnabled(String uid, bool enabled);

  /// Email alerts for new messages (default on; sent at most every 30
  /// minutes per conversation, when U-TRADE email is configured).
  Stream<bool> watchMessageEmailEnabled(String uid);
  Future<void> setMessageEmailEnabled(String uid, bool enabled);
}

class FirestoreNotificationRepository implements NotificationRepository {
  FirestoreNotificationRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  /// Token → document id. FCM tokens use [A-Za-z0-9:_-], all valid in ids;
  /// '/' is replaced defensively.
  static String deviceId(String token) => token.replaceAll('/', '_');

  @override
  Stream<List<AppNotification>> watchNotifications(String uid) => _user(uid)
      .collection('notifications')
      .orderBy('created_at', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            AppNotification.fromJson(doc.id, _plain(doc.data())),
        ],
      )
      .handleError((Object e) {
        throw const TradeException('Couldn\'t load notifications.');
      });

  @override
  Future<void> markRead(String uid, String notificationId) => _guard(
    () => _user(
      uid,
    ).collection('notifications').doc(notificationId).update({'read': true}),
  );

  Future<void> _markWhere(Query<Map<String, dynamic>> query) => _guard(
    () async {
      final snap = await query.where('read', isEqualTo: false).limit(400).get();
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in snap.docs) {
        batch.update(doc.reference, {'read': true});
      }
      await batch.commit();
    },
  );

  @override
  Future<void> markAllRead(String uid) =>
      _markWhere(_user(uid).collection('notifications'));

  @override
  Future<void> markConversationRead(String uid, String conversationId) =>
      _markWhere(
        _user(uid)
            .collection('notifications')
            .where('conversation_id', isEqualTo: conversationId),
      );

  @override
  Future<void> delete(String uid, String notificationId) => _guard(
    () => _user(uid).collection('notifications').doc(notificationId).delete(),
  );

  @override
  Future<void> registerDevice(
    String uid, {
    required String token,
    required String platform,
  }) => _guard(
    () => _user(uid).collection('devices').doc(deviceId(token)).set({
      'token': token,
      'platform': platform,
      'updated_at': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> unregisterDevice(String uid, String token) => _guard(
    () => _user(uid).collection('devices').doc(deviceId(token)).delete(),
  );

  @override
  Stream<bool> watchMessagePushEnabled(String uid) => _user(uid)
      .collection('settings')
      .doc('notifications')
      .snapshots()
      .map((d) => d.data()?['messages'] as bool? ?? true)
      .handleError((Object _) => true);

  @override
  Future<void> setMessagePushEnabled(String uid, bool enabled) => _guard(
    () => _user(uid).collection('settings').doc('notifications').set({
      'messages': enabled,
    }, SetOptions(merge: true)),
  );

  @override
  Stream<bool> watchMessageEmailEnabled(String uid) => _user(uid)
      .collection('settings')
      .doc('notifications')
      .snapshots()
      .map((d) => d.data()?['email'] as bool? ?? true)
      .handleError((Object _) => true);

  @override
  Future<void> setMessageEmailEnabled(String uid, bool enabled) => _guard(
    () => _user(uid).collection('settings').doc('notifications').set({
      'email': enabled,
    }, SetOptions(merge: true)),
  );
  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    for (final e in data.entries)
      e.key: e.value is Timestamp ? (e.value as Timestamp).toDate() : e.value,
  };

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (e) {
      throw TradeException('Notification update failed (${e.code}).', e);
    }
  }
}

class UnavailableNotificationRepository implements NotificationRepository {
  const UnavailableNotificationRepository();

  @override
  Stream<List<AppNotification>> watchNotifications(String uid) =>
      Stream.value(const []);
  @override
  Future<void> markRead(String uid, String notificationId) async {}
  @override
  Future<void> markAllRead(String uid) async {}
  @override
  Future<void> markConversationRead(String uid, String conversationId) async {}
  @override
  Future<void> delete(String uid, String notificationId) async {}
  @override
  Future<void> registerDevice(
    String uid, {
    required String token,
    required String platform,
  }) async {}
  @override
  Future<void> unregisterDevice(String uid, String token) async {}
  @override
  Stream<bool> watchMessagePushEnabled(String uid) => Stream.value(true);
  @override
  Future<void> setMessagePushEnabled(String uid, bool enabled) async {}
  @override
  Stream<bool> watchMessageEmailEnabled(String uid) => Stream.value(true);
  @override
  Future<void> setMessageEmailEnabled(String uid, bool enabled) async {}
}

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirestoreNotificationRepository()
      : const UnavailableNotificationRepository();
});
