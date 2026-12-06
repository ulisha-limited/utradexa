import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/trade_repository.dart';
import '../../../models/buying_request.dart';
import '../../../models/conversation.dart';
import '../../../models/product.dart';
import '../../../models/quote.dart';
import '../../../models/supplier.dart';
import '../../../models/user_profile.dart';
import '../../auth/providers/auth_providers.dart';

/// The signed-in member's uid, or `null` for guests. Only changes on
/// sign-in/sign-out, so dependants don't resubscribe on profile edits.
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(currentUserProvider.select((u) => u?.uid)),
);

/// The member's profile (`users/{uid}`); `null` for guests and for accounts
/// that haven't chosen a role yet.
final profileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(tradeRepositoryProvider).watchProfile(uid);
});

/// The member's profile only when it belongs to the current uid (avoids
/// briefly showing a previous account's data while switching users).
final currentProfileProvider = Provider<UserProfile?>((ref) {
  final uid = ref.watch(currentUidProvider);
  final profile = ref.watch(profileProvider).value;
  return (uid != null && profile?.uid == uid) ? profile : null;
});

/// The supplier company owned by the current member, if any.
final mySupplierProvider = StreamProvider<Supplier?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(tradeRepositoryProvider).watchSupplier(uid);
});

final myProductsProvider = StreamProvider<List<Product>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(tradeRepositoryProvider).watchSupplierProducts(uid);
});

final myRequestsProvider = StreamProvider<List<BuyingRequest>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(tradeRepositoryProvider).watchBuyerRequests(uid);
});

/// Quotes received on the current member's buying requests.
final receivedQuotesProvider = StreamProvider<List<Quote>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(tradeRepositoryProvider).watchQuotesForBuyer(uid);
});

/// Quotes the current supplier has sent.
final sentQuotesProvider = StreamProvider<List<Quote>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(tradeRepositoryProvider).watchQuotesBySupplier(uid);
});

final conversationsProvider = StreamProvider<List<Conversation>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(tradeRepositoryProvider).watchConversations(uid);
});

final messagesProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, conversationId) =>
      ref.watch(tradeRepositoryProvider).watchMessages(conversationId),
);

/// Number of conversations with unread messages (for the tab badge).
final unreadConversationsProvider = Provider<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return 0;
  final conversations = ref.watch(conversationsProvider).value ?? const [];
  return conversations.where((c) => c.isUnreadFor(uid)).length;
});
