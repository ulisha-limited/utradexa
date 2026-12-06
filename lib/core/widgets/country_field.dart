import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../constants/countries.dart';
import 'app_form.dart';

/// A form field for choosing a country from a searchable list. Stores the
/// country name in [controller] (so it works with existing form code).
class CountryField extends StatelessWidget {
  const CountryField({
    super.key,
    required this.label,
    required this.controller,
    this.hint = 'Select a country',
    this.validator,
    this.enabled = true,
    this.optional = false,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final FormFieldValidator<String>? validator;
  final bool enabled;
  final bool optional;

  Future<void> _pick(BuildContext context) async {
    final picked = await showCountryPicker(
      context,
      title: label,
      selected: controller.text,
    );
    if (picked != null) controller.text = picked;
  }

  @override
  Widget build(BuildContext context) {
    return FieldLabel(
      label: label,
      optional: optional,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final code = Countries.codeFor(value.text);
          return TextFormField(
            controller: controller,
            readOnly: true,
            enabled: enabled,
            validator: validator,
            onTap: enabled ? () => _pick(context) : null,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: code == null
                  ? Icon(
                      Icons.public_rounded,
                      color: AppColors.textSecondary,
                      size: 20,
                    )
                  : SizedBox(
                      width: 48,
                      child: Center(
                        child: Text(
                          Countries.flag(code),
                          style: const TextStyle(fontSize: 20),
                        ),
                      ),
                    ),
              suffixIcon: Icon(
                Icons.expand_more_rounded,
                color: AppColors.textSecondary,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Searchable country list. Bottom sheet on phones, dialog on wide screens.
/// Returns the chosen country name.
Future<String?> showCountryPicker(
  BuildContext context, {
  String title = 'Country',
  String? selected,
}) {
  final sheet = _CountryList(title: title, selected: selected);
  if (MediaQuery.sizeOf(context).width >= 700) {
    return showDialog<String>(
      context: context,
      builder: (_) =>
          Dialog(child: SizedBox(width: 440, height: 560, child: sheet)),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SizedBox(
      height: MediaQuery.sizeOf(sheetContext).height * 0.85,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: sheet,
      ),
    ),
  );
}

class _CountryList extends StatefulWidget {
  const _CountryList({required this.title, this.selected});

  final String title;
  final String? selected;

  @override
  State<_CountryList> createState() => _CountryListState();
}

class _CountryListState extends State<_CountryList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final q = _query.trim().toLowerCase();
    final all = Countries.all.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final matches = all
        .where(
          (e) =>
              q.isEmpty ||
              e.value.toLowerCase().contains(q) ||
              e.key.toLowerCase() == q,
        )
        .toList();
    final popular = q.isEmpty
        ? [
            for (final code in Countries.popularCountryCodes)
              MapEntry(code, Countries.all[code]!),
          ]
        : const <MapEntry<String, String>>[];

    Widget row(MapEntry<String, String> e) {
      final selected = e.value == widget.selected;
      return ListTile(
        dense: true,
        selected: selected,
        selectedTileColor: AppColors.primarySoft,
        leading: Text(
          Countries.flag(e.key),
          style: const TextStyle(fontSize: 22),
        ),
        title: Text(e.value, style: textTheme.bodyLarge),
        trailing: selected
            ? Icon(Icons.check_rounded, color: AppColors.primary)
            : null,
        onTap: () => Navigator.of(context).pop(e.value),
      );
    }

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xxs,
      ),
      child: Text(
        text.toUpperCase(),
        style: textTheme.labelSmall?.copyWith(
          color: AppColors.textSecondary,
          letterSpacing: 1,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: textTheme.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search countries',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? Center(
                  child: Text(
                    'No country matches "$_query"',
                    style: textTheme.bodyMedium,
                  ),
                )
              : ListView(
                  children: [
                    if (popular.isNotEmpty) ...[
                      heading('Popular'),
                      for (final e in popular) row(e),
                      heading('All countries'),
                    ],
                    for (final e in matches) row(e),
                  ],
                ),
        ),
      ],
    );
  }
}
