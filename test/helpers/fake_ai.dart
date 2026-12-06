import 'package:utrade/data/repositories/ai_repository.dart';
import 'package:utrade/data/repositories/trade_repository.dart';
import 'package:utrade/models/category.dart';

/// Canned AI responses for tests.
class FakeAiRepository implements AiRepository {
  FakeAiRepository({this.fail = false});

  final bool fail;
  final calls = <String>[];
  int remaining = 9;

  @override
  Future<AiResult<String>> draftProductDescription({
    required String name,
    String? category,
    String? origin,
    String? unit,
    String? minOrder,
    String? notes,
  }) async {
    calls.add('product:$name');
    if (fail) throw const TradeException('AI unavailable');
    return AiResult(
      '$name from ${origin ?? '[origin]'}, export grade. Packed in '
      '[specify packaging]. Ideal for processors and wholesalers.',
      remaining--,
    );
  }

  @override
  Future<AiResult<RequestDraft>> draftBuyingRequest({
    required String text,
    required List<Category> categories,
  }) async {
    calls.add('request:$text');
    if (fail) throw const TradeException('AI unavailable');
    return AiResult(
      const RequestDraft(
        productName: 'Dried Hibiscus Flowers',
        quantity: '40 Metric Tonnes',
        destinationCountry: 'Mexico',
        details: 'Export grade, cleaned and dried. Delivery by March.',
        categoryId: 'cat-agriculture-food',
      ),
      remaining--,
    );
  }

  @override
  Future<AiResult<List<String>>> suggestChatReplies({
    required bool asSupplier,
    required List<({bool mine, String text})> messages,
    String? subject,
  }) async {
    calls.add('reply:${messages.last.text}');
    if (fail) throw const TradeException('AI unavailable');
    return AiResult(const [
      'Thanks for your message. Our MOQ is [quantity].',
      'Could you confirm the delivery port?',
    ], remaining--);
  }

  @override
  Future<AiResult<Translation>> translate({
    required String text,
    String targetLanguage = 'English',
  }) async {
    calls.add('translate:$text');
    if (fail) throw const TradeException('AI unavailable');
    return AiResult(
      Translation(text: '[$targetLanguage] $text', sourceLanguage: 'French'),
      remaining--,
    );
  }
}
