import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/category.dart';
import 'trade_repository.dart';

/// A structured buying request drafted from free text.
@immutable
class RequestDraft {
  const RequestDraft({
    required this.productName,
    required this.quantity,
    required this.destinationCountry,
    required this.details,
    required this.categoryId,
  });

  final String productName;
  final String quantity;
  final String destinationCountry;
  final String details;

  /// Empty when no category fits.
  final String categoryId;
}

/// A message translated by AI.
@immutable
class Translation {
  const Translation({required this.text, required this.sourceLanguage});

  final String text;

  /// English name of the detected original language, e.g. "French".
  final String sourceLanguage;
}

/// An AI result plus how many drafts the member has left today.
@immutable
class AiResult<T> {
  const AiResult(this.value, this.remaining);

  final T value;
  final int remaining;
}

/// AI drafting (Gemini via the `aiAssist` Cloud Function). Drafts are always
/// shown to the member for review; nothing is published automatically.
abstract interface class AiRepository {
  Future<AiResult<String>> draftProductDescription({
    required String name,
    String? category,
    String? origin,
    String? unit,
    String? minOrder,
    String? notes,
  });

  Future<AiResult<RequestDraft>> draftBuyingRequest({
    required String text,
    required List<Category> categories,
  });

  /// Up to three short replies to the latest message in a chat.
  /// [messages] are oldest first; `mine` marks the member's own messages.
  Future<AiResult<List<String>>> suggestChatReplies({
    required bool asSupplier,
    required List<({bool mine, String text})> messages,
    String? subject,
  });

  /// Translates [text] into [targetLanguage] (an English language name).
  Future<AiResult<Translation>> translate({
    required String text,
    String targetLanguage = 'English',
  });
}

class FirebaseAiRepository implements AiRepository {
  FirebaseAiRepository({FirebaseFunctions? functions})
    : _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  Future<(Map<String, dynamic>, int)> _call(
    String task,
    Map<String, Object?> input,
  ) async {
    try {
      final res = await _functions
          .httpsCallable(
            'aiAssist',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
          )
          .call<Map<String, dynamic>>({'task': task, 'input': input});
      final data = Map<String, dynamic>.from(res.data);
      return (
        Map<String, dynamic>.from(data['result'] as Map),
        (data['remaining'] as num?)?.toInt() ?? 0,
      );
    } on FirebaseFunctionsException catch (e) {
      throw TradeException(e.message ?? 'AI drafting failed (${e.code}).');
    }
  }

  @override
  Future<AiResult<String>> draftProductDescription({
    required String name,
    String? category,
    String? origin,
    String? unit,
    String? minOrder,
    String? notes,
  }) async {
    final (r, left) = await _call('product_description', {
      'name': name,
      'category': category,
      'origin': origin,
      'unit': unit,
      'minOrder': minOrder,
      'notes': notes,
    });
    return AiResult(r['description'] as String? ?? '', left);
  }

  @override
  Future<AiResult<RequestDraft>> draftBuyingRequest({
    required String text,
    required List<Category> categories,
  }) async {
    final (r, left) = await _call('buying_request', {
      'text': text,
      'categories': [
        for (final c in categories) {'id': c.id, 'name': c.name},
      ],
    });
    return AiResult(
      RequestDraft(
        productName: r['product_name'] as String? ?? '',
        quantity: r['quantity'] as String? ?? '',
        destinationCountry: r['destination_country'] as String? ?? '',
        details: r['details'] as String? ?? '',
        categoryId: r['category_id'] as String? ?? '',
      ),
      left,
    );
  }

  @override
  Future<AiResult<List<String>>> suggestChatReplies({
    required bool asSupplier,
    required List<({bool mine, String text})> messages,
    String? subject,
  }) async {
    final (r, left) = await _call('chat_reply', {
      'role': asSupplier ? 'supplier' : 'buyer',
      'subject': subject,
      'messages': [
        for (final m in messages) {'mine': m.mine, 'text': m.text},
      ],
    });
    return AiResult([
      for (final s in r['replies'] as List? ?? const []) s.toString(),
    ], left);
  }

  @override
  Future<AiResult<Translation>> translate({
    required String text,
    String targetLanguage = 'English',
  }) async {
    final (r, left) = await _call('translate', {
      'text': text,
      'target': targetLanguage,
    });
    return AiResult(
      Translation(
        text: r['translation'] as String? ?? '',
        sourceLanguage: r['source_language'] as String? ?? '',
      ),
      left,
    );
  }
}

class UnavailableAiRepository implements AiRepository {
  const UnavailableAiRepository();

  @override
  Future<AiResult<String>> draftProductDescription({
    required String name,
    String? category,
    String? origin,
    String? unit,
    String? minOrder,
    String? notes,
  }) async => throw TradeException.notConfigured;

  @override
  Future<AiResult<RequestDraft>> draftBuyingRequest({
    required String text,
    required List<Category> categories,
  }) async => throw TradeException.notConfigured;

  @override
  Future<AiResult<List<String>>> suggestChatReplies({
    required bool asSupplier,
    required List<({bool mine, String text})> messages,
    String? subject,
  }) async => throw TradeException.notConfigured;

  @override
  Future<AiResult<Translation>> translate({
    required String text,
    String targetLanguage = 'English',
  }) async => throw TradeException.notConfigured;
}

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirebaseAiRepository()
      : const UnavailableAiRepository();
});
