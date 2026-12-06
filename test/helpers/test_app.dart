import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:utrade/app.dart';
import 'package:utrade/core/providers/firebase_provider.dart';
import 'package:utrade/core/providers/shared_preferences_provider.dart';
import 'package:utrade/core/services/push_messaging.dart';
import 'package:utrade/data/repositories/admin_repository.dart';
import 'package:utrade/data/repositories/ai_repository.dart';
import 'package:utrade/data/repositories/auth_repository.dart';
import 'package:utrade/data/repositories/billing_repository.dart';
import 'package:utrade/data/repositories/deal_repository.dart';
import 'package:utrade/data/repositories/verification_repository.dart';
import 'package:utrade/data/repositories/mail_settings_repository.dart';
import 'package:utrade/data/repositories/review_repository.dart';
import 'package:utrade/features/billing/billing_providers.dart';
import 'package:utrade/data/repositories/live_marketplace_repository.dart';
import 'package:utrade/data/repositories/marketplace_repository.dart';
import 'package:utrade/data/repositories/notification_repository.dart';
import 'package:utrade/data/repositories/trade_repository.dart';
import 'package:utrade/models/supplier.dart';
import 'package:utrade/models/user_profile.dart';

import 'fake_admin_repository.dart';
import 'fake_ai.dart';
import 'fake_auth_repository.dart';
import 'fake_billing.dart';
import 'fake_deals.dart';
import 'fake_verification.dart';
import 'fake_reviews.dart';
import 'fake_notifications.dart';
import 'fake_trade_repository.dart';
import 'marketplace_fixtures.dart';

const onboardingKey = 'onboarding_completed_v1';
const favouritesKey = 'favourite_product_ids_v1';

/// Fresh, isolated SharedPreferences for each test.
Future<SharedPreferences> mockPreferences([
  Map<String, Object> values = const {},
]) async {
  SharedPreferences.resetStatic();
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

/// Profile for [FakeAuthRepository]'s registered account (uid "u1").
const amaraBuyer = UserProfile(
  uid: 'u1',
  role: UserRole.buyer,
  fullName: 'Amara Okafor',
  email: FakeAuthRepository.email,
  country: 'Ghana',
  companyName: 'Okafor Foods',
);

/// A trade store where the default fake account already has a buyer profile.
FakeTradeRepository seededTrade() =>
    FakeTradeRepository()..profiles[amaraBuyer.uid] = amaraBuyer;

/// [seededTrade] plus the marketplace fixture suppliers, products and
/// buying requests (for tests about browsing the marketplace).
FakeTradeRepository marketplaceTrade() =>
    withMarketplaceFixtures(seededTrade());

/// Adds a supplier member with a company to [trade].
UserProfile addSupplier(
  FakeTradeRepository trade, {
  String uid = 's1',
  String company = 'Lagos Agro Exports',
  VerificationStatus status = VerificationStatus.verified,
}) {
  final profile = UserProfile(
    uid: uid,
    role: UserRole.supplier,
    fullName: 'Tunde Bello',
    email: '$uid@supplier.test',
    country: 'Nigeria',
    companyName: company,
  );
  trade.profiles[uid] = profile;
  trade.suppliers[uid] = Supplier(
    id: uid,
    name: company,
    country: 'Nigeria',
    verificationStatus: status,
    businessType: 'Exporter',
  );
  return profile;
}

/// Overrides that make the app deterministic in tests.
List<Override> testOverrides(
  SharedPreferences prefs, {
  AuthRepository? auth,
  TradeRepository? trade,
  NotificationRepository? notifications,
  PushMessaging? push,
  BillingRepository? billing,
  UrlOpener? urlOpener,
  AiRepository? ai,
  DealRepository? deals,
  VerificationRepository? verification,
  ReviewRepository? reviews,
  bool firebaseReady = true,
}) {
  final tradeRepo =
      trade ??
      (firebaseReady ? seededTrade() : const UnavailableTradeRepository());
  return [
    sharedPreferencesProvider.overrideWithValue(prefs),
    firebaseReadyProvider.overrideWithValue(firebaseReady),
    authRepositoryProvider.overrideWithValue(
      auth ??
          (firebaseReady
              ? FakeAuthRepository()
              : const UnavailableAuthRepository()),
    ),
    tradeRepositoryProvider.overrideWithValue(tradeRepo),
    notificationRepositoryProvider.overrideWithValue(
      notifications ??
          (tradeRepo is FakeTradeRepository
              ? FakeNotificationRepository(tradeRepo)
              : const UnavailableNotificationRepository()),
    ),
    pushMessagingProvider.overrideWithValue(push ?? const NoPushMessaging()),
    billingRepositoryProvider.overrideWithValue(
      billing ??
          (tradeRepo is FakeTradeRepository
              ? FakeBillingRepository(tradeRepo)
              : const UnavailableBillingRepository()),
    ),
    aiRepositoryProvider.overrideWithValue(ai ?? FakeAiRepository()),
    dealRepositoryProvider.overrideWithValue(
      deals ??
          (tradeRepo is FakeTradeRepository
              ? FakeDealRepository(tradeRepo)
              : const UnavailableDealRepository()),
    ),
    reviewRepositoryProvider.overrideWithValue(
      reviews ??
          (tradeRepo is FakeTradeRepository
              ? FakeReviewRepository(tradeRepo)
              : const UnavailableReviewRepository()),
    ),
    mailSettingsRepositoryProvider.overrideWithValue(
      const UnavailableMailSettingsRepository(),
    ),
    verificationRepositoryProvider.overrideWithValue(
      verification ??
          (tradeRepo is FakeTradeRepository
              ? FakeVerificationRepository(tradeRepo)
              : const UnavailableVerificationRepository()),
    ),
    urlOpenerProvider.overrideWithValue(
      urlOpener ?? (Uri url, {required bool sameTab}) async => true,
    ),
    adminRepositoryProvider.overrideWithValue(
      tradeRepo is FakeTradeRepository
          ? FakeAdminRepository(tradeRepo)
          : const UnavailableAdminRepository(),
    ),
    marketplaceRepositoryProvider.overrideWithValue(
      LiveMarketplaceRepository(trade: tradeRepo),
    ),
  ];
}

bool _fontsLoaded = false;

/// Loads the real bundled Inter font so layout measurements in tests match
/// devices (the default test font renders every glyph as a wide square).
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  final loader = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    loader.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  await loader.load();
  _fontsLoaded = true;
}

