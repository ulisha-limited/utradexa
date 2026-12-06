import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/trade_options.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/user_profile.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/providers/auth_providers.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../../notifications/providers/notification_providers.dart';
import '../account_service.dart';
import '../widgets/role_selector.dart';

/// Shown once for accounts without a profile (e.g. first Google sign-in):
/// choose buyer or supplier and add basic company details.
class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({
    super.key,
    this.initialRole = UserRole.buyer,
    this.redirectTo,
  });

  final UserRole initialRole;
  final String? redirectTo;

  @override
  ConsumerState<CompleteProfileScreen> createState() =>
      _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends ConsumerState<CompleteProfileScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: ref.read(currentUserProvider)?.displayName,
  );
  final _company = TextEditingController();
  final _country = TextEditingController();
  late UserRole _role = widget.initialRole;
  String? _businessType;

  bool get _isSupplier => _role == UserRole.supplier;

  @override
  void dispose() {
    _name.dispose();
    _company.dispose();
    _country.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final user = ref.read(currentUserProvider);
    if (user == null) {
      context.go(AppRoutes.login);
      return;
    }
    final ok = await runAuth(
      () => saveMemberProfile(
        ref.read(tradeRepositoryProvider),
        uid: user.uid,
        email: user.email ?? '',
        role: _role,
        fullName: _name.text,
        country: _country.text,
        companyName: _company.text,
        businessType: _businessType,
      ),
    );
    if (ok) {
      await finishSignIn(
        widget.redirectTo ?? (_isSupplier ? AppRoutes.products : null),
      );
    }
  }

  Future<void> _signOut() async {
    await signOutMember(ref);
    if (mounted) context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(currentUserProvider.select((u) => u?.email));
    return PopScope(
      canPop: false,
      child: AuthScaffold(
        title: 'Complete your profile',
        subtitle:
            'Tell us how you\'ll use U-TRADE${email == null ? '' : ' ($email)'}. '
            'You can update these details later.',
        footer: Center(
          child: TextButton(
            onPressed: busy ? null : _signOut,
            child: const Text('Sign out'),
          ),
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (errorMessage != null) ...[
                AuthMessageBanner(message: errorMessage!),
                const SizedBox(height: AppSpacing.md),
              ],
              RoleSelector(
                value: _role,
                enabled: !busy,
                onChanged: (r) => setState(() => _role = r),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppTextField(
                label: 'Full name',
                controller: _name,
                enabled: !busy,
                prefixIcon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                validator: requiredField('Enter your full name.', min: 2),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Company name',
                optional: !_isSupplier,
                controller: _company,
                enabled: !busy,
                prefixIcon: Icons.business_outlined,
                textCapitalization: TextCapitalization.words,
                validator: _isSupplier
                    ? requiredField('Enter your company name.', min: 2)
                    : null,
              ),
              if (_isSupplier) ...[
                const SizedBox(height: AppSpacing.md),
                AppDropdownField<String>(
                  label: 'Business type',
                  value: _businessType,
                  hint: 'Select your business type',
                  items: TradeOptions.businessTypes,
                  itemLabel: (t) => t,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => _businessType = v),
                  validator: (v) =>
                      v == null ? 'Select your business type.' : null,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              CountryField(
                label: 'Country',
                controller: _country,
                enabled: !busy,
                validator: requiredField('Enter your country.', min: 2),
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthSubmitButton(
                label: 'Continue',
                loading: busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
