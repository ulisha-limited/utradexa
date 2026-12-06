import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/firebase_provider.dart';
import '../../models/app_user.dart';
import 'firebase_auth_repository.dart';

/// Authentication operations used by the app.
///
/// Screens depend on this contract only, so the provider (Firebase today)
/// can be swapped or faked in tests.
abstract interface class AuthRepository {
  /// Emits the current user on sign-in, sign-out and profile changes.
  Stream<AppUser?> userChanges();

  AppUser? get currentUser;

  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  });

  /// Creates the account, sets the display name and sends a verification
  /// email.
  Future<AppUser> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  });

  /// Returns `null` when the user closes the Google window.
  Future<AppUser?> signInWithGoogle();

  Future<void> sendPasswordResetEmail(String email);

  Future<void> sendEmailVerification();

  /// Refreshes the user from the server (e.g. after verifying their email).
  Future<AppUser?> reloadUser();

  Future<void> signOut();
}

/// A failure the UI can show directly.
class AuthException implements Exception {
  const AuthException(this.code, this.message);

  final String code;
  final String message;

  static const notConfigured = AuthException(
    'not-configured',
    'Sign-in isn\'t available in this build yet. Firebase has not been '
        'configured for this platform.',
  );

  @override
  String toString() => 'AuthException($code): $message';
}

/// Used when Firebase could not be initialised, so the app still runs and
/// explains why sign-in is unavailable instead of crashing.
class UnavailableAuthRepository implements AuthRepository {
  const UnavailableAuthRepository();

  @override
  Stream<AppUser?> userChanges() => Stream.value(null);

  @override
  AppUser? get currentUser => null;

  Never _fail() => throw AuthException.notConfigured;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<AppUser> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async => _fail();

  @override
  Future<AppUser?> signInWithGoogle() async => _fail();

  @override
  Future<void> sendPasswordResetEmail(String email) async => _fail();

  @override
  Future<void> sendEmailVerification() async => _fail();

  @override
  Future<AppUser?> reloadUser() async => null;

  @override
  Future<void> signOut() async {}
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return ref.watch(firebaseReadyProvider)
      ? FirebaseAuthRepository()
      : const UnavailableAuthRepository();
});
