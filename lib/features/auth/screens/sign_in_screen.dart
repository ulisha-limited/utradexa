import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/providers/firebase_provider.dart';
import '../../../core/router/app_routes.dart';
import '../../../data/repositories/auth_repository.dart';
import '../auth_form_mixin.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.redirectTo});

  /// In-app path to open after signing in (defaults to Home).
  final String? redirectTo;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _googleBusy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await runAuth(
      () => ref
          .read(authRepositoryProvider)
          .signInWithEmail(email: _email.text, password: _password.text),
    );
    if (ok) await finishSignIn(widget.redirectTo);
  }

  Future<void> _google() async {
    setState(() => _googleBusy = true);
    var signedIn = false;
    final ok = await runAuth(() async {
      signedIn =
          await ref.read(authRepositoryProvider).signInWithGoogle() != null;
    });
    if (mounted) setState(() => _googleBusy = false);
    if (ok && signedIn) await finishSignIn(widget.redirectTo);
  }

  void _openSignUp() {
    final from = widget.redirectTo;
    context.pushReplacement(
      from == null ? AppRoutes.signUp : '${AppRoutes.signUp}?from=$from',
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(firebaseReadyProvider);
    final enabled = available && !busy;
    final textTheme = Theme.of(context).textTheme;

    return AuthScaffold(
      title: 'Welcome back',
      subtitle:
          'Sign in to manage quotations, messages and your business '
          'profile.',
      footer: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('New to U-TRADE?', style: textTheme.bodyMedium),
              TextButton(
                onPressed: busy ? null : _openSignUp,
                child: const Text('Create an account'),
              ),
            ],
          ),
          TextButton(
            onPressed: busy ? null : () => finishSignIn(null),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Explore as Guest'),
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
                validator: AuthValidators.passwordRequired,
                onSubmitted: (_) => _submit(),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: busy
                      ? null
                      : () => context.push(
                          _email.text.trim().isEmpty
                              ? AppRoutes.forgotPassword
                              : '${AppRoutes.forgotPassword}'
                                    '?email=${Uri.encodeQueryComponent(_email.text.trim())}',
                        ),
                  child: const Text('Forgot password?'),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              AuthSubmitButton(
                label: 'Sign In',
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
            ],
          ),
        ),
      ),
    );
  }
}
