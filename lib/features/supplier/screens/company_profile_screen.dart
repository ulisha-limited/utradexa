import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/trade_options.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../core/widgets/verification_badge.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/supplier.dart';
import '../../../models/user_profile.dart';
import '../../account/providers/account_providers.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../../home/providers/home_providers.dart';

/// Create or edit the public company profile. For a buyer, saving also
/// switches the account to a supplier account.
class CompanyProfileScreen extends ConsumerWidget {
  const CompanyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Wait for the existing company (if any) so the form opens pre-filled.
    return ref
        .watch(mySupplierProvider)
        .when(
          data: (supplier) => _CompanyForm(existing: supplier),
          error: (_, _) => const _CompanyForm(existing: null),
          loading: () => Scaffold(
            appBar: AppBar(title: const Text('Company Profile')),
            body: const Center(child: CircularProgressIndicator()),
          ),
        );
  }
}

class _CompanyForm extends ConsumerStatefulWidget {
  const _CompanyForm({required this.existing});

  final Supplier? existing;

  @override
  ConsumerState<_CompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends ConsumerState<_CompanyForm> with AuthFormMixin {
  static const _maxCategories = 5;

  final _formKey = GlobalKey<FormState>();
  late final UserProfile? _profile = ref.read(currentProfileProvider);
  late final Supplier? _existing = widget.existing;

  late final _name = TextEditingController(
    text: _existing?.name ?? _profile?.companyName,
  );
  late final _country = TextEditingController(
    text: _existing?.country ?? _profile?.country,
  );
  late final _city = TextEditingController(text: _existing?.city);
  late final _description = TextEditingController(text: _existing?.description);
  late final _website = TextEditingController(text: _existing?.website);
  late final _year = TextEditingController(
    text: _existing?.yearEstablished?.toString(),
  );
  late String? _businessType = _existing?.businessType;
  late final Set<String> _categories = {...?_existing?.categoryIds};

  bool get _isNew => _existing == null || !(_profile?.isSupplier ?? false);

  @override
  void dispose() {
    for (final c in [_name, _country, _city, _description, _website, _year]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final profile = _profile;
    if (profile == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    String? clean(String v) => v.trim().isEmpty ? null : v.trim();
    final trade = ref.read(tradeRepositoryProvider);

    final ok = await runAuth(() async {
      await trade.saveSupplier(
        Supplier(
          id: profile.uid,
          name: _name.text.trim(),
          country: _country.text.trim(),
          verificationStatus:
              _existing?.verificationStatus ?? VerificationStatus.unverified,
          businessType: _businessType,
          city: clean(_city.text),
          description: clean(_description.text),
          website: clean(_website.text),
          yearEstablished: int.tryParse(_year.text.trim()),
          categoryIds: _categories.toList(),
        ),
      );
      if (!profile.isSupplier) {
        await trade.saveProfile(
          profile.copyWith(
            role: UserRole.supplier,
            companyName: () => _name.text.trim(),
          ),
        );
      }
    });
    if (!ok || !mounted) return;
    ref.invalidate(productCatalogProvider);
    if (_isNew) {
      showAppSnackBar(
        context,
        'Company created. Next, verify your business to start listing.',
        icon: Icons.storefront_rounded,
      );
      context.go(AppRoutes.products);
      unawaited(context.push(AppRoutes.verification));
    } else {
      showAppSnackBar(context, 'Company profile saved');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (_profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Company Profile')),
        body: const Center(child: Text('Sign in to manage a company.')),
      );
    }
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final thisYear = DateTime.now().year;

    return FormPage(
      title: _isNew ? 'Set Up Your Company' : 'Company Profile',
      formKey: _formKey,
      action: AuthSubmitButton(
        label: _isNew ? 'Create Supplier Account' : 'Save Changes',
        loading: busy,
        onPressed: _save,
      ),
      children: [
        if (errorMessage != null) AuthMessageBanner(message: errorMessage!),
        if (_existing != null)
          Row(
            children: [
              VerificationBadge(status: _existing.verificationStatus),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  _existing.isVerified
                      ? 'Verified by U-TRADE.'
                      : 'Verify your business (ID + registration '
                            'certificate) to list products.',
                  style: textTheme.bodySmall,
                ),
              ),
            ],
          )
        else
          Text(
            'This is what buyers see on your listings and quotations. '
            'Next, you\'ll verify your business so you can list products.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        AppTextField(
          label: 'Company name',
          controller: _name,
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter your company name.', min: 2),
        ),
        AppDropdownField<String>(
          label: 'Business type',
          value: _businessType,
          hint: 'Select your business type',
          items: TradeOptions.businessTypes,
          itemLabel: (t) => t,
          onChanged: (v) => setState(() => _businessType = v),
          validator: (v) => v == null ? 'Select your business type.' : null,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CountryField(
                label: 'Country',
                controller: _country,
                validator: requiredField('Enter your country.', min: 2),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppTextField(
                label: 'City',
                optional: true,
                controller: _city,
                textCapitalization: TextCapitalization.words,
              ),
            ),
          ],
        ),
        AppTextField(
          label: 'About the company',
          optional: true,
          controller: _description,
          maxLines: 5,
          maxLength: 2000,
          hint: 'What you produce or trade, capacity, certifications…',
        ),
        FieldLabel(
          label: 'Categories (up to $_maxCategories)',
          optional: true,
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final c in categories)
                FilterChip(
                  label: Text(c.name),
                  selected: _categories.contains(c.id),
                  labelStyle: textTheme.labelMedium?.copyWith(
                    color: _categories.contains(c.id)
                        ? Colors.white
                        : AppColors.textPrimary,
                  ),
                  onSelected: (on) => setState(() {
                    if (!on) {
                      _categories.remove(c.id);
                    } else if (_categories.length < _maxCategories) {
                      _categories.add(c.id);
                    } else {
                      showAppSnackBar(
                        context,
                        'Choose up to $_maxCategories categories.',
                      );
                    }
                  }),
                ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppTextField(
                label: 'Year established',
                optional: true,
                controller: _year,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  final y = int.tryParse(t);
                  return (y == null || y < 1800 || y > thisYear)
                      ? 'Enter a valid year.'
                      : null;
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppTextField(
                label: 'Website',
                optional: true,
                controller: _website,
                keyboardType: TextInputType.url,
                textCapitalization: TextCapitalization.none,
                hint: 'www.example.com',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
