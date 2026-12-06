import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

/// Labelled text input used by all member forms.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.helper,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.sentences,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.optional = false,
    this.prefixIcon,
    this.autofillHints,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final int maxLines;
  final int? maxLength;
  final bool enabled;

  /// Shows "(optional)" after the label.
  final bool optional;
  final IconData? prefixIcon;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      optional: optional,
      child: TextFormField(
        controller: controller,
        enabled: enabled,
        validator: validator,
        keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
        textInputAction:
            textInputAction ??
            (maxLines > 1 ? TextInputAction.newline : TextInputAction.next),
        textCapitalization: textCapitalization,
        maxLines: maxLines,
        minLines: maxLines > 1 ? (maxLines < 3 ? maxLines : 3) : 1,
        maxLength: maxLength,
        autofillHints: autofillHints,
        onFieldSubmitted: onSubmitted,
        decoration: InputDecoration(
          hintText: hint,
          helperText: helper,
          helperMaxLines: 3,
          prefixIcon: prefixIcon == null
              ? null
              : Icon(prefixIcon, color: AppColors.textSecondary, size: 20),
        ),
      ),
    );
  }
}

/// Labelled dropdown.
class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.hint,
    this.validator,
    this.optional = false,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T?>? onChanged;
  final String? hint;
  final FormFieldValidator<T>? validator;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      optional: optional,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        validator: validator,
        onChanged: onChanged,
        hint: hint == null ? null : Text(hint!),
        borderRadius: AppRadius.mdAll,
        items: [
          for (final item in items)
            DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemLabel(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel({
    super.key,
    required this.label,
    required this.child,
    this.optional = false,
  });

  final String label;
  final Widget child;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            children: [
              if (optional)
                TextSpan(
                  text: '  (optional)',
                  style: textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          style: textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.xs),
        child,
      ],
    );
  }
}

/// Scrollable, width-constrained form page with a pinned bottom action.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.children,
    required this.action,
    this.formKey,
  });

  final String title;
  final List<Widget> children;
  final Widget action;
  final GlobalKey<FormState>? formKey;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Form(
        key: formKey,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, child) in children.indexed) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.md),
                          child,
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: action,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plain required-text validator.
FormFieldValidator<String> requiredField(String message, {int min = 1}) =>
    (value) => (value?.trim().length ?? 0) < min ? message : null;
