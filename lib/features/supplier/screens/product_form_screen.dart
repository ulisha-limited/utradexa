import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/trade_options.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../core/widgets/app_image.dart';
import '../../../data/repositories/ai_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/product.dart';
import '../../account/providers/account_providers.dart';
import '../../ai/ai_widgets.dart';
import '../../account/providers/plan_providers.dart';
import '../../account/widgets/plan_limit_screen.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../../home/providers/home_providers.dart';
import '../../verification/verification_providers.dart';
import '../../verification/widgets/seller_status_card.dart';

/// Add a product, or edit one when [productId] is given.
class ProductFormScreen extends ConsumerWidget {
  const ProductFormScreen({super.key, this.productId});

  final String? productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = productId;
    if (id == null) {
      // Only verified suppliers may list products (also enforced by rules).
      final stage = ref.watch(sellerStageProvider);
      if (stage == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Add Product')),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      if (!stage.canListProducts) {
        return Scaffold(
          backgroundColor: AppColors.backgroundLight,
          appBar: AppBar(title: const Text('Add Product')),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    children: [
                      const SizedBox(height: AppSpacing.lg),
                      const Icon(
                        Icons.lock_clock_outlined,
                        size: 56,
                        color: AppColors.orange,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Listing opens once you\'re verified',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (stage == SellerStage.notSupplier)
                        AppButton(
                          label: 'Become a Supplier',
                          expand: true,
                          onPressed: () =>
                              context.push(AppRoutes.becomeSupplier),
                        )
                      else
                        const SellerStatusCard(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }
      final limit = ref.watch(productLimitMessageProvider);
      if (limit != null) {
        return PlanLimitScreen(title: 'Add Product', message: limit);
      }
      return const _ProductForm(existing: null);
    }
    return ref
        .watch(myProductsProvider)
        .when(
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('Edit Product')),
            body: const Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Scaffold(
            appBar: AppBar(title: const Text('Edit Product')),
            body: Center(child: Text('$e')),
          ),
          data: (products) {
            final product = products.where((p) => p.id == id).firstOrNull;
            if (product == null) {
              return Scaffold(
                appBar: AppBar(title: const Text('Edit Product')),
                body: const Center(child: Text('Product not found.')),
              );
            }
            return _ProductForm(existing: product);
          },
        );
  }
}

class _ProductForm extends ConsumerStatefulWidget {
  const _ProductForm({required this.existing});

  final Product? existing;

  @override
  ConsumerState<_ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<_ProductForm> with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  late final Product? _existing = widget.existing;
  late final _name = TextEditingController(text: _existing?.name);
  late final _description = TextEditingController(text: _existing?.description);
  late final _country = TextEditingController(
    text:
        _existing?.country ??
        ref.read(mySupplierProvider).value?.country ??
        ref.read(currentProfileProvider)?.country,
  );
  late final _minOrder = TextEditingController(text: _existing?.minOrder);
  late String? _categoryId = _existing?.categoryId;
  late String? _unit = _existing?.unit;
  late bool _active = _existing?.isActive ?? true;
  late String _imageUrl = _existing?.imageUrl ?? '';

  bool _aiBusy = false;
  int? _aiRemaining;

  /// Drafts the description with AI from the name, category, origin, unit and
  /// whatever the supplier already typed (used as notes).
  Future<void> _writeWithAi() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      showAppSnackBar(context, 'Enter the product name first.');
      return;
    }
    final categories = ref.read(categoriesProvider).value ?? const [];
    setState(() => _aiBusy = true);
    try {
      final result = await ref
          .read(aiRepositoryProvider)
          .draftProductDescription(
            name: name,
            category: categories
                .where((c) => c.id == _categoryId)
                .firstOrNull
                ?.name,
            origin: _country.text.trim(),
            unit: _unit,
            minOrder: _minOrder.text.trim(),
            notes: _description.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _description.text = result.value;
        _aiRemaining = result.remaining;
      });
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  Uint8List? _pickedBytes;
  String _pickedType = 'image/jpeg';

  bool get _isNew => _existing == null;

  @override
  void dispose() {
    for (final c in [_name, _description, _country, _minOrder]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        if (mounted) showAppSnackBar(context, 'Choose a photo under 5 MB.');
        return;
      }
      setState(() {
        _pickedBytes = bytes;
        _pickedType = file.mimeType ?? 'image/jpeg';
      });
    } catch (_) {
      if (mounted) showAppSnackBar(context, 'Couldn\'t open your photos.');
    }
  }

  void _removePhoto() => setState(() {
    _pickedBytes = null;
    _imageUrl = '';
  });

  Future<void> _save() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final trade = ref.read(tradeRepositoryProvider);
    final minOrder = _minOrder.text.trim();

