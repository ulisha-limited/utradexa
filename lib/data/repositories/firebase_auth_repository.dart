import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../models/app_user.dart';
import 'auth_repository.dart';

/// [AuthRepository] backed by Firebase Authentication.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Stream<AppUser?> userChanges() => _auth.userChanges().map(_toAppUser);

  @override
  AppUser? get currentUser => _toAppUser(_auth.currentUser);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) => _guard(() async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    return _toAppUser(result.user)!;
  });

  @override
  Future<AppUser> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) => _guard(() async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user!;
    await user.updateDisplayName(fullName.trim());
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException {
      // The account exists either way; the user can resend from Profile.
    }
    await user.reload();
    return _toAppUser(_auth.currentUser ?? user)!;
  });

  @override
  Future<AppUser?> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..setCustomParameters({'prompt': 'select_account'});
    try {
      final result = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      return _toAppUser(result.user);
    } on FirebaseAuthException catch (e) {
      if (isCancellationCode(e.code)) return null;
      throw AuthException(e.code, authErrorMessage(e.code));
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> sendEmailVerification() => _guard(() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException('no-user', 'Please sign in first.');
    }
    await user.sendEmailVerification();
  });

  @override
  Future<AppUser?> reloadUser() => _guard(() async {
    await _auth.currentUser?.reload();
    return _toAppUser(_auth.currentUser);
  });

  @override
  Future<void> signOut() => _auth.signOut();

  static AppUser? _toAppUser(User? user) => user == null
      ? null
      : AppUser(
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
          photoUrl: user.photoURL,
          emailVerified: user.emailVerified,
          usesPassword: user.providerData.any(
            (info) => info.providerId == 'password',
          ),
        );

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseAuthException catch (e) {
      throw AuthException(e.code, authErrorMessage(e.code));
    }
  }
}

/// Codes Firebase uses when the user dismisses the sign-in window.
bool isCancellationCode(String code) => const {
  'popup-closed-by-user',
  'cancelled-popup-request',
  'user-cancelled',
  'web-context-canceled',
  'web-context-cancelled',
  'canceled',
}.contains(code);

/// Plain-language messages for Firebase Auth error codes.
///
/// Sign-in failures deliberately share one message so the app does not reveal
/// which email addresses have accounts.
String authErrorMessage(String code) => switch (code) {
  'invalid-email' => 'That email address doesn\'t look right.',
  'user-not-found' ||
  'wrong-password' ||
  'invalid-credential' ||
  'INVALID_LOGIN_CREDENTIALS' => 'Incorrect email or password.',
  'user-disabled' =>
    'This account has been disabled. Please contact U-TRADE support.',
  'email-already-in-use' =>
    'An account already exists for this email. Try signing in instead.',
  'weak-password' => 'Please choose a stronger password.',
  'too-many-requests' =>
    'Too many attempts. Please wait a few minutes and try again.',
  'network-request-failed' =>
    'No internet connection. Check your network and try again.',
  'configuration-not-found' || 'CONFIGURATION_NOT_FOUND' =>
    'Sign-in isn\'t set up for U-TRADE yet. Please try again later.',
  'operation-not-allowed' =>
    'This sign-in method isn\'t enabled yet. Please try another option.',
  'account-exists-with-different-credential' =>
    'This email is already registered with a different sign-in method.',
  'popup-blocked' =>
    'Your browser blocked the sign-in window. Allow pop-ups and try again.',
  'requires-recent-login' => 'Please sign in again to continue.',
  _ => 'Something went wrong. Please try again.',
};
