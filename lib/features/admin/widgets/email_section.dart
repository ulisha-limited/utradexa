import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_form.dart';
import '../../../data/repositories/mail_settings_repository.dart';
import '../../../data/repositories/trade_repository.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

/// Email notifications: members get an email when someone messages them
/// (at most once per conversation every 30 minutes) and when their
/// verification is decided. Works with any SMTP provider.
class EmailSection extends ConsumerWidget {
  const EmailSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminAsync(
    value: ref.watch(mailSettingsProvider),
    builder: (s) => _EmailForm(key: ValueKey(s.hasPassword), settings: s),
  );
}

/// Common providers: host, port, SSL.
const _presets = [
  ('Gmail / Google Workspace', 'smtp.gmail.com', 465, true),
  ('Zoho Mail', 'smtp.zoho.com', 465, true),
  ('Brevo', 'smtp-relay.brevo.com', 587, false),
  ('SendGrid', 'smtp.sendgrid.net', 465, true),
  ('Mailgun', 'smtp.mailgun.org', 587, false),
];

class _EmailForm extends ConsumerStatefulWidget {
  const _EmailForm({super.key, required this.settings});

  final MailSettings settings;

  @override
  ConsumerState<_EmailForm> createState() => _EmailFormState();
}

class _EmailFormState extends ConsumerState<_EmailForm> {
  final _formKey = GlobalKey<FormState>();
  late bool _enabled = widget.settings.enabled;
  late bool _secure = widget.settings.secure;
  late final _host = TextEditingController(text: widget.settings.host);
  late final _port = TextEditingController(text: '${widget.settings.port}');
  late final _user = TextEditingController(text: widget.settings.user);
  final _password = TextEditingController();
  late final _fromName = TextEditingController(text: widget.settings.fromName);
  late final _fromEmail = TextEditingController(
    text: widget.settings.fromEmail,
  );
  late final _appUrl = TextEditingController(text: widget.settings.appUrl);
  bool _saving = false;
  bool _testing = false;

  @override
  void dispose() {
    for (final c in [
      _host,
      _port,
      _user,
      _password,
      _fromName,
      _fromEmail,
      _appUrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_enabled && !widget.settings.hasPassword && _password.text.isEmpty) {
      showAppSnackBar(context, 'Enter the SMTP password to switch email on.');
      return;
    }
    final by = ref.read(adminActorProvider);
    if (by == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(mailSettingsRepositoryProvider)
          .save(
            by,
            MailSettings(
              enabled: _enabled,
              host: _host.text,
              port: int.tryParse(_port.text.trim()) ?? 465,
              secure: _secure,
              user: _user.text,
              fromName: _fromName.text,
              fromEmail: _fromEmail.text,
              appUrl: _appUrl.text,
              hasPassword: widget.settings.hasPassword,
            ),
            password: _password.text,
          );
      _password.clear();
      if (mounted) showAppSnackBar(context, 'Email settings saved');
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      final to = await ref.read(mailSettingsRepositoryProvider).sendTest();
      if (mounted) showAppSnackBar(context, 'Test email sent to $to');
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    String? required(String? v) =>
        (v?.trim().isEmpty ?? true) && _enabled ? 'Required' : null;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Members get an email when someone messages them (at '
                    'most one per conversation every 30 minutes) and when '
                    'their verification is decided. Members can turn it off '
                    'under Notifications.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Send email notifications'),
                    subtitle: Text(
                      widget.settings.enabled
                          ? 'On'
                          : 'Off: members only get in-app and push alerts',
                    ),
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                  const Divider(),
                  Text('Mail server (SMTP)', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (name, host, port, secure) in _presets)
                        ActionChip(
                          label: Text(name),
                          onPressed: () => setState(() {
                            _host.text = host;
                            _port.text = '$port';
                            _secure = secure;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Gmail: use smtp.gmail.com, port 465 and an App Password '
                    '(Google Account → Security → App passwords), not your '
                    'normal password.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: AppTextField(
                          label: 'SMTP host',
                          controller: _host,
                          hint: 'smtp.gmail.com',
                          validator: required,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          label: 'Port',
                          controller: _port,
                          keyboardType: TextInputType.number,
                          validator: (v) =>
                              int.tryParse(v?.trim() ?? '') == null
                              ? 'Number'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('SSL/TLS connection'),
                    subtitle: const Text(
                      'On for port 465. Off for port 587 (STARTTLS).',
                    ),
                    value: _secure,
                    onChanged: (v) => setState(() => _secure = v),
                  ),
                  AppTextField(
                    label: 'Username',
                    controller: _user,
                    hint: 'usually your full email address',
                    validator: required,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Password / app password',
                    controller: _password,
                    hint: widget.settings.hasPassword
                        ? '•••••••• saved (leave blank to keep)'
                        : 'Enter the SMTP password',
                    optional: widget.settings.hasPassword,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Sender name',
                          controller: _fromName,
                          validator: required,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          label: 'Sender email',
                          controller: _fromEmail,
                          hint: 'no-reply@yourdomain.com',
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) =>
                              _enabled &&
                                  !RegExp(
                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                  ).hasMatch(v?.trim() ?? '')
                              ? 'Valid email'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'App link in emails',
                    controller: _appUrl,
                    hint: 'https://utradexa.web.app',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: _saving ? 'Saving…' : 'Save',
                          icon: Icons.save_outlined,
                          onPressed: _saving ? null : _save,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppButton(
                          label: _testing ? 'Sending…' : 'Send Test Email',
                          icon: Icons.outgoing_mail,
                          variant: AppButtonVariant.secondary,
                          onPressed: _testing || !widget.settings.hasPassword
                              ? null
                              : _test,
                        ),
                      ),
                    ],
                  ),
                  if (!widget.settings.hasPassword)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        'Save the settings first, then send a test email to '
                        'yourself.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
