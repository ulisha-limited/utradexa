import 'package:flutter/foundation.dart' show immutable;

/// One side of a conversation.
@immutable
class ChatParty {
  const ChatParty({required this.uid, required this.name});

  final String uid;
  final String name;
}

/// A private thread between two members. Stored at
/// `conversations/{uidA}_{uidB}` (ids sorted), so each pair has one thread.
@immutable
class Conversation {
  const Conversation({
    required this.id,
    required this.participantIds,
    required this.names,
    required this.lastMessage,
    required this.lastSenderId,
    required this.updatedAt,
    this.subject,
    this.lastReadAt = const {},
    this.typing = const {},
  });

  static String idFor(String a, String b) {
    final ids = [a, b]..sort();
    return ids.join('_');
  }

  factory Conversation.fromJson(
    String id,
    Map<String, dynamic> json,
  ) => Conversation(
    id: id,
    participantIds: [
      for (final p in json['participant_ids'] as List<dynamic>? ?? [])
        p as String,
    ],
    names: {
      for (final e in (json['names'] as Map<String, dynamic>? ?? {}).entries)
        e.key: e.value as String,
    },
    subject: json['subject'] as String?,
    lastMessage: json['last_message'] as String? ?? '',
    lastSenderId: json['last_sender_id'] as String? ?? '',
    updatedAt: json['updated_at'] as DateTime? ?? DateTime.now(),
    lastReadAt: {
      for (final e
          in (json['last_read_at'] as Map<String, dynamic>? ?? {}).entries)
        if (e.value is DateTime) e.key: e.value as DateTime,
    },
    typing: {
      for (final e in (json['typing'] as Map<String, dynamic>? ?? {}).entries)
        if (e.value is DateTime) e.key: e.value as DateTime,
    },
  );

  final String id;
  final List<String> participantIds;

  /// Display names keyed by uid.
  final Map<String, String> names;

  /// What the thread is about, e.g. the product or request it started from.
  final String? subject;
  final String lastMessage;
  final String lastSenderId;
  final DateTime updatedAt;
  final Map<String, DateTime> lastReadAt;

  /// When each participant last typed (refreshed every few seconds while
  /// they type).
  final Map<String, DateTime> typing;

  /// Whether [uid] typed within the last few seconds.
  bool isTyping(String uid, DateTime now) {
    final at = typing[uid];
    return at != null && now.difference(at).inSeconds.abs() < 8;
  }

  /// Whether [reader] has opened the thread since [at].
  bool seenBy(String reader, DateTime at) {
    final read = lastReadAt[reader];
    return read != null && !read.isBefore(at);
  }

  String otherId(String me) =>
      participantIds.firstWhere((p) => p != me, orElse: () => me);

  String otherName(String me) => names[otherId(me)] ?? 'U-TRADE member';

  /// True when the latest message is from the other person and arrived
  /// after [me] last opened the thread.
  bool isUnreadFor(String me) {
    if (lastSenderId == me || lastSenderId.isEmpty) return false;
    final read = lastReadAt[me];
    return read == null || read.isBefore(updatedAt);
  }
}

enum MessageKind {
  text,

  /// A buyer's product enquiry (quantity, destination).
  inquiry,

  /// A supplier's quotation summary.
  quote,

  /// A photo; the image URL is in `meta['url']`, the caption in `text`.
  image,

  /// A deal-room update (stage change, document or cancellation);
  /// `meta['deal_id']` links to the deal.
  deal;

  static MessageKind fromJson(String? value) => MessageKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => MessageKind.text,
  );
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.kind = MessageKind.text,
    this.meta = const {},
  });

  factory ChatMessage.fromJson(String id, Map<String, dynamic> json) =>
      ChatMessage(
        id: id,
        senderId: json['sender_id'] as String? ?? '',
        text: json['text'] as String? ?? '',
        kind: MessageKind.fromJson(json['kind'] as String?),
        meta: {
          for (final e in (json['meta'] as Map<String, dynamic>? ?? {}).entries)
            e.key: '${e.value}',
        },
        // Pending local writes have no server time yet.
        createdAt: json['created_at'] as DateTime? ?? DateTime.now(),
      );

  final String id;
  final String senderId;
  final String text;
  final MessageKind kind;

  /// Structured details for inquiry/quote messages, e.g. {'Quantity': '20 MT'}.
  final Map<String, String> meta;
  final DateTime createdAt;
}
