import 'package:flutter/foundation.dart' show immutable;

/// Plan allowance counters at `usage/{uid}`. They only ever count up within a
/// period and reset when a new period starts; the Firestore rules check the
/// same keys, so the limits can't be bypassed by deleting products.
@immutable
class UsageCounters {
  const UsageCounters({
    this.productMonth,
    this.productsThisMonth = 0,
    this.contactWeek,
    this.contactsThisWeek = 0,
  });

  factory UsageCounters.fromJson(Map<String, dynamic> json) => UsageCounters(
    productMonth: (json['product_month'] as num?)?.toInt(),
    productsThisMonth: (json['products_this_month'] as num?)?.toInt() ?? 0,
    contactWeek: (json['contact_week'] as num?)?.toInt(),
    contactsThisWeek: (json['contacts_this_week'] as num?)?.toInt() ?? 0,
  );

  final int? productMonth;
  final int productsThisMonth;
  final int? contactWeek;
  final int contactsThisWeek;

  /// Calendar month (UTC) as `year * 12 + month - 1`, matching the rules.
  static int monthKey(DateTime now) {
    final u = now.toUtc();
    return u.year * 12 + u.month - 1;
  }

  /// Monday-to-Sunday week (UTC) number, matching the rules:
  /// `floor((days since epoch + 3) / 7)` (1 Jan 1970 was a Thursday).
  static int weekKey(DateTime now) {
    final days = now.toUtc().millisecondsSinceEpoch ~/ 86400000;
    return (days + 3) ~/ 7;
  }

  /// When the current weekly allowance resets (next Monday 00:00 UTC).
  static DateTime nextWeekStart(DateTime now) {
    final nextWeek = weekKey(now) + 1;
    return DateTime.fromMillisecondsSinceEpoch(
      (nextWeek * 7 - 3) * 86400000,
      isUtc: true,
    );
  }

  /// First day of next month (UTC).
  static DateTime nextMonthStart(DateTime now) {
    final u = now.toUtc();
    return DateTime.utc(u.year, u.month + 1);
  }

  int productsUsed(DateTime now) =>
      productMonth == monthKey(now) ? productsThisMonth : 0;

  int contactsUsed(DateTime now) =>
      contactWeek == weekKey(now) ? contactsThisWeek : 0;

  /// Counters after one more product upload.
  Map<String, Object> bumpProducts(DateTime now) => {
    'product_month': monthKey(now),
    'products_this_month': productsUsed(now) + 1,
  };

  /// Counters after contacting one more new seller.
  Map<String, Object> bumpContacts(DateTime now) => {
    'contact_week': weekKey(now),
    'contacts_this_week': contactsUsed(now) + 1,
  };
}
