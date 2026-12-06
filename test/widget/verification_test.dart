import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:utrade/app.dart';
import 'package:utrade/data/repositories/admin_repository.dart';
import 'package:utrade/features/verification/screens/verification_screen.dart';
import 'package:utrade/models/app_user.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/verification.dart';

import '../helpers/fake_auth_repository.dart';
import '../helpers/fake_trade_repository.dart';
import '../helpers/fake_verification.dart';
import '../helpers/test_app.dart';

const _supplier = AppUser(uid: 's1', email: 's1@supplier.test');
const _admin = AdminActor(uid: 'admin', email: 'admin@test');

SupplierVerification _request({IdType idType = IdType.passport}) =>
    SupplierVerification(
      uid: 's1',
      legalName: 'Lagos Agro Exports Ltd',
      registrationNumber: 'RC 1234567',
      address: '12 Marina, Lagos',
      country: 'Nigeria',
      representativeName: 'Tunde Bello',
      representativeRole: 'Managing Director',
      idType: idType,
      documents: {
        for (final k in SupplierVerification.requiredFor(idType))
          k: VerificationDoc(
            path: 'verification_docs/s1/${k.name}.jpg',
            url: 'https://example.test/${k.name}.jpg',
            name: '${k.name}.jpg',
            contentType: 'image/jpeg',
          ),
      },
    );

/// Pumps the app as an (unverified by default) supplier, with a fake file
/// picker, and returns the shared stores.
Future<(FakeTradeRepository, FakeVerificationRepository)> _pump(
  WidgetTester tester, {
  VerificationStatus status = VerificationStatus.unverified,
  FakeVerificationRepository Function(FakeTradeRepository)? verification,
  String? path,
  Size size = const Size(390, 1600),
}) async {
  final trade = seededTrade();
  addSupplier(trade, status: status);
  final repo = (verification ?? FakeVerificationRepository.new)(trade);
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...testOverrides(
          await mockPreferences({onboardingKey: true}),
          trade: trade,
          verification: repo,
          auth: FakeAuthRepository(signedIn: _supplier),
        ),
        verificationFilePickerProvider.overrideWithValue(
          ({required bool camera}) async => (
            name: camera ? 'selfie.jpg' : 'scan.pdf',
            bytes: Uint8List(16),
            contentType: camera ? 'image/jpeg' : 'application/pdf',
          ),
        ),
      ],
      child: const UTradeApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (path != null) await _go(tester, path);
  return (trade, repo);
}

Future<void> _go(WidgetTester tester, String path) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path),
  );
  await tester.pumpAndSettle();
}

/// The text field under a form label.
Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextFormField),
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('required documents depend on the ID type', () {
    expect(
      SupplierVerification.requiredFor(IdType.passport),
      isNot(contains(VerificationDocKind.idBack)),
    );
    expect(
      SupplierVerification.requiredFor(IdType.nationalId),
      contains(VerificationDocKind.idBack),
    );
    final json = _request().toSubmissionJson();
    expect(json['status'], 'submitted');
    expect((json['documents'] as Map).keys, contains('businessCertificate'));
    expect(json.containsKey('rejection_reason'), isFalse);
    expect(_request().isComplete, isTrue);
  });

  testWidgets('unverified suppliers can\'t list products', (tester) async {
    await _pump(tester, path: '/product/new');
    expect(find.text('Listing opens once you\'re verified'), findsOneWidget);
    expect(find.text('Verify your business to start selling'), findsOneWidget);
    expect(find.text('Publish Product'), findsNothing);
  });

  testWidgets('suppliers never see the supplier sign-up again', (tester) async {
    await _pump(tester);
    // Home shows their seller status, not the recruitment banner.
    await tester.scrollUntilVisible(
      find.text('Verify your business to start selling'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Become a Supplier'), findsNothing);
    // The old sign-up page redirects to verification.
    await _go(tester, '/become-supplier');
    expect(find.text('Business Verification'), findsOneWidget);
  });

  testWidgets('supplier submits verification through the wizard', (
    tester,
  ) async {
    final (trade, repo) = await _pump(tester, path: '/verify');

    // 1. Business (company name and country are prefilled).
    expect(find.text('Your registered business'), findsOneWidget);
    await tester.enterText(_field('Registration number'), 'RC 1234567');
    await tester.enterText(
      _field('Registered business address'),
      '12 Marina, Lagos',
    );
    await _tap(tester, find.text('Continue'));

    // 2. Representative (name prefilled from the profile).
    expect(find.text('Who represents the company?'), findsOneWidget);
    await tester.enterText(_field('Role in the company'), 'Managing Director');
    await _tap(tester, find.text('International passport'));
    await _tap(tester, find.text('Continue'));

    // 3. Documents: can't continue until the required ones are uploaded.
    expect(find.text('0 of 3 required'), findsOneWidget);
    await _tap(tester, find.text('Continue'));
    expect(find.text('Upload documents'), findsOneWidget);
    for (final label in [
      'ID document (front)',
      'Selfie holding your ID',
      'Business registration certificate',
    ]) {
      final tile = find.ancestor(
        of: find.text(label),
        matching: find.byType(AnimatedContainer),
      );
      await _tap(
        tester,
        find.descendant(of: tile.first, matching: find.text('Upload')),
      );
    }
    expect(find.text('3 of 3 required'), findsOneWidget);
    await _tap(tester, find.text('Continue'));

    // 4. Review: submit needs the declaration.
    expect(find.text('Check and submit'), findsOneWidget);
    await _tap(tester, find.byType(Checkbox));
    await _tap(tester, find.text('Submit for Review'));

    final record = repo.records['s1']!;
    expect(record.status, VerificationRequestStatus.submitted);
    expect(record.registrationNumber, 'RC 1234567');
    expect(record.idType, IdType.passport);
    expect(record.documents, hasLength(3));
    expect(
      trade.suppliers['s1']!.verificationStatus,
      VerificationStatus.pending,
    );
    expect(find.text('Under review'), findsOneWidget);
  });

  testWidgets(
    'approval unlocks listing; changes requested can be resubmitted',
    (tester) async {
      late FakeVerificationRepository repo;
      await _pump(
        tester,
        path: '/verify',
        verification: (store) {
          repo = FakeVerificationRepository(store);
          repo.records['s1'] = _request();
          return repo;
        },
      );
      expect(find.text('Under review'), findsOneWidget);

      await repo.reject(_admin, _request(), reason: 'Selfie is blurred');
      await tester.pumpAndSettle();
      expect(find.text('Changes needed'), findsOneWidget);
      expect(find.text('Reviewer\'s note: Selfie is blurred'), findsOneWidget);
      await _tap(tester, find.text('Update & Resubmit'));
      // Prefilled with what was sent before.
      expect(find.widgetWithText(TextFormField, 'RC 1234567'), findsOneWidget);

      repo.records['s1'] = _request();
      await repo.approve(_admin, _request());
      await tester.pumpAndSettle();
      expect(find.text('You\'re verified!'), findsOneWidget);
      await _tap(tester, find.text('Add a Product'));
      expect(find.text('Publish Product'), findsOneWidget);
    },
  );
}
