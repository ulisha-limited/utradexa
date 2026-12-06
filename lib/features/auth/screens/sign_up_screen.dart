import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/trade_options.dart';
import '../../../core/providers/firebase_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/user_profile.dart';
import '../../account/account_service.dart';
import '../../account/widgets/role_selector.dart';
import '../auth_form_mixin.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({
    super.key,
    this.redirectTo,
    this.initialRole = UserRole.buyer,
  });

  final String? redirectTo;
  final UserRole initialRole;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _company = TextEditingController();
  final _country = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late UserRole _role = widget.initialRole;
  String? _businessType;
  bool _googleBusy = false;

  bool get _isSupplier => _role == UserRole.supplier;

  @override
  void dispose() {
    for (final c in [_name, _company, _country, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await runAuth(() async {
      final user = await ref
          .read(authRepositoryProvider)
          .signUpWithEmail(
            fullName: _name.text,
            email: _email.text,
            password: _password.text,
          );
      await saveMemberProfile(
        ref.read(tradeRepositoryProvider),
        uid: user.uid,
        email: user.email ?? _email.text.trim(),
        role: _role,
        fullName: _name.text,
        country: _country.text,
        companyName: _company.text,
        businessType: _businessType,
      );
    });
    if (!ok || !mounted) return;
    showAppSnackBar(
      context,
      'Welcome to U-TRADE! Check ${_email.text.trim()} to verify your email.',
      icon: Icons.mark_email_unread_outlined,
    );
    await finishSignIn(
      widget.redirectTo ?? (_isSupplier ? AppRoutes.products : null),
    );
  }

  Future<void> _google() async {
    setState(() => _googleBusy = true);
    var signedIn = false;
    final ok = await runAuth(() async {
      signedIn =
          await ref.read(authRepositoryProvider).signInWithGoogle() != null;
    });
    if (mounted) setState(() => _googleBusy = false);
    if (!ok || !signedIn || !mounted) return;
    // New Google accounts still need a role and company details; existing
    // members are sent on from the profile screen automatically.
    final from = widget.redirectTo;
    context.go(
      '${AppRoutes.completeProfile}?role=${_role.name}'
      '${from == null ? '' : '&from=$from'}',
    );
  }

  void _openSignIn() {
    final from = widget.redirectTo;
    context.pushReplacement(
      from == null ? AppRoutes.login : '${AppRoutes.login}?from=$from',
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(firebaseReadyProvider);
    final enabled = available && !busy;

    return AuthScaffold(
      title: 'Create your account',
      subtitle:
          'Join U-TRADE to source products, request quotations and connect '
          'with businesses worldwide.',
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Already have an account?',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          TextButton(
            onPressed: busy ? null : _openSignIn,
            child: const Text('Sign in'),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!available) ...[
                AuthMessageBanner(message: AuthException.notConfigured.message),
                const SizedBox(height: AppSpacing.md),
              ],
              if (errorMessage != null) ...[
                AuthMessageBanner(message: errorMessage!),
                const SizedBox(height: AppSpacing.md),
              ],
              Text(
                'I want to join as a',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              RoleSelector(
                value: _role,
                enabled: enabled,
                onChanged: (role) => setState(() => _role = role),
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthTextField(
                label: 'Full name',
                controller: _name,
                hint: 'e.g. Amara Okafor',
                enabled: enabled,
                prefixIcon: Icons.person_outline_rounded,
                keyboardType: TextInputType.name,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: AuthValidators.fullName,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                label: 'Company name',
                optional: !_isSupplier,
                controller: _company,
                hint: 'e.g. Okafor Agro Exports Ltd',
                enabled: enabled,
                prefixIcon: Icons.business_outlined,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.organizationName],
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
                  onChanged: enabled
                      ? (v) => setState(() => _businessType = v)
                      : null,
                  validator: (v) =>
                      v == null ? 'Select your business type.' : null,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              CountryField(
                label: 'Country',
                controller: _country,
                enabled: enabled,
                validator: requiredField('Enter your country.', min: 2),
              ),
              const SizedBox(height: AppSpacing.md),
              AuthTextField(
                label: 'Business email',
                controller: _email,
                hint: 'you@company.com',
                enabled: enabled,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: AuthValidators.email,
              ),
              const SizedBox(height: AppSpacing.md),
              PasswordField(
                controller: _password,
                enabled: enabled,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                helperText:
                    'At least ${AuthValidators.minPasswordLength} characters, '
                    'with a letter and a number.',
                validator: AuthValidators.newPassword,
              ),
              const SizedBox(height: AppSpacing.md),
              PasswordField(
                label: 'Confirm password',
                controller: _confirm,
                enabled: enabled,
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) => (v ?? '').isEmpty
                    ? 'Re-enter your password.'
                    : v != _password.text
                    ? 'Passwords don\'t match.'
                    : null,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthSubmitButton(
                label: _isSupplier
                    ? 'Create Supplier Account'
                    : 'Create Buyer Account',
                loading: busy && !_googleBusy,
                onPressed: available ? _submit : null,
              ),
              const SizedBox(height: AppSpacing.md),
              const OrDivider(),
              const SizedBox(height: AppSpacing.md),
              GoogleSignInButton(
                loading: _googleBusy,
                onPressed: enabled ? _google : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                _isSupplier
                    ? 'New supplier companies start as "Verification '
                          'Pending" until U-TRADE reviews them. We\'ll also '
                          'send a link to confirm your email.'
                    : 'We\'ll send a link to confirm your email address.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
