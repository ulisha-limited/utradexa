import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/admin_config.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../../models/admin_records.dart';
import '../../../models/buying_request.dart';
import '../../../models/conversation.dart';
import '../../../models/plan.dart';
import '../../../models/product.dart';
import '../../../models/quote.dart';
import '../../../models/supplier.dart';
import '../../../models/user_profile.dart';
import '../../auth/providers/auth_providers.dart';

/// The built-in super-admin: [superAdminEmail] with a verified email.
final isSuperAdminProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user != null &&
      user.emailVerified &&
      user.email?.toLowerCase() == superAdminEmail;
});

/// Whether the current member can open the admin dashboard. The real
/// enforcement is in the Firestore rules; this only controls the UI.
final isAdminProvider = StreamProvider<bool>((ref) {
  final uid = ref.watch(currentUserProvider.select((u) => u?.uid));
  if (uid == null) return Stream.value(false);
  if (ref.watch(isSuperAdminProvider)) return Stream.value(true);
  return ref.watch(adminRepositoryProvider).watchIsAdmin(uid);
});

final adminActorProvider = Provider<AdminActor?>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return AdminActor(uid: user.uid, email: user.email ?? '');
});

final adminUsersProvider = StreamProvider<List<UserProfile>>(
  (ref) => ref.watch(adminRepositoryProvider).watchUsers(),
);
final adminSuppliersProvider = StreamProvider<List<Supplier>>(
  (ref) => ref.watch(adminRepositoryProvider).watchSuppliers(),
);
final adminProductsProvider = StreamProvider<List<Product>>(
  (ref) => ref.watch(adminRepositoryProvider).watchProducts(),
);
final adminRequestsProvider = StreamProvider<List<BuyingRequest>>(
  (ref) => ref.watch(adminRepositoryProvider).watchRequests(),
);
final adminQuotesProvider = StreamProvider<List<Quote>>(
  (ref) => ref.watch(adminRepositoryProvider).watchQuotes(),
);
final adminConversationsProvider = StreamProvider<List<Conversation>>(
  (ref) => ref.watch(adminRepositoryProvider).watchConversations(),
);
final adminPlanRequestsProvider = StreamProvider<List<PlanRequest>>(
  (ref) => ref.watch(adminRepositoryProvider).watchPlanRequests(),
);
final adminLogsProvider = StreamProvider<List<AdminLogEntry>>(
  (ref) => ref.watch(adminRepositoryProvider).watchLogs(),
);
final adminMembersProvider = StreamProvider<List<AdminMember>>(
  (ref) => ref.watch(adminRepositoryProvider).watchAdmins(),
);

/// Headline numbers, derived from the live lists.
final adminStatsProvider = Provider<AsyncValue<AdminStats>>((ref) {
  final users = ref.watch(adminUsersProvider);
  final suppliers = ref.watch(adminSuppliersProvider);
  final products = ref.watch(adminProductsProvider);
  final requests = ref.watch(adminRequestsProvider);
  final quotes = ref.watch(adminQuotesProvider);
  final conversations = ref.watch(adminConversationsProvider);
  final planRequests = ref.watch(adminPlanRequestsProvider);

  for (final v in [
    users,
    suppliers,
    products,
    requests,
    quotes,
    conversations,
    planRequests,
  ]) {
    if (v.hasError) return AsyncError(v.error!, v.stackTrace!);
  }
  if (!users.hasValue ||
      !suppliers.hasValue ||
      !products.hasValue ||
      !requests.hasValue ||
      !quotes.hasValue ||
      !conversations.hasValue ||
      !planRequests.hasValue) {
    return const AsyncLoading();
  }

  final u = users.requireValue;
  final s = suppliers.requireValue;
  final byPlan = <String, int>{};
  for (final m in u) {
    byPlan[m.planId] = (byPlan[m.planId] ?? 0) + 1;
  }
  return AsyncData(
    AdminStats(
      members: u.length,
      buyers: u.where((m) => m.isBuyer).length,
      suppliers: u.where((m) => m.isSupplier).length,
      suspended: u.where((m) => m.isSuspended).length,
      pendingVerification: s
          .where((x) => x.verificationStatus == VerificationStatus.pending)
          .length,
      verifiedSuppliers: s.where((x) => x.isVerified).length,
      products: products.requireValue.length,
      activeProducts: products.requireValue.where((p) => p.isActive).length,
      requests: requests.requireValue.length,
      openRequests: requests.requireValue.where((r) => r.isOpen).length,
      quotes: quotes.requireValue.length,
      acceptedQuotes: quotes.requireValue
          .where((q) => q.status == QuoteStatus.accepted)
          .length,
      conversations: conversations.requireValue.length,
      pendingPlanRequests: planRequests.requireValue
          .where((r) => r.status == PlanRequestStatus.pending)
          .length,
      membersByPlan: byPlan,
    ),
  );
});