/// Pumps the full app on a phone-sized surface (logical pixels).
Future<SharedPreferences> pumpUTradeApp(
  WidgetTester tester, {
  bool onboarded = false,
  Size size = const Size(390, 844),
  AuthRepository? auth,
  TradeRepository? trade,
  NotificationRepository? notifications,
  PushMessaging? push,
  BillingRepository? billing,
  UrlOpener? urlOpener,
  AiRepository? ai,
  DealRepository? deals,
  VerificationRepository? verification,
  ReviewRepository? reviews,
  bool firebaseReady = true,
  // --dart-define=DARK=true renders every test in dark mode (screenshots).
  bool dark = const bool.fromEnvironment('DARK'),
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  addTearDown(tester.view.reset);

  final prefs = await mockPreferences({
    if (onboarded) onboardingKey: true,
    if (dark) 'theme_mode_v1': 'dark',
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(
        prefs,
        auth: auth,
        trade: trade,
        notifications: notifications,
        push: push,
        billing: billing,
        urlOpener: urlOpener,
        ai: ai,
        deals: deals,
        verification: verification,
        reviews: reviews,
        firebaseReady: firebaseReady,
      ),
      child: const UTradeApp(),
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}

/// Opens the country picker under [label], searches and picks [country].
Future<void> pickCountry(
  WidgetTester tester,
  String label,
  String country,
) async {
  final labelText = find.byWidgetPredicate((w) {
    if (w is! Text) return false;
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    return text == label || text == '$label  (optional)';
  });
  final field = find.descendant(
    of: find.ancestor(of: labelText, matching: find.byType(Column)).first,
    matching: find.byType(TextFormField),
  );
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, country);
  await tester.pumpAndSettle();
  await tester.tap(find.text(country).last);
  await tester.pumpAndSettle();
}
