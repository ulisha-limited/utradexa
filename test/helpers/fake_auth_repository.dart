import 'dart:async';

import 'package:utrade/data/repositories/auth_repository.dart';
import 'package:utrade/models/app_user.dart';

/// In-memory [AuthRepository] with one registered account.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AppUser? signedIn, this.googleUser}) : _user = signedIn {
    _controller.add(_user);
  }

  static const password = 'secret123';
  static const email = 'buyer@acme.com';

  /// Returned by [signInWithGoogle]; `null` simulates the user cancelling.
  final AppUser? googleUser;

  final _controller = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  final List<String> resetEmails = [];
  int verificationEmails = 0;

  void _emit(AppUser? user) {
    _user = user;
    _controller.add(user);
  }

  @override
  Stream<AppUser?> userChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  AppUser? get currentUser => _user;

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (email.trim() != FakeAuthRepository.email ||
        password != FakeAuthRepository.password) {
      throw const AuthException(
        'invalid-credential',
        'Incorrect email or password.',
      );
    }
    final user = AppUser(
      uid: 'u1',
      email: email.trim(),
      displayName: 'Amara Okafor',
      emailVerified: true,
      usesPassword: true,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (email.trim() == FakeAuthRepository.email) {
      throw const AuthException(
        'email-already-in-use',
        'An account already exists for this email. Try signing in instead.',
      );
    }
    verificationEmails++;
    final user = AppUser(
      uid: 'u2',
      email: email.trim(),
      displayName: fullName.trim(),
      usesPassword: true,
    );
    _emit(user);
    return user;
  }

  @override
  Future<AppUser?> signInWithGoogle() async {
    if (googleUser != null) _emit(googleUser);
    return googleUser;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async =>
      resetEmails.add(email);

  @override
  Future<void> sendEmailVerification() async => verificationEmails++;

  @override
  Future<AppUser?> reloadUser() async => _user;

  @override
  Future<void> signOut() async => _emit(null);
}
