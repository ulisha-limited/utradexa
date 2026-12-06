import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../models/user_profile.dart';

/// Two large cards: "I want to buy" / "I want to sell".
class RoleSelector extends StatelessWidget {
  const RoleSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final UserRole value;
  final ValueChanged<UserRole> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Account type',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _RoleCard(
              icon: Icons.shopping_bag_outlined,
              title: 'Buyer',
              subtitle: 'Source products and request quotes',
              selected: value == UserRole.buyer,
              onTap: enabled ? () => onChanged(UserRole.buyer) : null,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _RoleCard(
              icon: Icons.storefront_outlined,
              title: 'Supplier',
              subtitle: 'List products and answer buyers',
              selected: value == UserRole.supplier,
              onTap: enabled ? () => onChanged(UserRole.supplier) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title account. $subtitle',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.lgAll,
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: AppRadius.lgAll,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                    const Spacer(),
                    Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 20,
                      color: selected ? AppColors.primary : AppColors.border,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(title, style: textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
