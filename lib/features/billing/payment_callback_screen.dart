import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/router/app_routes.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_button.dart';
import '../../data/repositories/billing_repository.dart';
import '../../data/repositories/trade_repository.dart';
import '../../models/billing.dart';
import '../account/providers/account_providers.dart';
import 'billing_providers.dart';

/// Where members land after checkout (and where the mobile app waits while
/// the provider's page is open). Confirms the payment with the server, which
/// verifies it directly with the provider.
class PaymentCallbackScreen extends ConsumerStatefulWidget {
  const PaymentCallbackScreen({
    super.key,
    required this.reference,
    this.waiting = false,
  });

  final String? reference;

  /// True when opened by the app before the member has paid (mobile).
  final bool waiting;

  @override
  ConsumerState<PaymentCallbackScreen> createState() =>
      _PaymentCallbackScreenState();
}

class _PaymentCallbackScreenState extends ConsumerState<PaymentCallbackScreen>
    with WidgetsBindingObserver {
  PaymentStatus _status = PaymentStatus.pending;
  bool _checking = false;
  String? _error;
  Timer? _poll;
  int _attempts = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.waiting) _startPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  /// Returning from the browser on mobile: check straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _startPolling();
  }

  void _startPolling() {
    _attempts = 0;
    _poll?.cancel();
    unawaited(_check());
    _poll = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_status != PaymentStatus.pending || _attempts >= 8) {
        _poll?.cancel();
        return;
      }
      unawaited(_check());
    });
  }

  Future<void> _check() async {
    final reference = widget.reference;
    if (reference == null || _checking) return;
    // Wait for the session to be restored after a full-page redirect.
    if (ref.read(currentUidProvider) == null) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    _attempts++;
    try {
      final status = await ref
          .read(billingRepositoryProvider)
          .verifyPayment(reference);
      if (mounted) setState(() => _status = status);
    } on TradeException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Re-check once the signed-in user is known (web redirect reloads).
    ref.listen(currentUidProvider, (prev, next) {
      if (prev == null && next != null) _startPolling();
    });
    final subscription = ref.watch(mySubscriptionProvider).value;
    final textTheme = Theme.of(context).textTheme;

    final (
      IconData icon,
      Color color,
      String title,
      String body,
    ) = switch (_status) {
      PaymentStatus.success => (
        Icons.check_circle_rounded,
        AppColors.verified,
        'Payment successful',
        subscription == null
            ? 'Your plan is now active.'
            : 'Your ${subscription.planName} plan is active until '
                  '${Formatters.date(subscription.periodEnd)}.',
      ),
      PaymentStatus.failed => (
        Icons.cancel_rounded,
        AppColors.error,
        'Payment not completed',
        'The payment was cancelled or declined. You have not been charged '
            'for a plan. You can try again from Plans.',
      ),
      PaymentStatus.review => (
        Icons.support_agent_rounded,
        AppColors.orange,
        'We\'re reviewing your payment',
        'Your payment needs a manual check by U-TRADE. We\'ll update your '
            'plan as soon as it\'s confirmed.',
      ),
      PaymentStatus.pending => (
        Icons.hourglass_top_rounded,
        AppColors.primary,
        widget.waiting && _attempts == 0
            ? 'Complete your payment'
            : 'Confirming your payment…',
        widget.waiting && _attempts == 0
            ? 'Finish paying on the secure payment page, then come back '
                  'here. Your plan activates as soon as the payment is '
                  'confirmed.'
            : 'This usually takes a few seconds. If you\'ve paid, your plan '
                  'will activate automatically, even if you close this '
                  'page.',
      ),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Icon(icon, size: 72, color: color),
                const SizedBox(height: AppSpacing.md),
                Text(
                  title,
                  style: textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  body,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _error!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (widget.reference != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SelectableText(
                    'Reference: ${widget.reference}',
                    style: textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (_status == PaymentStatus.pending)
                  AppButton(
                    label: _checking
                        ? 'Checking…'
                        : widget.waiting && _attempts == 0
                        ? 'I\'ve Paid, Check Now'
                        : 'Check Again',
                    expand: true,
                    onPressed: _checking ? null : _startPolling,
                  ),
                const SizedBox(height: AppSpacing.xs),
                AppButton(
                  label: 'Back to Plans',
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: () {
                    // Rebuild a normal stack (Profile → Plans) so Back works
                    // after a full-page return from the provider.
                    final router = GoRouter.of(context);
                    router.go(AppRoutes.profile);
                    unawaited(router.push(AppRoutes.plans));
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
