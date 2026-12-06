import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/core/constants/app_strings.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/user_profile.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/test_app.dart';

Future<void> _openSignIn(WidgetTester tester) async {
  await tester.ensureVisible(find.text(AppStrings.haveAccount));
  await tester.pumpAndSettle();
  await tester.tap(find.text(AppStrings.haveAccount));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextFormField),
);

Future<void> _tapVisible(WidgetTester tester, String text) async {
  // Long pages build lazily: scroll until the target exists.
  if (find.text(text).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(text),
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('Sign in', () {
    testWidgets('validates empty fields', (tester) async {
      await pumpUTradeApp(tester);
      await _openSignIn(tester);

      await _tapVisible(tester, 'Sign In');

      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
    });

    testWidgets('shows an error for wrong credentials', (tester) async {
      await pumpUTradeApp(tester);
      await _openSignIn(tester);

      await tester.enterText(
        _field('Business email'),
        FakeAuthRepository.email,
      );
      await tester.enterText(_field('Password'), 'wrong-pass');
      await _tapVisible(tester, 'Sign In');

      expect(find.text('Incorrect email or password.'), findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('signs in, lands on Home and Profile shows the account', (
      tester,
    ) async {
      final prefs = await pumpUTradeApp(tester);
      await _openSignIn(tester);

      await tester.enterText(
        _field('Business email'),
        FakeAuthRepository.email,
      );
      await tester.enterText(_field('Password'), FakeAuthRepository.password);
      await _tapVisible(tester, 'Sign In');

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(prefs.getBool(onboardingKey), isTrue);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Amara Okafor'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
    });

    testWidgets('cancelled Google sign-in stays on the screen silently', (
      tester,
    ) async {
      await pumpUTradeApp(tester);
      await _openSignIn(tester);

      await _tapVisible(tester, 'Continue with Google');

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.textContaining('went wrong'), findsNothing);
    });

    testWidgets('first Google sign-in asks for a role, then reaches Home', (
      tester,
    ) async {
      final trade = seededTrade();
      await pumpUTradeApp(
        tester,
        trade: trade,
        auth: FakeAuthRepository(
          googleUser: const AppUser(
            uid: 'g',
            email: 'g@acme.com',
            displayName: 'Grace Mensah',
          ),
        ),
      );
      await _openSignIn(tester);

      await _tapVisible(tester, 'Continue with Google');
      expect(find.text('Complete your profile'), findsOneWidget);

      await pickCountry(tester, 'Country', 'Kenya');
      await _tapVisible(tester, 'Continue');

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(trade.profiles['g']?.role, UserRole.buyer);
      expect(trade.profiles['g']?.fullName, 'Grace Mensah');
    });

    testWidgets('returning Google member skips the profile step', (
      tester,
    ) async {
      final trade = seededTrade()
        ..profiles['g'] = const UserProfile(
          uid: 'g',
          role: UserRole.buyer,
          fullName: 'Grace Mensah',
          email: 'g@acme.com',
          country: 'Kenya',
        );
      await pumpUTradeApp(
        tester,
        trade: trade,
        auth: FakeAuthRepository(
          googleUser: const AppUser(uid: 'g', email: 'g@acme.com'),
        ),
      );
      await _openSignIn(tester);
      await _tapVisible(tester, 'Continue with Google');

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(find.text('Complete your profile'), findsNothing);
    });

    testWidgets('explains when Firebase is not configured', (tester) async {
      await pumpUTradeApp(tester, firebaseReady: false);
      await _openSignIn(tester);

      expect(find.textContaining('Sign-in isn\'t available'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Sign In'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('fits a small screen with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpUTradeApp(tester, size: const Size(320, 568));
      await _openSignIn(tester);

      await tester.ensureVisible(find.text('Explore as Guest'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Sign up', () {
    Future<void> openSignUp(WidgetTester tester) async {
      await _openSignIn(tester);
      await _tapVisible(tester, 'Create an account');
    }

    Future<void> fillCommon(
      WidgetTester tester, {
      String name = 'Chidi Eze',
      String email = 'chidi@eze.com',
      String password = 'trade2026',
    }) async {
      await tester.enterText(_field('Full name'), name);
      await pickCountry(tester, 'Country', 'Nigeria');
      await tester.enterText(_field('Business email'), email);
      await tester.enterText(_field('Password'), password);
      await tester.enterText(_field('Confirm password'), password);
    }

    testWidgets('validates password rules and confirmation', (tester) async {
      await pumpUTradeApp(tester);
      await openSignUp(tester);

      await tester.enterText(_field('Full name'), 'Chidi Eze');
      await tester.enterText(_field('Business email'), 'chidi@eze.com');
      await tester.enterText(_field('Password'), 'short');
      await tester.enterText(_field('Confirm password'), 'other');
      await _tapVisible(tester, 'Create Buyer Account');

      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(find.text('Passwords don\'t match.'), findsOneWidget);
      expect(find.text('Enter your country.'), findsOneWidget);
    });

    testWidgets('buyer sign-up saves a buyer profile and lands on Home', (
      tester,
    ) async {
      final auth = FakeAuthRepository();
      final trade = seededTrade();
      await pumpUTradeApp(tester, auth: auth, trade: trade);
      await openSignUp(tester);

      await fillCommon(tester);
      await _tapVisible(tester, 'Create Buyer Account');

      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(auth.verificationEmails, 1);
      expect(trade.profiles['u2']?.role, UserRole.buyer);
      expect(trade.suppliers, isEmpty);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Chidi Eze'), findsOneWidget);
      expect(find.text('Buyer account'), findsOneWidget);
      expect(find.textContaining('Email not verified'), findsOneWidget);
    });

    testWidgets('supplier sign-up requires company details and creates a '
        'company awaiting verification', (tester) async {
      final trade = seededTrade();
      await pumpUTradeApp(tester, trade: trade);
      await openSignUp(tester);

      await _tapVisible(tester, 'Supplier');
      await fillCommon(tester);
      await _tapVisible(tester, 'Create Supplier Account');
      expect(find.text('Enter your company name.'), findsOneWidget);
      expect(find.text('Select your business type.'), findsOneWidget);

      await tester.enterText(_field('Company name'), 'Eze Cocoa Ltd');
      await tester.tap(
        find.ancestor(
          of: find.text('Select your business type'),
          matching: find.byType(DropdownButtonFormField<String>),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exporter').last);
      await tester.pumpAndSettle();
      await _tapVisible(tester, 'Create Supplier Account');

      // Suppliers land on their product list, asked to verify first.
      expect(find.text('My Products'), findsOneWidget);
      expect(
        find.text('Verify your business to start selling'),
        findsOneWidget,
      );
      expect(find.text('Add Product'), findsNothing);
      expect(trade.profiles['u2']?.role, UserRole.supplier);
      final company = trade.suppliers['u2']!;
      expect(company.name, 'Eze Cocoa Ltd');
      expect(company.businessType, 'Exporter');
      expect(company.verificationStatus, VerificationStatus.unverified);
    });

    testWidgets('email sign-up never shows "Complete your profile", even '
        'while the profile is still saving', (tester) async {
      final trade = seededTrade()
        ..profileSaveDelay = const Duration(seconds: 2);
      await pumpUTradeApp(tester, trade: trade);
      await openSignUp(tester);

      await fillCommon(tester);
      final submit = find.text('Create Buyer Account').last;
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      // Mid-save: the account exists but its profile doesn't yet.
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Complete your profile'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Complete your profile'), findsNothing);
      expect(find.text(AppStrings.homeGreeting), findsOneWidget);
      expect(trade.profiles['u2']?.fullName, 'Chidi Eze');
      expect(trade.profiles['u2']?.country, 'Nigeria');
    });

    testWidgets('reports an existing account', (tester) async {
      await pumpUTradeApp(tester);
      await openSignUp(tester);

      await fillCommon(
        tester,
        name: 'Amara Okafor',
        email: FakeAuthRepository.email,
      );
      await _tapVisible(tester, 'Create Buyer Account');

      expect(find.textContaining('already exists'), findsOneWidget);
    });
  });
  testWidgets('forgot password sends a reset link with prefilled email', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    await pumpUTradeApp(tester, auth: auth);
    await _openSignIn(tester);

    await tester.enterText(_field('Business email'), 'buyer@acme.com');
    await _tapVisible(tester, 'Forgot password?');
    expect(find.text('Reset your password'), findsOneWidget);

    await _tapVisible(tester, 'Send Reset Link');

    expect(auth.resetEmails, ['buyer@acme.com']);
    expect(find.textContaining('a reset link is on its way'), findsOneWidget);
  });

  group('Profile', () {
    testWidgets('guest sees sign-in options', (tester) async {
      await pumpUTradeApp(tester, onboarded: true);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.text('You\'re browsing as a guest'), findsOneWidget);
      await _tapVisible(tester, 'Sign In');
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('signed-in user can sign out', (tester) async {
      await pumpUTradeApp(
        tester,
        onboarded: true,
        auth: FakeAuthRepository(
          signedIn: const AppUser(
            uid: 'u1',
            email: 'buyer@acme.com',
            displayName: 'Amara Okafor',
            emailVerified: true,
          ),
        ),
      );
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Amara Okafor'), findsOneWidget);

      await _tapVisible(tester, 'Sign Out');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('You\'re browsing as a guest'), findsOneWidget);
    });
  });
}
