import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/core/router/app_routes.dart';
import 'package:utrade/data/repositories/auth_repository.dart';
import 'package:utrade/data/repositories/firebase_auth_repository.dart';
import 'package:utrade/features/auth/auth_form_mixin.dart';
import 'package:utrade/features/auth/auth_validators.dart';
import 'package:utrade/models/app_user.dart';

void main() {
  group('AuthValidators', () {
    test('email', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('not-an-email'), isNotNull);
      expect(AuthValidators.email('a@b'), isNotNull);
      expect(AuthValidators.email(' buyer@acme.com '), isNull);
    });

    test('new password needs 8+ chars with a letter and a number', () {
      expect(AuthValidators.newPassword(''), isNotNull);
      expect(AuthValidators.newPassword('abc123'), isNotNull);
      expect(AuthValidators.newPassword('abcdefgh'), isNotNull);
      expect(AuthValidators.newPassword('12345678'), isNotNull);
      expect(AuthValidators.newPassword('trade2026'), isNull);
    });

    test('sign-in password only checks presence', () {
      expect(AuthValidators.passwordRequired(''), isNotNull);
      expect(AuthValidators.passwordRequired('x'), isNull);
    });

    test('full name', () {
      expect(AuthValidators.fullName('  '), isNotNull);
      expect(AuthValidators.fullName('A'), isNotNull);
      expect(AuthValidators.fullName('Amara Okafor'), isNull);
    });
  });

  group('authErrorMessage', () {
    test('credential errors share one message (no account enumeration)', () {
      final messages = {
        authErrorMessage('user-not-found'),
        authErrorMessage('wrong-password'),
        authErrorMessage('invalid-credential'),
      };
      expect(messages, hasLength(1));
    });

    test('project without Authentication set up gets a clear message', () {
      expect(authErrorMessage('configuration-not-found'), contains('set up'));
    });

    test('unknown codes fall back to a generic message', () {
      expect(authErrorMessage('???'), contains('Something went wrong'));
    });

    test('cancellation codes are recognised', () {
      expect(isCancellationCode('popup-closed-by-user'), isTrue);
      expect(isCancellationCode('web-context-canceled'), isTrue);
      expect(isCancellationCode('network-request-failed'), isFalse);
    });
  });

  group('AppUser', () {
    test('label and initials', () {
      const named = AppUser(
        uid: '1',
        email: 'a@b.com',
        displayName: 'Amara Okafor',
      );
      expect(named.label, 'Amara Okafor');
      expect(named.initials, 'AO');

      const unnamed = AppUser(uid: '2', email: 'john.smith@acme.com');
      expect(unnamed.label, 'john.smith');
      expect(unnamed.initials, 'JS');

      const empty = AppUser(uid: '3', email: null);
      expect(empty.initials, 'U');
    });
  });

  test('safeRedirect only allows in-app paths', () {
    expect(safeRedirect(null), AppRoutes.home);
    expect(safeRedirect('/profile'), '/profile');
    expect(safeRedirect('https://evil.com'), AppRoutes.home);
    expect(safeRedirect('//evil.com'), AppRoutes.home);
  });

  test('UnavailableAuthRepository fails with a clear message', () async {
    const repo = UnavailableAuthRepository();
    expect(await repo.userChanges().first, isNull);
    await expectLater(
      repo.signInWithEmail(email: 'a@b.com', password: 'x'),
      throwsA(
        isA<AuthException>().having((e) => e.code, 'code', 'not-configured'),
      ),
    );
  });
}
