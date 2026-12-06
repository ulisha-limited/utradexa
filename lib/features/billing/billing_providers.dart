import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/utils/feedback.dart';
import '../../data/repositories/billing_repository.dart';
import '../../data/repositories/trade_repository.dart';
import '../../models/billing.dart';
import '../../models/plan.dart';
import '../account/account_guard.dart';
import '../account/providers/account_providers.dart';

final paymentSettingsProvider = StreamProvider<PaymentSettings>(
  (ref) => ref.watch(billingRepositoryProvider).watchSettings(),
);

/// Providers members can pay with right now.
final readyProvidersProvider = Provider<List<PaymentProvider>>(
  (ref) => ref.watch(paymentSettingsProvider).value?.readyProviders ?? const [],
);

final mySubscriptionProvider = StreamProvider<Subscription?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(billingRepositoryProvider).watchSubscription(uid);
});

final myPaymentsProvider = StreamProvider<List<PaymentRecord>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(billingRepositoryProvider).watchMyPayments(uid);
});

final adminPaymentsProvider = StreamProvider<List<PaymentRecord>>(
  (ref) => ref.watch(billingRepositoryProvider).watchAllPayments(),
);

/// Path of the screen providers return members to.
const paymentCallbackPath = '/payment/callback';

/// Return address for checkout. On web the app passes its own URL (hash
/// routing, so providers' `?reference=` lands inside the route); mobile
/// apps use the admin-configured return URL, if any.
String? checkoutReturnUrl(PaymentSettings settings) {
  if (kIsWeb) return '${Uri.base.origin}/#$paymentCallbackPath';
  return settings.returnUrl;
}

/// Opens the URL; overridable in tests.
typedef UrlOpener = Future<bool> Function(Uri url, {required bool sameTab});

final urlOpenerProvider = Provider<UrlOpener>(
  (ref) =>
      (Uri url, {required bool sameTab}) => launchUrl(
        url,
        mode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
        webOnlyWindowName: sameTab ? '_self' : '_blank',
      ),
);

/// Subscribe to (or renew) [plan] with an online payment.
Future<void> startCheckout(
  BuildContext context,
  WidgetRef ref,
  Plan plan,
) async {
  final member = requireMember(
    context,
    reason: 'Sign in to subscribe to the ${plan.name} plan.',
  );
  if (member == null) return;
  final providers = ref.read(readyProvidersProvider);
  if (providers.isEmpty) {
    showAppSnackBar(context, 'Online payments aren\'t available yet.');
    return;
  }
  final provider = providers.length == 1
      ? providers.single
      : await _chooseProvider(context, plan, providers);
  if (provider == null || !context.mounted) return;

  final settings =
      ref.read(paymentSettingsProvider).value ?? const PaymentSettings();
  final router = GoRouter.of(context);
  final opener = ref.read(urlOpenerProvider);

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(child: Text('Preparing secure checkout…')),
        ],
      ),
    ),
  );
  try {
    final session = await ref
        .read(billingRepositoryProvider)
        .createCheckout(
          planId: plan.id,
          provider: provider,
          returnUrl: checkoutReturnUrl(settings),
        );
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    final opened = await opener(Uri.parse(session.url), sameTab: kIsWeb);
    if (!opened) throw const TradeException('Couldn\'t open the payment page.');
    // Mobile (and web pop-up fallbacks): wait here for confirmation.
    if (!kIsWeb) {
      await router.push(
        '$paymentCallbackPath?reference=${session.reference}&pending=1',
      );
    }
  } on TradeException catch (e) {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      showAppSnackBar(context, e.message);
    }
  }
}

Future<PaymentProvider?> _chooseProvider(
  BuildContext context,
  Plan plan,
  List<PaymentProvider> providers,
) => showModalBottomSheet<PaymentProvider>(
  context: context,
  useSafeArea: true,
  builder: (sheet) {
    final textTheme = Theme.of(sheet).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choose how to pay', style: textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            '${plan.name} · ${plan.displayPrice}',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final p in providers)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.lgAll,
                  side: BorderSide(color: AppColors.border),
                ),
                leading: const Icon(Icons.lock_outline_rounded),
                title: Text(p.label, style: textTheme.titleSmall),
                subtitle: Text(p.methods, style: textTheme.bodySmall),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(sheet).pop(p),
              ),
            ),
        ],
      ),
    );
  },
);
