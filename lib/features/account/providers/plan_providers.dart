import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/trade_repository.dart';
import '../../../models/plan.dart';
import '../../../models/usage.dart';
import 'account_providers.dart';

/// Plans from Firestore, or the built-in defaults until an admin seeds them.
final plansProvider = StreamProvider<List<Plan>>((ref) {
  return ref
      .watch(tradeRepositoryProvider)
      .watchPlans()
      .map((plans) => plans.isEmpty ? DefaultPlans.all : plans);
});

/// Resolves a plan id; unknown ids fall back to Free.
final planByIdProvider = Provider.family<Plan, String>((ref, id) {
  final plans = ref.watch(plansProvider).value ?? DefaultPlans.all;
  return plans.where((p) => p.id == id).firstOrNull ??
      DefaultPlans.all.where((p) => p.id == id).firstOrNull ??
      DefaultPlans.free;
});

/// The current member's plan (Free for guests).
final myPlanProvider = Provider<Plan>((ref) {
  final id = ref.watch(currentProfileProvider)?.planId ?? Plan.freeId;
  return ref.watch(planByIdProvider(id));
});

final myPlanRequestProvider = StreamProvider<PlanRequest?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(tradeRepositoryProvider).watchPlanRequest(uid);
});

/// The member's allowance counters.
final myUsageProvider = StreamProvider<UsageCounters>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const UsageCounters());
  return ref.watch(tradeRepositoryProvider).watchUsage(uid);
});

/// How much of a periodic allowance is used. [limit] `null` = unlimited.
class Allowance {
  const Allowance({
    required this.used,
    required this.limit,
    required this.resetsAt,
  });

  final int used;
  final int? limit;
  final DateTime resetsAt;

  bool get isUnlimited => limit == null;
  int? get remaining => limit == null ? null : (limit! - used).clamp(0, limit!);
  bool get exhausted => limit != null && used >= limit!;
}

/// New product uploads this month.
final productAllowanceProvider = Provider<Allowance>((ref) {
  final plan = ref.watch(myPlanProvider);
  final usage = ref.watch(myUsageProvider).value ?? const UsageCounters();
  final now = DateTime.now();
  return Allowance(
    used: usage.productsUsed(now),
    limit: plan.maxProductsPerMonth,
    resetsAt: UsageCounters.nextMonthStart(now),
  );
});

/// New sellers contacted this week.
final contactAllowanceProvider = Provider<Allowance>((ref) {
  final plan = ref.watch(myPlanProvider);
  final usage = ref.watch(myUsageProvider).value ?? const UsageCounters();
  final now = DateTime.now();
  return Allowance(
    used: usage.contactsUsed(now),
    limit: plan.maxNewContactsPerWeek,
    resetsAt: UsageCounters.nextWeekStart(now),
  );
});

/// Whether [uid] is a seller (has a supplier company).
final isSellerProvider = StreamProvider.family<bool, String>(
  (ref, uid) => ref
      .watch(tradeRepositoryProvider)
      .watchSupplier(uid)
      .map((s) => s != null),
);

/// Why the member can't start a conversation with [otherUid] right now, or
/// `null` if they can. Existing conversations are never limited.
final newContactBlockProvider = Provider.family<String?, String>((
  ref,
  otherUid,
) {
  final me = ref.watch(currentUidProvider);
  if (me == null) return null;
  final id = ([me, otherUid]..sort()).join('_');
  final exists = (ref.watch(conversationsProvider).value ?? const []).any(
    (c) => c.id == id,
  );
  if (exists) return null;
  if (!(ref.watch(isSellerProvider(otherUid)).value ?? false)) return null;
  final allowance = ref.watch(contactAllowanceProvider);
  if (!allowance.exhausted) return null;
  return contactLimitMessage(ref.watch(myPlanProvider), allowance);
});

/// Like [newContactBlockProvider] but waits for the data it needs, for
/// one-off checks before sending (e.g. a quote request).
Future<String?> checkNewContact(
  ProviderContainer container,
  String otherUid,
) async {
  final me = container.read(currentUidProvider);
  if (me == null || me == otherUid) return null;
  final plan = container.read(myPlanProvider);
  final limit = plan.maxNewContactsPerWeek;
  if (limit == null) return null;
  final id = ([me, otherUid]..sort()).join('_');
  final repo = container.read(tradeRepositoryProvider);
  try {
    // Read straight from the repository: unwatched providers are paused.
    final conversations = await repo.watchConversations(me).first;
    if (conversations.any((c) => c.id == id)) return null;
    if (await repo.watchSupplier(otherUid).first == null) return null;
    final usage = await repo.watchUsage(me).first;
    final now = DateTime.now();
    final allowance = Allowance(
      used: usage.contactsUsed(now),
      limit: limit,
      resetsAt: UsageCounters.nextWeekStart(now),
    );
    return allowance.exhausted ? contactLimitMessage(plan, allowance) : null;
  } catch (_) {
    return null; // Let the server decide.
  }
}

String contactLimitMessage(Plan plan, Allowance allowance) =>
    'Your ${plan.name} plan lets you message ${allowance.limit} new '
    '${allowance.limit == 1 ? 'seller' : 'sellers'} per week, and you\'ve '
    'used them all. Upgrade to contact more sellers, or try again on '
    '${weekdayDate(allowance.resetsAt)}. Your existing conversations '
    'stay open.';

/// "Monday 7 Dec" (local time).
String weekdayDate(DateTime t) {
  const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final l = t.toLocal();
  return '${days[l.weekday - 1]} ${l.day} ${months[l.month - 1]}';
}

/// Why the current supplier can't add another product, or `null` if they can.
final productLimitMessageProvider = Provider<String?>((ref) {
  final plan = ref.watch(myPlanProvider);
  final monthly = ref.watch(productAllowanceProvider);
  if (monthly.exhausted) {
    return 'Your ${plan.name} plan includes ${monthly.limit} new '
        '${monthly.limit == 1 ? 'product' : 'products'} per month, and '
        'you\'ve used them. Upgrade your plan to list more now, or add more '
        'from ${weekdayDate(monthly.resetsAt)}.';
  }
  final limit = plan.maxProducts;
  if (limit == null) return null;
  final count = ref.watch(myProductsProvider).value?.length ?? 0;
  return count >= limit
      ? 'Your ${plan.name} plan allows $limit products. Upgrade your plan '
            'to list more.'
      : null;
});

/// Why the current supplier can't send a new quotation this month, if so.
final quoteLimitMessageProvider = Provider<String?>((ref) {
  final plan = ref.watch(myPlanProvider);
  final limit = plan.maxQuotesPerMonth;
  if (limit == null) return null;
  final now = DateTime.now();
  final thisMonth = (ref.watch(sentQuotesProvider).value ?? const []).where(
    (q) => q.createdAt.year == now.year && q.createdAt.month == now.month,
  );
  return thisMonth.length >= limit
      ? 'Your ${plan.name} plan allows $limit quotations per month. Upgrade '
            'your plan to send more.'
      : null;
});
