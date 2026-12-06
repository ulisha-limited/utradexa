import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/buying_request.dart';
import '../../../models/quote.dart';
import '../../account/providers/account_providers.dart';
import '../../account/providers/plan_providers.dart';
import '../../account/widgets/plan_limit_screen.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../../home/providers/home_providers.dart';
import '../widgets/quote_card.dart';

/// Supplier sends (or revises) a quotation for an open buying request.
class SubmitQuoteScreen extends ConsumerWidget {
  const SubmitQuoteScreen({super.key, required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(buyingRequestsProvider);
    final sent = ref.watch(sentQuotesProvider);
    if (requests.isLoading || sent.isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Send Quotation')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final request = requests.value?.where((r) => r.id == requestId).firstOrNull;
    if (request == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Send Quotation')),
        body: const EmptyStateView(
          icon: Icons.search_off_rounded,
          title: 'Request unavailable',
          message: 'This buying request is closed or no longer exists.',
        ),
      );
    }
    final existing = sent.value
        ?.where((q) => q.rfqId == request.id)
        .firstOrNull;
    final limit = ref.watch(quoteLimitMessageProvider);
    if (existing == null && limit != null) {
      return PlanLimitScreen(title: 'Send Quotation', message: limit);
    }
    return _QuoteForm(request: request, existing: existing);
  }
}

class _QuoteForm extends ConsumerStatefulWidget {
  const _QuoteForm({required this.request, required this.existing});

  final BuyingRequest request;
  final Quote? existing;

  @override
  ConsumerState<_QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends ConsumerState<_QuoteForm> with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  late final _price = TextEditingController(text: widget.existing?.price);
  late final _leadTime = TextEditingController(text: widget.existing?.leadTime);
  late final _message = TextEditingController(text: widget.existing?.message);

  bool get _locked =>
      widget.existing != null &&
      widget.existing!.status != QuoteStatus.submitted;

  @override
  void dispose() {
    _price.dispose();
    _leadTime.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final uid = ref.read(currentUidProvider);
    final profile = ref.read(currentProfileProvider);
    if (uid == null || profile == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final supplier = ref.read(mySupplierProvider).value;
    final r = widget.request;
    final ok = await runAuth(
      () => ref
          .read(tradeRepositoryProvider)
          .submitQuote(
            Quote(
              id: Quote.idFor(r.id, uid),
              rfqId: r.id,
              rfqTitle: r.productName,
              buyerId: r.buyerId!,
              supplierId: uid,
              supplierName: supplier?.name ?? profile.displayName,
              supplierCountry: supplier?.country ?? profile.country,
              price: _price.text.trim(),
              leadTime: _leadTime.text.trim(),
              message: _message.text.trim(),
              createdAt: DateTime.now(),
            ),
            buyerName: r.buyerName ?? 'Buyer',
          ),
    );
    if (!ok || !mounted) return;
    showAppSnackBar(
      context,
      'Quotation sent to ${r.buyerName ?? 'the buyer'}',
      icon: Icons.send_rounded,
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final textTheme = Theme.of(context).textTheme;
    return FormPage(
      title: widget.existing == null ? 'Send Quotation' : 'Your Quotation',
      formKey: _formKey,
      action: AuthSubmitButton(
        label: widget.existing == null ? 'Send Quotation' : 'Update Quotation',
        loading: busy,
        onPressed: _locked ? null : _submit,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.backgroundLight,
            borderRadius: AppRadius.lgAll,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.productName, style: textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                [
                  r.quantity,
                  'to ${r.destination}',
                  if (r.buyerName != null) r.buyerName!,
                ].join(' · '),
                style: textTheme.bodySmall,
              ),
              if (r.details != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(r.details!, style: textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        if (widget.existing != null)
          Row(
            children: [
              QuoteStatusChip(status: widget.existing!.status),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  _locked
                      ? 'The buyer has responded, so this quotation can no '
                            'longer be changed.'
                      : 'You can revise your quotation until the buyer '
                            'responds.',
                  style: textTheme.bodySmall,
                ),
              ),
            ],
          ),
        if (errorMessage != null) AuthMessageBanner(message: errorMessage!),
        AppTextField(
          label: 'Price and terms',
          controller: _price,
          enabled: !_locked,
          hint: 'e.g. USD 1,150 per MT, FOB Lagos',
          validator: requiredField('Enter your price and terms.', min: 2),
        ),
        AppTextField(
          label: 'Lead time',
          controller: _leadTime,
          enabled: !_locked,
          hint: 'e.g. 3–4 weeks after order',
          validator: requiredField('Enter a lead time.', min: 2),
        ),
        AppTextField(
          label: 'Message to the buyer',
          optional: true,
          controller: _message,
          enabled: !_locked,
          maxLines: 5,
          maxLength: 2000,
          hint: 'Specifications, certifications, payment terms…',
        ),
        Text(
          'Your quotation is private between you and this buyer, and also '
          'appears in your Messages.',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}
