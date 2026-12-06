import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// An entry in the admin audit trail (`admin_logs/{id}`). Written in the same
/// batch as every admin change; never edited or deleted.
@immutable
class AdminLogEntry {
  const AdminLogEntry({
    required this.id,
    required this.adminId,
    required this.adminEmail,
    required this.action,
    required this.target,
    required this.at,
    this.details,
  });

  factory AdminLogEntry.fromJson(String id, Map<String, dynamic> json) =>
      AdminLogEntry(
        id: id,
        adminId: json['admin_id'] as String? ?? '',
        adminEmail: json['admin_email'] as String? ?? '',
        action: json['action'] as String? ?? '',
        target: json['target'] as String? ?? '',
        details: json['details'] as String?,
        at: parseDate(json['at']) ?? DateTime.now(),
      );

  final String id;
  final String adminId;
  final String adminEmail;

  /// Short verb phrase, e.g. "Verified supplier".
  final String action;

  /// What was changed, e.g. "suppliers/abc (Lagos Agro)".
  final String target;
  final String? details;
  final DateTime at;
}

/// A member with admin rights (`admins/{uid}`), granted by the super-admin.
@immutable
class AdminMember {
  const AdminMember({
    required this.uid,
    required this.email,
    required this.name,
    this.grantedAt,
  });

  factory AdminMember.fromJson(String uid, Map<String, dynamic> json) =>
      AdminMember(
        uid: uid,
        email: json['email'] as String? ?? '',
        name: json['name'] as String? ?? '',
        grantedAt: parseDate(json['granted_at']),
      );

  final String uid;
  final String email;
  final String name;
  final DateTime? grantedAt;
}

/// Headline numbers for the dashboard overview.
@immutable
class AdminStats {
  const AdminStats({
    this.members = 0,
    this.buyers = 0,
    this.suppliers = 0,
    this.suspended = 0,
    this.pendingVerification = 0,
    this.verifiedSuppliers = 0,
    this.products = 0,
    this.activeProducts = 0,
    this.openRequests = 0,
    this.requests = 0,
    this.quotes = 0,
    this.acceptedQuotes = 0,
    this.conversations = 0,
    this.pendingPlanRequests = 0,
    this.membersByPlan = const {},
  });

  final int members;
  final int buyers;
  final int suppliers;
  final int suspended;
  final int pendingVerification;
  final int verifiedSuppliers;
  final int products;
  final int activeProducts;
  final int openRequests;
  final int requests;
  final int quotes;
  final int acceptedQuotes;
  final int conversations;
  final int pendingPlanRequests;
  final Map<String, int> membersByPlan;
}
