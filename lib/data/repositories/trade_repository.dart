import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/buying_request.dart';
import '../../models/conversation.dart';
import '../../models/plan.dart';
import '../../models/product.dart';
import '../../models/quote.dart';
import '../../models/supplier.dart';
import '../../models/usage.dart';
import '../../models/user_profile.dart';
import 'firestore_trade_repository.dart';

/// Everything members create and exchange on U-TRADE: profiles, supplier
/// companies, product listings, buying requests, quotations and messages.
///
/// Screens depend on this contract only; Firestore is the production
/// implementation and tests use an in-memory fake.
abstract interface class TradeRepository {
  // Profiles ----------------------------------------------------------------
  Stream<UserProfile?> watchProfile(String uid);
  Future<void> saveProfile(UserProfile profile);

  // Supplier companies ------------------------------------------------------
  Stream<Supplier?> watchSupplier(String id);
  Future<List<Supplier>> fetchSuppliers();

  /// Creates or updates the company owned by [Supplier.id]. Verification
  /// status is never changed by the client.
  Future<void> saveSupplier(Supplier supplier);

  // Products ----------------------------------------------------------------
  /// Active listings from all suppliers, newest first.
  Future<List<Product>> fetchLiveProducts();
  Stream<List<Product>> watchSupplierProducts(String supplierId);
  String newProductId();

  /// Creates or updates; returns the product id.
  Future<String> saveProduct(Product product);
  Future<void> deleteProduct(String productId);

  /// Uploads a product photo and returns its download URL.
  Future<String> uploadProductImage({
    required String supplierId,
    required String productId,
    required Uint8List bytes,
    required String contentType,
  });

  // Buying requests ---------------------------------------------------------
  /// Open requests from all buyers, newest first.
  Future<List<BuyingRequest>> fetchOpenRequests();
  Stream<List<BuyingRequest>> watchBuyerRequests(String buyerId);
  Future<String> createRequest(BuyingRequest request);
  Future<void> setRequestStatus(String requestId, RequestStatus status);

  // Quotations --------------------------------------------------------------
  Stream<List<Quote>> watchQuotesForBuyer(String buyerId);
  Stream<List<Quote>> watchQuotesBySupplier(String supplierId);

  /// Saves the quote (one per supplier per request) and posts a summary into
  /// the supplier–buyer conversation.
  Future<void> submitQuote(Quote quote, {required String buyerName});
  Future<void> setQuoteStatus(String quoteId, QuoteStatus status);

  // Messaging ---------------------------------------------------------------
  Stream<List<Conversation>> watchConversations(String uid);
  Stream<List<ChatMessage>> watchMessages(String conversationId);

  /// Sends a message, creating the conversation if needed. Returns its id.
  Future<String> sendMessage({
    required ChatParty from,
    required ChatParty to,
    required String text,
    MessageKind kind = MessageKind.text,
    Map<String, String> meta = const {},
    String? subject,
  });
  Future<void> markConversationRead(String conversationId, String uid);

  /// The member's plan allowance counters (uploads, new seller contacts).
  Stream<UsageCounters> watchUsage(String uid);

  /// Signals that [uid] is typing (call at most every few seconds).
  Future<void> setTyping(String conversationId, String uid);

  /// Uploads a chat photo and returns its download URL.
  Future<String> uploadChatImage({
    required String conversationId,
    required String uid,
    required Uint8List bytes,
    required String contentType,
  });

  // Plans -------------------------------------------------------------------
  /// All plans (members see active ones); empty until an admin seeds them.
  Stream<List<Plan>> watchPlans();
  Stream<PlanRequest?> watchPlanRequest(String uid);

  /// Creates or replaces the member's pending upgrade request.
  Future<void> requestPlan(PlanRequest request);
}

/// A failure the UI can show directly.
class TradeException implements Exception {
  const TradeException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  static const notConfigured = TradeException(
    'This build isn\'t connected to U-TRADE\'s servers.',
  );

  @override
  String toString() => 'TradeException: $message';
}

/// Used when Firebase could not be initialised: reads are empty and writes
/// fail with a clear message, so nothing is ever faked as saved.
class UnavailableTradeRepository implements TradeRepository {
  const UnavailableTradeRepository();

  Never _fail() => throw TradeException.notConfigured;

  @override
  Stream<UserProfile?> watchProfile(String uid) => Stream.value(null);
  @override
  Future<void> saveProfile(UserProfile profile) async => _fail();
  @override
  Stream<Supplier?> watchSupplier(String id) => Stream.value(null);
  @override
  Future<List<Supplier>> fetchSuppliers() async => const [];
  @override
  Future<void> saveSupplier(Supplier supplier) async => _fail();
  @override
  Future<List<Product>> fetchLiveProducts() async => const [];
  @override
  Stream<List<Product>> watchSupplierProducts(String supplierId) =>
      Stream.value(const []);
  @override
  String newProductId() => 'local-${DateTime.now().microsecondsSinceEpoch}';
  @override
  Future<String> saveProduct(Product product) async => _fail();
  @override
  Future<void> deleteProduct(String productId) async => _fail();
  @override
  Future<String> uploadProductImage({
    required String supplierId,
    required String productId,
    required Uint8List bytes,
    required String contentType,
  }) async => _fail();
  @override
  Future<List<BuyingRequest>> fetchOpenRequests() async => const [];
  @override
  Stream<List<BuyingRequest>> watchBuyerRequests(String buyerId) =>
      Stream.value(const []);
  @override
  Future<String> createRequest(BuyingRequest request) async => _fail();
  @override
  Future<void> setRequestStatus(String requestId, RequestStatus status) async =>
      _fail();
  @override
  Stream<List<Quote>> watchQuotesForBuyer(String buyerId) =>
      Stream.value(const []);
  @override
  Stream<List<Quote>> watchQuotesBySupplier(String supplierId) =>
      Stream.value(const []);
  @override
  Future<void> submitQuote(Quote quote, {required String buyerName}) async =>
      _fail();
  @override
  Future<void> setQuoteStatus(String quoteId, QuoteStatus status) async =>
      _fail();
  @override
  Stream<List<Conversation>> watchConversations(String uid) =>
      Stream.value(const []);
  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId) =>
      Stream.value(const []);
  @override
  Future<String> sendMessage({
    required ChatParty from,
    required ChatParty to,
    required String text,
    MessageKind kind = MessageKind.text,
    Map<String, String> meta = const {},
    String? subject,
  }) async => _fail();
  @override
  Future<void> markConversationRead(String conversationId, String uid) async {}
  @override
  Stream<UsageCounters> watchUsage(String uid) =>
      Stream.value(const UsageCounters());
  @override
  Future<void> setTyping(String conversationId, String uid) async {}
  @override
  Future<String> uploadChatImage({
    required String conversationId,
    required String uid,
    required Uint8List bytes,
    required String contentType,
  }) async => _fail();
  @override
  Stream<List<Plan>> watchPlans() => Stream.value(const []);
  @override
  Stream<PlanRequest?> watchPlanRequest(String uid) => Stream.value(null);
  @override
  Future<void> requestPlan(PlanRequest request) async => _fail();
}

final tradeRepositoryProvider = Provider<TradeRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirestoreTradeRepository()
      : const UnavailableTradeRepository();
});
