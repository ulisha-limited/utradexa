import 'package:material_ui/material_ui.dart';

import '../../models/supplier.dart';
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

/// Shows a business's verification status.
///
/// Only [VerificationStatus.verified] renders the green "Verified" treatment;
/// all other states render a neutral label so unverified businesses are
/// never presented as verified.
class VerificationBadge extends StatelessWidget {
  const VerificationBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final VerificationStatus status;

  /// Compact mode shows "Verified" / "Unverified" for tight layouts.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final verified = status == VerificationStatus.verified;
    final label = compact
        ? (verified
              ? 'Verified'
              : status == VerificationStatus.pending
              ? 'Pending'
              : 'Unverified')
        : status.label;

    final fg = verified ? AppColors.verified : AppColors.textSecondary;
    final bg = verified ? AppColors.verifiedSoft : AppColors.backgroundLight;
    final icon = switch (status) {
      VerificationStatus.verified => Icons.verified_rounded,
      VerificationStatus.pending => Icons.schedule_rounded,
      VerificationStatus.unverified => Icons.info_outline_rounded,
    };

    return Semantics(
      label: status.label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 6,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