    final ok = await runAuth(() async {
      final id = _existing?.id ?? trade.newProductId();
      var imageUrl = _imageUrl;
      final bytes = _pickedBytes;
      if (bytes != null) {
        imageUrl = await trade.uploadProductImage(
          supplierId: uid,
          productId: id,
          bytes: bytes,
          contentType: _pickedType,
        );
      }
      final base =
          _existing ??
          Product(
            id: id,
            name: '',
            description: '',
            categoryId: '',
            supplierId: uid,
            country: '',
            unit: '',
            imageUrl: '',
            isVerified: false,
            createdAt: DateTime.now(),
          );
      await trade.saveProduct(
        base.copyWith(
          id: id,
          name: _name.text.trim(),
          description: _description.text.trim(),
          categoryId: _categoryId,
          country: _country.text.trim(),
          unit: _unit,
          imageUrl: imageUrl,
          minOrder: () => minOrder.isEmpty ? null : minOrder,
          isActive: _active,
        ),
      );
    });
    if (!ok || !mounted) return;
    ref.invalidate(productCatalogProvider);
    showAppSnackBar(
      context,
      _isNew ? 'Product listed on U-TRADE' : 'Product updated',
      icon: Icons.check_circle_outline_rounded,
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final textTheme = Theme.of(context).textTheme;
    final hasPhoto = _pickedBytes != null || _imageUrl.isNotEmpty;

    return FormPage(
      title: _isNew ? 'Add Product' : 'Edit Product',
      formKey: _formKey,
      action: AuthSubmitButton(
        label: _isNew ? 'Publish Product' : 'Save Changes',
        loading: busy,
        onPressed: _save,
      ),
      children: [
        if (errorMessage != null) AuthMessageBanner(message: errorMessage!),
        FieldLabel(
          label: 'Photo',
          optional: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: AppRadius.lgAll,
                child: Container(
                  height: 180,
                  color: AppColors.backgroundLight,
                  child: _pickedBytes != null
                      ? Image.memory(_pickedBytes!, fit: BoxFit.cover)
                      : _imageUrl.isNotEmpty
                      ? AppImage(source: _imageUrl)
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 36,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'A clear photo helps buyers trust your listing',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: hasPhoto ? 'Change Photo' : 'Choose Photo',
                      icon: Icons.photo_library_outlined,
                      size: AppButtonSize.small,
                      variant: AppButtonVariant.secondary,
                      onPressed: busy ? null : _pickPhoto,
                    ),
                  ),
                  if (hasPhoto) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: AppButton(
                        label: 'Remove',
                        icon: Icons.delete_outline_rounded,
                        size: AppButtonSize.small,
                        variant: AppButtonVariant.secondary,
                        onPressed: busy ? null : _removePhoto,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        AppTextField(
          label: 'Product name',
          controller: _name,
          maxLength: 120,
          hint: 'e.g. Premium Sesame Seeds',
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter the product name.', min: 2),
        ),
        AppDropdownField<String>(
          label: 'Category',
          value: _categoryId,
          hint: 'Select a category',
          items: [for (final c in categories) c.id],
          itemLabel: (id) =>
              categories.where((c) => c.id == id).firstOrNull?.name ?? id,
          onChanged: (v) => setState(() => _categoryId = v),
          validator: (v) => v == null ? 'Select a category.' : null,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Short of words? Let AI draft the description from the name '
                'and your notes.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AiButton(
              label: 'Write with AI',
              busy: _aiBusy,
              onPressed: busy ? null : _writeWithAi,
            ),
          ],
        ),
        if (_aiRemaining != null) AiDraftNote(remaining: _aiRemaining),
        AppTextField(
          label: 'Description',
          controller: _description,
          maxLines: 6,
          maxLength: 2000,
          hint:
              'Grade, specifications, packaging, certifications, '
              'shipping terms…',
          validator: requiredField(
            'Describe the product (at least 20 characters).',
            min: 20,
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CountryField(
                label: 'Origin country',
                controller: _country,
                validator: requiredField('Enter the origin.', min: 2),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppTextField(
                label: 'Minimum order',
                optional: true,
                controller: _minOrder,
                hint: 'e.g. 20 MT',
              ),
            ),
          ],
        ),
        AppDropdownField<String>(
          label: 'Unit of trade',
          value: _unit,
          hint: 'Select a unit',
          items: {...TradeOptions.units, ?_existing?.unit}.toList(),
          itemLabel: (u) => u,
          onChanged: (v) => setState(() => _unit = v),
          validator: (v) => v == null ? 'Select a unit.' : null,
        ),
        Container(
          decoration: BoxDecoration(
            borderRadius: AppRadius.lgAll,
            border: Border.all(color: AppColors.border),
          ),
          child: SwitchListTile(
            value: _active,
            onChanged: busy ? null : (v) => setState(() => _active = v),
            title: Text('Visible to buyers', style: textTheme.titleSmall),
            subtitle: Text(
              _active
                  ? 'Shown in the marketplace and search.'
                  : 'Hidden. Only you can see it.',
              style: textTheme.bodySmall,
            ),
          ),
        ),
        Text(
          'Prices are not shown on U-TRADE listings. Buyers contact you for '
          'a quotation.',
          style: textTheme.bodySmall,
        ),
      ],
    );
  }
}
