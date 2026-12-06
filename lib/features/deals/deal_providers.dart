import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/deal_repository.dart';
import '../../models/deal.dart';
import '../account/providers/account_providers.dart';

/// The signed-in member's deals, most recently updated first.
final myDealsProvider = StreamProvider<List<Deal>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(dealRepositoryProvider).watchDeals(uid);
});

/// One of the member's deals, or `null` once loaded if it isn't theirs.
final dealProvider = Provider.family<AsyncValue<Deal?>, String>(
  (ref, id) => ref
      .watch(myDealsProvider)
      .whenData((deals) => deals.where((d) => d.id == id).firstOrNull),
);

/// Deals between the two members of a conversation (newest first).
final conversationDealsProvider = Provider.family<List<Deal>, String>((
  ref,
  conversationId,
) {
  final deals = ref.watch(myDealsProvider).value ?? const [];
  return [
    for (final d in deals)
      if (d.conversationId == conversationId) d,
  ];
});

/// Deals waiting for the member's confirmation.
final dealsAwaitingMeProvider = Provider<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return 0;
  final deals = ref.watch(myDealsProvider).value ?? const [];
  return deals.where((d) => d.isTurnOf(uid)).length;
});

final dealDocumentsProvider = StreamProvider.family<List<DealDocument>, String>(
  (ref, dealId) => ref.watch(dealRepositoryProvider).watchDocuments(dealId),
);

/// Every deal (admin dashboard).
final adminDealsProvider = StreamProvider<List<Deal>>(
  (ref) => ref.watch(dealRepositoryProvider).watchAllDeals(),
);
