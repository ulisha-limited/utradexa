import 'package:flutter/foundation.dart' show immutable;

/// What a member does on U-TRADE. Chosen at sign-up; a buyer can later
/// become a supplier from "Become a Supplier".
enum UserRole {
  buyer,
  supplier;

  static UserRole fromJson(String? value) => UserRole.values.firstWhere(
    (r) => r.name == value,
    orElse: () => UserRole.buyer,
  );

  String get label => switch (this) {
    UserRole.buyer => 'Buyer',
    UserRole.supplier => 'Supplier',
  };
}

enum AccountStatus {
  active,
  suspended;

  static AccountStatus fromJson(String? value) => AccountStatus.values
      .firstWhere((s) => s.name == value, orElse: () => AccountStatus.active);
}

/// A member's account profile. Stored at `users/{uid}`.
///
/// [status] and [planId] are admin-controlled: they are read from Firestore
/// but never written by the member (see [toJson] and the security rules).
@immutable
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.role,
    required this.fullName,
    required this.email,
    required this.country,
    this.companyName,
    this.phone,
    this.createdAt,
    this.status = AccountStatus.active,
    this.planId = 'free',
  });

  factory UserProfile.fromJson(String uid, Map<String, dynamic> json) =>
      UserProfile(
        uid: uid,
        role: UserRole.fromJson(json['role'] as String?),
        fullName: json['full_name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        country: json['country'] as String? ?? '',
        companyName: json['company_name'] as String?,
        phone: json['phone'] as String?,
        createdAt: json['created_at'] as DateTime?,
        status: AccountStatus.fromJson(json['status'] as String?),
        planId: json['plan_id'] as String? ?? 'free',
      );

  final String uid;
  final UserRole role;
  final String fullName;
  final String email;
  final String country;
  final String? companyName;
  final String? phone;
  final DateTime? createdAt;
  final AccountStatus status;
  final String planId;

  bool get isSuspended => status == AccountStatus.suspended;
  bool get isSupplier => role == UserRole.supplier;
  bool get isBuyer => role == UserRole.buyer;

  /// Company if given, otherwise the person's name.
  String get displayName {
    final company = companyName?.trim();
    return (company != null && company.isNotEmpty) ? company : fullName;
  }

  /// Member-editable fields only. `created_at` is a server timestamp written
  /// by the repository; `status` and `plan_id` are written by admins.
  Map<String, dynamic> toJson() => {
    'role': role.name,
    'full_name': fullName,
    'email': email,
    'country': country,
    'company_name': companyName,
    'phone': phone,
  };

  UserProfile copyWith({
    UserRole? role,
    String? fullName,
    String? country,
    String? Function()? companyName,
    String? Function()? phone,
  }) => UserProfile(
    uid: uid,
    role: role ?? this.role,
    fullName: fullName ?? this.fullName,
    email: email,
    country: country ?? this.country,
    companyName: companyName != null ? companyName() : this.companyName,
    phone: phone != null ? phone() : this.phone,
    createdAt: createdAt,
    status: status,
    planId: planId,
  );

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.uid == uid &&
      other.role == role &&
      other.fullName == fullName &&
      other.email == email &&
      other.country == country &&
      other.companyName == companyName &&
      other.phone == phone &&
      other.status == status &&
      other.planId == planId;

  @override
  int get hashCode => Object.hash(
    uid,
    role,
    fullName,
    email,
    country,
    companyName,
    phone,
    status,
    planId,
  );
}
