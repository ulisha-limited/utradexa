import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/motion.dart';

/// Three numbered steps explaining how buying requests work. Lays out in a
/// row on wide screens and a column on phones.
class HowRfqsWork extends StatelessWidget {
  const HowRfqsWork({super.key});

  static const _steps = [
    (
      Icons.edit_note_rounded,
      'Post what you need',
      'Product, quantity and destination. It takes a minute.',
    ),
    (
      Icons.request_quote_outlined,
      'Receive quotations',
      'Suppliers send prices and lead times, privately to you.',
    ),
    (
      Icons.handshake_outlined,
      'Compare and agree',
      'Accept the best offer and finalise details in Messages.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: AppRadius.xlAll,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primarySoft,
            AppColors.orangeSoft.withValues(alpha: 0.6),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How buying requests work', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 640;
              final items = [
                for (final (i, (icon, title, body)) in _steps.indexed)
                  FadeSlideIn(
                    index: i,
                    child: _Step(
                      number: i + 1,
                      icon: icon,
                      title: title,
                      body: body,
                    ),
                  ),
              ];
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (i, item) in items.indexed) ...[
                          if (i > 0) const SizedBox(width: AppSpacing.sm),
                          Expanded(child: item),
                        ],
                      ],
                    )
                  : Column(
                      children: [
                        for (final (i, item) in items.indexed) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.xs),
                          item,
                        ],
                      ],
                    );
            },
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.icon,
    required this.title,
    required this.body,
  });

  final int number;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppShadows.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Icon(icon, color: AppColors.primary, size: 22),
              ),
              Positioned(
                right: -6,
                top: -6,
                child: CircleAvatar(
                  radius: 9,
                  backgroundColor: AppColors.orange,
                  child: Text(
                    '$number',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navyBrand,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
