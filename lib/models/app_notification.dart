import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// An in-app notification (`users/{uid}/notifications/{id}`), created by the
/// `notifyOnMessage` Cloud Function for every message a member receives.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.conversationId,
    this.senderName,
    this.link,
    this.read = false,
  });

  factory AppNotification.fromJson(String id, Map<String, dynamic> json) =>
      AppNotification(
        id: id,
        type: json['type'] as String? ?? 'message',
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        conversationId: json['conversation_id'] as String?,
        senderName: json['sender_name'] as String?,
        link: json['link'] as String?,
        read: json['read'] as bool? ?? false,
        createdAt: parseDate(json['created_at']) ?? DateTime.now(),
      );

  final String id;

  /// "message", "inquiry" or "quote".
  final String type;
  final String title;
  final String body;
  final String? conversationId;
  final String? senderName;

  /// In-app route for non-chat notifications (e.g. verification decisions).
  final String? link;
  final bool read;
  final DateTime createdAt;
}
