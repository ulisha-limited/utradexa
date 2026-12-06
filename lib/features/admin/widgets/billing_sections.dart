import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_form.dart';
import '../../../data/repositories/billing_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/billing.dart';
import '../../../models/plan.dart';
import '../../billing/billing_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

/// Webhook endpoint to paste into the Paystack / Flutterwave dashboards.
const paymentWebhookUrl =
    'https://us-central1-utradexa.cloudfunctions.net/paymentWebhook';

// ------------------------------------------------------------------ Payments

class PaymentsSection extends ConsumerWidget {
  const PaymentsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(adminPaymentsProvider),
      builder: (payments) {
        final paid = payments.where((p) => p.status == PaymentStatus.success);
        final revenue = <String, double>{};
        final now = DateTime.now();
        final thisMonth = <String, double>{};
        for (final p in paid) {
          if (p.testMode) continue;
          revenue[p.currency] = (revenue[p.currency] ?? 0) + p.amount;
          final at = p.paidAt ?? p.createdAt;
          if (at.year == now.year && at.month == now.month) {
            thisMonth[p.currency] = (thisMonth[p.currency] ?? 0) + p.amount;
          }
        }
        String money(Map<String, double> m) => m.isEmpty
            ? '0'
            : m.entries
                  .map((e) => '${e.key} ${Plan.formatAmount(e.value)}')
                  .join(' · ');

        return AdminListView<PaymentRecord>(
          items: payments,
          emptyTitle: 'No payments yet',
          header: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _Metric('Revenue (live)', money(revenue)),
                _Metric('This month', money(thisMonth)),
                _Metric('Successful payments', '${paid.length}'),
                _Metric(
                  'Needs review',
                  '${payments.where((p) => p.status == PaymentStatus.review).length}',
                ),
              ],
            ),
          ),
          searchText: (p) =>
              '${p.memberName} ${p.memberEmail} ${p.planName} ${p.reference}',
          filters: {
            for (final s in PaymentStatus.values)
              s.label: (PaymentRecord p) => p.status == s,
            'Test mode': (p) => p.testMode,
          },
          itemBuilder: (context, p) => AdminTile(
            leading: const Icon(Icons.receipt_long_outlined),
            title:
                '${p.memberName} · ${p.planName} · '
                '${p.currency} ${Plan.formatAmount(p.amount)}',
            subtitle: [
              p.memberEmail,
              p.provider?.label ?? '',
              Formatters.date(p.createdAt),
              if (p.periodEnd != null) 'until ${Formatters.date(p.periodEnd!)}',
              p.reference,
            ].where((s) => s.isNotEmpty).join(' · '),
            chips: [
              AdminChip(
                p.status.label,
                color: switch (p.status) {
                  PaymentStatus.success => AppColors.verified,
                  PaymentStatus.failed => AppColors.error,
                  PaymentStatus.review => AppColors.orange,
                  PaymentStatus.pending => AppColors.textSecondary,
                },
              ),
              if (p.testMode) AdminChip('Test', color: AppColors.navy),
            ],
            actions: [
              if (p.status == PaymentStatus.pending ||
                  p.status == PaymentStatus.review)
                AdminAction(
                  'Re-verify',
                  onPressed: () async {
                    try {
                      final s = await ref
                          .read(billingRepositoryProvider)
                          .verifyPayment(p.reference);
                      if (context.mounted) {
                        showAppSnackBar(context, 'Status: ${s.label}');
                      }
                    } on TradeException catch (e) {
                      if (context.mounted) showAppSnackBar(context, e.message);
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 160),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        borderRadius: AppRadius.lgAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(value, style: textTheme.titleMedium),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Settings

class SettingsSection extends ConsumerWidget {
  const SettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(paymentSettingsProvider),
      // Key the form by the saved state so it refreshes after saving.
      builder: (settings) => _PaymentSettingsForm(settings: settings),
    );
  }
}

class _PaymentSettingsForm extends ConsumerStatefulWidget {
  const _PaymentSettingsForm({required this.settings});

  final PaymentSettings settings;

  @override
  ConsumerState<_PaymentSettingsForm> createState() =>
      _PaymentSettingsFormState();
}

class _PaymentSettingsFormState extends ConsumerState<_PaymentSettingsForm> {
  late PaymentSettings _s = widget.settings;
  late final _paystackPublic = TextEditingController(
    text: _s.paystack.publicKey,
  );
  late final _flutterwavePublic = TextEditingController(
    text: _s.flutterwave.publicKey,
  );
  late final _returnUrl = TextEditingController(text: _s.returnUrl);
  final _paystackSecret = TextEditingController();
  final _flutterwaveSecret = TextEditingController();
  final _flutterwaveHash = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _paystackPublic,
      _flutterwavePublic,
      _returnUrl,
      _paystackSecret,
      _flutterwaveSecret,
      _flutterwaveHash,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Problems that would stop members paying, shown before saving.
  List<String> _problems() => [
    if (_s.paystack.enabled &&
        !_s.paystack.hasSecret &&
        _paystackSecret.text.trim().isEmpty)
      'Paystack is switched on but has no secret key.',
    if (_s.flutterwave.enabled &&
        !_s.flutterwave.hasSecret &&
        _flutterwaveSecret.text.trim().isEmpty)
      'Flutterwave is switched on but has no secret key.',
    if (_paystackSecret.text.trim().isNotEmpty &&
        !_paystackSecret.text.trim().startsWith('sk_'))
      'Paystack secret keys start with "sk_test_" or "sk_live_".',
    if (_flutterwaveSecret.text.trim().isNotEmpty &&
        !_flutterwaveSecret.text.trim().startsWith('FLWSECK'))
      'Flutterwave secret keys start with "FLWSECK".',
    if (_paystackSecret.text.contains('_live_') && _s.paystack.testMode)
      'A live Paystack key was entered while test mode is on.',
    if (_paystackSecret.text.contains('_test_') && !_s.paystack.testMode)
      'A test Paystack key was entered while test mode is off.',
  ];

  Future<void> _save() async {
    final by = ref.read(adminActorProvider);
    if (by == null) return;
    final problems = _problems();
    if (problems.isNotEmpty) {
      showAppSnackBar(context, problems.first);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(billingRepositoryProvider)
          .saveSettings(
            by,
            PaymentSettings(
              paystack: _s.paystack.copyWith(
                publicKey: _paystackPublic.text.trim(),
              ),
              flutterwave: _s.flutterwave.copyWith(
                publicKey: _flutterwavePublic.text.trim(),
              ),
              returnUrl: _returnUrl.text.trim(),
            ),
            paystackSecret: _paystackSecret.text,
            flutterwaveSecret: _flutterwaveSecret.text,
            flutterwaveHash: _flutterwaveHash.text,
          );
      _paystackSecret.clear();
      _flutterwaveSecret.clear();
      _flutterwaveHash.clear();
      if (mounted) showAppSnackBar(context, 'Payment settings saved');
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void didUpdateWidget(covariant _PaymentSettingsForm old) {
    super.didUpdateWidget(old);
    // Pick up the saved secret hints after a save.
    _s = PaymentSettings(
      paystack: _s.paystack.copyWith(
        secretHint: widget.settings.paystack.secretHint,
      ),
      flutterwave: _s.flutterwave.copyWith(
        secretHint: widget.settings.flutterwave.secretHint,
      ),
      returnUrl: _s.returnUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text('Payment providers', style: textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Connect Paystack and/or Flutterwave so members can pay for plans. '
          'Secret keys are stored where no app user can read them (only '
          'U-TRADE\'s Cloud Functions use them) and are never shown again '
          'after saving.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 860;
            final cards = [
              _ProviderCard(
                provider: PaymentProvider.paystack,
                config: _s.paystack,
                onChanged: (v) => setState(
                  () => _s = PaymentSettings(
                    paystack: v,
                    flutterwave: _s.flutterwave,
                    returnUrl: _s.returnUrl,
                  ),
                ),
                publicKey: _paystackPublic,
                secret: _paystackSecret,
                publicHint: 'pk_test_… or pk_live_…',
                secretHint: 'sk_test_… or sk_live_…',
                dashboardHint:
                    'Paystack dashboard → Settings → API Keys & Webhooks',
              ),
              _ProviderCard(
                provider: PaymentProvider.flutterwave,
                config: _s.flutterwave,
                onChanged: (v) => setState(
                  () => _s = PaymentSettings(
                    paystack: _s.paystack,
                    flutterwave: v,
                    returnUrl: _s.returnUrl,
                  ),
                ),
                publicKey: _flutterwavePublic,
                secret: _flutterwaveSecret,
                extraSecret: _flutterwaveHash,
                publicHint: 'FLWPUBK_TEST-…',
                secretHint: 'FLWSECK_TEST-…',
                dashboardHint:
                    'Flutterwave dashboard → Settings → API Keys / Webhooks',
              ),
            ];
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: cards[1]),
                    ],
                  )
                : Column(
                    children: [
                      cards[0],
                      const SizedBox(height: AppSpacing.md),
                      cards[1],
                    ],
                  );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Webhook URL', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Paste this into both providers\' webhook settings so '
                'payments confirm even if a member closes the page.',
                style: textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  const Expanded(
                    child: SelectableText(
                      paymentWebhookUrl,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 13),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy webhook URL',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () async {
                      await Clipboard.setData(
                        const ClipboardData(text: paymentWebhookUrl),
                      );
                      if (context.mounted) {
                        showAppSnackBar(context, 'Webhook URL copied');
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Mobile return URL',
                optional: true,
                controller: _returnUrl,
                keyboardType: TextInputType.url,
                textCapitalization: TextCapitalization.none,
                hint: 'https://utradexa.web.app/#/payment/callback',
                helper:
                    'Where the Android app sends members after paying. The '
                    'web app always returns to itself. Leave blank to use the '
                    'provider\'s default receipt page.',
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppButton(
          label: _saving ? 'Saving…' : 'Save Payment Settings',
          expand: true,
          size: AppButtonSize.large,
          onPressed: _saving ? null : _save,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Plan prices are set in Plans (price, currency and month/year). '
          'Plans without a price can still be requested and assigned '
          'manually.',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _ProviderCard extends StatelessWidget {
  const _ProviderCard({
    required this.provider,
    required this.config,
    required this.onChanged,
    required this.publicKey,
    required this.secret,
    required this.publicHint,
    required this.secretHint,
    required this.dashboardHint,
    this.extraSecret,
  });

  final PaymentProvider provider;
  final ProviderConfig config;
  final ValueChanged<ProviderConfig> onChanged;
  final TextEditingController publicKey;
  final TextEditingController secret;
  final TextEditingController? extraSecret;
  final String publicHint;
  final String secretHint;
  final String dashboardHint;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final status = config.isReady
        ? ('Connected', AppColors.verified)
        : config.enabled
        ? ('Needs secret key', AppColors.orange)
        : ('Off', AppColors.textSecondary);
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(provider.label, style: textTheme.titleMedium),
              ),
              AdminChip(status.$1, color: status.$2),
            ],
          ),
          Text(provider.methods, style: textTheme.bodySmall),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Accept payments'),
            value: config.enabled,
            onChanged: (v) => onChanged(config.copyWith(enabled: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Test mode'),
            subtitle: const Text('Use test keys; no real money moves'),
            value: config.testMode,
            onChanged: (v) => onChanged(config.copyWith(testMode: v)),
          ),
          AppTextField(
            label: 'Public key',
            optional: true,
            controller: publicKey,
            hint: publicHint,
            textCapitalization: TextCapitalization.none,
          ),
          const SizedBox(height: AppSpacing.sm),
          _SecretField(
            label: 'Secret key',
            controller: secret,
            hint: config.hasSecret
                ? 'Saved (${config.secretHint}). Enter a new key to replace it.'
                : secretHint,
          ),
          if (extraSecret != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _SecretField(
              label: 'Webhook secret hash',
              controller: extraSecret!,
              hint: 'The "Secret hash" you set in Flutterwave → Webhooks',
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Text('Find your keys: $dashboardHint', style: textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _SecretField extends StatefulWidget {
  const _SecretField({
    required this.label,
    required this.controller,
    required this.hint,
  });

  final String label;
  final TextEditingController controller;
  final String hint;

  @override
  State<_SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<_SecretField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) => FieldLabel(
    label: widget.label,
    child: TextField(
      controller: widget.controller,
      obscureText: _obscured,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        hintText: widget.hint,
        hintMaxLines: 2,
        suffixIcon: IconButton(
          tooltip: _obscured ? 'Show' : 'Hide',
          icon: Icon(
            _obscured
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscured = !_obscured),
        ),
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  // A Material (not a decorated Container) so the switch tiles inside can
  // paint their ink splashes.
  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.background,
    shape: RoundedRectangleBorder(
      borderRadius: AppRadius.lgAll,
      side: BorderSide(color: AppColors.border),
    ),
    child: Padding(padding: const EdgeInsets.all(AppSpacing.md), child: child),
  );
}
