import 'package:flutter/foundation.dart' show immutable;

/// The signed-in account, independent of the auth provider (Firebase today).
@immutable
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    this.displayName,
    this.photoUrl,
    this.emailVerified = false,
    this.usesPassword = false,
  });

  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;
  final bool emailVerified;

  /// Signed up with email + password (not Google/OAuth). Those members give
  /// their details on the sign-up form, so they never need the separate
  /// "Complete your profile" step.
  final bool usesPassword;

  /// Display name, else the email's local part; `null` if neither exists.
  String? get _personalName {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email;
    if (mail != null && mail.contains('@')) return mail.split('@').first;
    return null;
  }

  /// Best available name for greetings and avatars.
  String get label => _personalName ?? 'U-TRADE member';

  /// One or two uppercase initials for an avatar.
  String get initials {
    final parts = (_personalName ?? '')
        .split(RegExp(r'[\s._-]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  bool operator ==(Object other) =>
      other is AppUser &&
      other.uid == uid &&
      other.email == email &&
      other.displayName == displayName &&
      other.photoUrl == photoUrl &&
      other.emailVerified == emailVerified &&
      other.usesPassword == usesPassword;

  @override
  int get hashCode => Object.hash(
    uid,
    email,
    displayName,
    photoUrl,
    emailVerified,
    usesPassword,
  );
}
