import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/feedback.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/user_profile.dart';
import '../../auth/auth_form_mixin.dart';
import '../../auth/widgets/auth_widgets.dart';
import '../providers/account_providers.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen>
    with AuthFormMixin {
  final _formKey = GlobalKey<FormState>();
  late final UserProfile? _initial = ref.read(currentProfileProvider);
  late final _name = TextEditingController(text: _initial?.fullName);
  late final _company = TextEditingController(text: _initial?.companyName);
  late final _country = TextEditingController(text: _initial?.country);
  late final _phone = TextEditingController(text: _initial?.phone);

  @override
  void dispose() {
    for (final c in [_name, _company, _country, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final profile = _initial;
    if (profile == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    String? clean(String v) => v.trim().isEmpty ? null : v.trim();
    final ok = await runAuth(
      () => ref
          .read(tradeRepositoryProvider)
          .saveProfile(
            profile.copyWith(
              fullName: _name.text.trim(),
              country: _country.text.trim(),
              companyName: () => clean(_company.text),
              phone: () => clean(_phone.text),
            ),
          ),
    );
    if (!ok || !mounted) return;
    showAppSnackBar(context, 'Profile updated');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_initial == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Profile')),
        body: const Center(child: Text('Sign in to edit your profile.')),
      );
    }
    return FormPage(
      title: 'Edit Profile',
      formKey: _formKey,
      action: AuthSubmitButton(
        label: 'Save Changes',
        loading: busy,
        onPressed: _save,
      ),
      children: [
        if (errorMessage != null) AuthMessageBanner(message: errorMessage!),
        AppTextField(
          label: 'Full name',
          controller: _name,
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter your full name.', min: 2),
        ),
        AppTextField(
          label: 'Company name',
          optional: !_initial.isSupplier,
          controller: _company,
          textCapitalization: TextCapitalization.words,
          helper: _initial.isSupplier
              ? 'Your public company name is edited in Company Profile.'
              : null,
        ),
        CountryField(
          label: 'Country',
          controller: _country,
          validator: requiredField('Enter your country.', min: 2),
        ),
        AppTextField(
          label: 'Phone',
          optional: true,
          controller: _phone,
          keyboardType: TextInputType.phone,
          hint: '+234 800 000 0000',
          helper: 'Kept private. Never shown to other members.',
        ),
      ],
    );
  }
}
