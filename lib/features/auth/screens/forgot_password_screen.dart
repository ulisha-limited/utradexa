import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/providers/firebase_provider.dart';
import '../../../data/repositories/auth_repository.dart';
import '../auth_form_mixin.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    final ok = await runAuth(
      () => ref.read(authRepositoryProvider).sendPasswordResetEmail(email),
    );
    if (ok && mounted) setState(() => _sentTo = email);
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(firebaseReadyProvider);

    return AuthScaffold(
      title: 'Reset your password',
      subtitle:
          'Enter the email you use for U-TRADE and we\'ll send you a '
          'link to choose a new password.',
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
            if (_sentTo != null) ...[
              // Worded so it doesn't reveal whether the account exists.
              AuthMessageBanner(
                isError: false,
                message:
                    'If an account exists for $_sentTo, a reset link is on '
                    'its way. Check your inbox and spam folder.',
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            AuthTextField(
              label: 'Business email',
              controller: _email,
              hint: 'you@company.com',
              enabled: available && !busy,
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              validator: AuthValidators.email,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: AppSpacing.lg),
            AuthSubmitButton(
              label: _sentTo == null ? 'Send Reset Link' : 'Send Again',
              loading: busy,
              onPressed: available ? _submit : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: () => context.pop(),
              child: const Text('Back to sign in'),
            ),
          ],
        ),
      ),
    );
  }
}
