import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/countries.dart';
import '../../../data/repositories/ai_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/buying_request.dart';
import '../../account/providers/account_providers.dart';
import '../../ai/ai_widgets.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../../home/providers/home_providers.dart';

/// Buyer publishes a request for quotation that suppliers can answer.
class PostRequestScreen extends ConsumerStatefulWidget {
  const PostRequestScreen({super.key});

  @override
  ConsumerState<PostRequestScreen> createState() => _PostRequestScreenState();
}

class _PostRequestScreenState extends ConsumerState<PostRequestScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  final _product = TextEditingController();
  final _quantity = TextEditingController();
  late final _destination = TextEditingController(
    text: ref.read(currentProfileProvider)?.country,
  );
  late final _location = TextEditingController(
    text: ref.read(currentProfileProvider)?.country,
  );
  final _details = TextEditingController();
  final _brief = TextEditingController();
  String? _categoryId;
  bool _aiBusy = false;
  int? _aiRemaining;

  /// Turns the buyer's own words into the structured form fields.
  Future<void> _fillWithAi() async {
    final text = _brief.text.trim();
    if (text.length < 10) {
      showAppSnackBar(context, 'Describe what you need in a sentence or two.');
      return;
    }
    final categories = ref.read(categoriesProvider).value ?? const [];
    setState(() => _aiBusy = true);
    try {
      final r = await ref
          .read(aiRepositoryProvider)
          .draftBuyingRequest(text: text, categories: categories);
      if (!mounted) return;
      final d = r.value;
      setState(() {
        if (d.productName.isNotEmpty) _product.text = d.productName;
        if (d.quantity.isNotEmpty) _quantity.text = d.quantity;
        // Only accept countries the picker knows.
        if (Countries.codeFor(d.destinationCountry) != null) {
          _destination.text =
              Countries.all[Countries.codeFor(d.destinationCountry)]!;
        }
        if (d.details.isNotEmpty) _details.text = d.details;
        if (categories.any((c) => c.id == d.categoryId)) {
          _categoryId = d.categoryId;
          _categoryKey = UniqueKey();
        }
        _aiRemaining = r.remaining;
      });
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  /// Rebuilds the category dropdown when AI sets its value.
  Key _categoryKey = UniqueKey();

  @override
  void dispose() {
    for (final c in [
      _product,
      _quantity,
      _destination,
      _location,
      _details,
      _brief,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final details = _details.text.trim();
    final ok = await runAuth(
      () => ref
          .read(tradeRepositoryProvider)
          .createRequest(
            BuyingRequest(
              id: '',
              productName: _product.text.trim(),
              quantity: _quantity.text.trim(),
              destination: _destination.text.trim(),
              buyerLocation: _location.text.trim(),
              postedAt: DateTime.now(),
              categoryId: _categoryId,
              details: details.isEmpty ? null : details,
              buyerId: profile.uid,
              buyerName: profile.displayName,
            ),
          ),
    );
    if (!ok || !mounted) return;
    ref.invalidate(buyingRequestsProvider);
    showAppSnackBar(
      context,
      'Request published. Suppliers can now send you quotations.',
      icon: Icons.campaign_outlined,
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    return FormPage(
      title: 'Post a Buying Request',
      formKey: _formKey,
      action: AuthSubmitButton(
        label: 'Publish Request',
        loading: busy,
        onPressed: _submit,
      ),
      children: [
        if (errorMessage != null) AuthMessageBanner(message: errorMessage!),
        Text(
          'Describe what you\'re sourcing. Your request is visible to all '
          'suppliers on U-TRADE; quotations come to you privately.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: const Color(0xFFD9D0FF)),
            color: const Color(0xFFF8F6FF),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Describe it in your own words',
                optional: true,
                controller: _brief,
                maxLines: 3,
                hint:
                    'e.g. We need 40 tonnes of dried hibiscus flowers, '
                    'export grade, delivered to Mexico by March.',
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: AiButton(
                  label: 'Fill the form with AI',
                  busy: _aiBusy,
                  onPressed: busy ? null : _fillWithAi,
                ),
              ),
              if (_aiRemaining != null) ...[
                const SizedBox(height: AppSpacing.sm),
                AiDraftNote(remaining: _aiRemaining),
              ],
            ],
          ),
        ),
        AppTextField(
          label: 'Product needed',
          controller: _product,
          maxLength: 120,
          hint: 'e.g. Hulled Sesame Seeds',
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter the product you need.', min: 2),
        ),
        AppDropdownField<String>(
          key: _categoryKey,
          label: 'Category',
          optional: true,
          value: _categoryId,
          hint: 'Select a category',
          items: [for (final c in categories) c.id],
          itemLabel: (id) =>
              categories.where((c) => c.id == id).firstOrNull?.name ?? id,
          onChanged: (v) => setState(() => _categoryId = v),
        ),
        AppTextField(
          label: 'Quantity',
          controller: _quantity,
          hint: 'e.g. 500 Metric Tonnes',
          validator: requiredField('Enter the quantity.'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CountryField(
                label: 'Destination',
                controller: _destination,
                validator: requiredField('Enter a destination.', min: 2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CountryField(
                label: 'Your location',
                controller: _location,
                validator: requiredField('Enter your location.', min: 2),
              ),
            ),
          ],
        ),
        AppTextField(
          label: 'Requirements',
          optional: true,
          controller: _details,
          maxLines: 5,
          maxLength: 2000,
          hint: 'Quality, packaging, delivery terms (FOB/CIF), timeline…',
        ),
      ],
    );
  }
}
