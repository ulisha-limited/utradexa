import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/providers/account_providers.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/account/screens/complete_profile_screen.dart';
import '../../features/account/screens/edit_profile_screen.dart';
import '../../features/account/screens/plans_screen.dart';
import '../../features/admin/screens/admin_dashboard_screen.dart';
import '../../features/auth/screens/forgot_password_screen.dart';
import '../../features/billing/billing_providers.dart';
import '../../features/billing/payment_callback_screen.dart';
import '../../features/auth/screens/sign_in_screen.dart';
import '../../features/auth/screens/sign_up_screen.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/deals/screens/deal_screen.dart';
import '../../features/deals/screens/deals_screen.dart';
import '../../features/messages/screens/chat_screen.dart';
import '../../features/messages/screens/messages_screen.dart';
import '../../features/notifications/screens/notifications_screen.dart';
import '../../features/onboarding/providers/onboarding_provider.dart';
import '../../features/onboarding/screens/welcome_screen.dart';
import '../../features/products/screens/products_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/rfqs/screens/post_request_screen.dart';
import '../../features/rfqs/screens/request_detail_screen.dart';
import '../../features/rfqs/screens/rfqs_screen.dart';
import '../../features/rfqs/screens/submit_quote_screen.dart';
import '../../features/supplier/screens/become_supplier_screen.dart';
import '../../features/supplier/screens/company_profile_screen.dart';
import '../../features/supplier/screens/product_form_screen.dart';
import '../../features/verification/screens/verification_screen.dart';
import '../../features/suppliers/supplier_store_screen.dart';
import '../../models/user_profile.dart';
import '../widgets/app_shell.dart';
import '../widgets/responsive.dart';
import 'app_routes.dart';
import 'not_found_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// The application router.
///
/// Built once; the initial location is chosen from the persisted onboarding
/// flag so returning users land directly on the marketplace.
final appRouterProvider = Provider<GoRouter>((ref) {
  final onboarded = ref.read(onboardingProvider);

  // Re-run redirects when the account or its profile changes.
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(currentUidProvider, (_, _) => refresh.value++)
    ..listen(profileProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: onboarded ? AppRoutes.home : AppRoutes.welcome,
    debugLogDiagnostics: false,
    refreshListenable: refresh,
    redirect: (context, state) => profileRedirect(
      location: state.matchedLocation,
      uid: ref.read(currentUidProvider),
      profile: ref.read(profileProvider),
      usesPassword: ref.read(currentUserProvider)?.usesPassword ?? false,
    ),
    errorBuilder: (context, state) => NotFoundScreen(uri: state.uri),
    routes: [
      GoRoute(
        path: AppRoutes.root,
        redirect: (_, _) =>
            ref.read(onboardingProvider) ? AppRoutes.home : AppRoutes.welcome,
      ),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) =>
            _fadePage(state, const WelcomeScreen()),
      ),
      GoRoute(
        path: AppRoutes.login,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slidePage(
          state,
          SignInScreen(redirectTo: state.uri.queryParameters['from']),
        ),
      ),
      GoRoute(
        path: AppRoutes.signUp,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slidePage(
          state,
          SignUpScreen(
            redirectTo: state.uri.queryParameters['from'],
            initialRole: UserRole.fromJson(state.uri.queryParameters['role']),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.completeProfile,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _fadePage(
          state,
          CompleteProfileScreen(
            initialRole: UserRole.fromJson(state.uri.queryParameters['role']),
            redirectTo: state.uri.queryParameters['from'],
          ),
        ),
      ),
      _pushed(AppRoutes.editProfile, (_) => const EditProfileScreen()),
      _pushed(AppRoutes.companyProfile, (_) => const CompanyProfileScreen()),
      _pushed(AppRoutes.newProduct, (_) => const ProductFormScreen()),
      _pushed(
        '/product/:id/edit',
        (s) => ProductFormScreen(productId: s.pathParameters['id']),
      ),
      _pushed(AppRoutes.newRequest, (_) => const PostRequestScreen()),
      _pushed(AppRoutes.plans, (_) => const PlansScreen()),
      // Providers append ?reference= (Paystack) or ?tx_ref= (Flutterwave).
      _pushed(paymentCallbackPath, (s) {
        final q = s.uri.queryParameters;
        return PaymentCallbackScreen(
          reference: q['reference'] ?? q['tx_ref'] ?? q['trxref'],
          waiting: q['pending'] == '1',
        );
      }),
      _pushed(
        AppRoutes.admin,
        (s) => AdminDashboardScreen(
          initialSection: s.uri.queryParameters['section'],
        ),
      ),
      _pushed(
        '/request/:id',
        (s) => RequestDetailScreen(requestId: s.pathParameters['id']!),
      ),
      _pushed(
        '/request/:id/quote',
        (s) => SubmitQuoteScreen(requestId: s.pathParameters['id']!),
      ),
      _pushed(AppRoutes.deals, (_) => const DealsScreen()),
      _pushed(AppRoutes.verification, (_) => const VerificationScreen()),
      _pushed(
        '/supplier/:id',
        (s) => SupplierStoreScreen(supplierId: s.pathParameters['id']!),
      ),
      _pushed('/deal/:id', (s) => DealScreen(dealId: s.pathParameters['id']!)),
      _pushed(
        '/chat/:id',
        (s) => ChatScreen(
          conversationId: s.pathParameters['id']!,
          name: s.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slidePage(
          state,
          ForgotPasswordScreen(
            initialEmail: state.uri.queryParameters['email'],
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slidePage(
          state,
          const PageFrame(maxWidth: 780, child: NotificationsScreen()),
        ),
      ),
      GoRoute(
        path: AppRoutes.becomeSupplier,
        parentNavigatorKey: _rootNavigatorKey,
        // Existing suppliers never see the sign-up pitch again: send them to
        // their verification status instead.
        redirect: (_, _) =>
            (ref.read(profileProvider).value?.isSupplier ?? false)
            ? AppRoutes.verification
            : null,
        pageBuilder: (context, state) =>
            _slidePage(state, const BecomeSupplierScreen()),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) =>
            _fadePage(state, AppShell(navigationShell: navigationShell)),
        branches: [
          _branch(AppRoutes.home, const HomeScreen()),
          _branch(
            AppRoutes.products,
            const PageFrame(maxWidth: 1240, child: ProductsScreen()),
          ),
          _branch(
            AppRoutes.rfqs,
            const PageFrame(maxWidth: 980, child: RfqsScreen()),
          ),
          _branch(AppRoutes.messages, const MessagesScreen()),
          _branch(
            AppRoutes.profile,
            const PageFrame(maxWidth: 780, child: ProfileScreen()),
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

/// Sends OAuth (Google) accounts without a profile to "Complete your
/// profile", and away from it once a profile exists. Email/password members
/// give their details at sign-up, so they're never redirected (this also
/// avoids a race while their profile is being saved). Pure for unit tests.
String? profileRedirect({
  required String location,
  required String? uid,
  required AsyncValue<UserProfile?> profile,
  bool usesPassword = false,
}) {
  const authFlow = {
    AppRoutes.welcome,
    AppRoutes.login,
    AppRoutes.signUp,
    AppRoutes.forgotPassword,
  };
  final onCompleteProfile = location == AppRoutes.completeProfile;
  if (uid == null) return onCompleteProfile ? AppRoutes.home : null;
  if (usesPassword) return null;
  // Wait for a definite answer; never redirect while loading or on errors.
  if (profile.isLoading || profile.hasError || !profile.hasValue) return null;
  final hasProfile = profile.value?.uid == uid;
  if (!hasProfile && !onCompleteProfile && !authFlow.contains(location)) {
    return AppRoutes.completeProfile;
  }
  if (hasProfile && onCompleteProfile) return AppRoutes.home;
  return null;
}

GoRoute _pushed(String path, Widget Function(GoRouterState) builder) => GoRoute(
  path: path,
  parentNavigatorKey: _rootNavigatorKey,
  pageBuilder: (context, state) => _slidePage(state, builder(state)),
);

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      pageBuilder: (context, state) =>
          NoTransitionPage(key: state.pageKey, child: screen),
    ),
  ],
);

/// Soft cross-fade with a subtle scale, used between major app sections.
Page<void> _fadePage(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );

/// Horizontal slide for pushed, secondary screens.
Page<void> _slidePage(GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.12, 0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
