import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../constants/app_strings.dart';
import '../router/app_routes.dart';
import '../../features/verification/verification_providers.dart';
import 'brand_logo.dart';
import 'responsive.dart';

/// Website-style footer, shown on tablet and desktop layouts.
class SiteFooter extends ConsumerWidget {
  const SiteFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(sellerStageProvider);
    final textTheme = Theme.of(context).textTheme;
    final light = textTheme.bodySmall?.copyWith(color: Colors.white70);

    Widget column(String title, List<(String, String)> links) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: textTheme.titleSmall?.copyWith(color: Colors.white)),
        const SizedBox(height: AppSpacing.sm),
        for (final (label, route) in links)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: InkWell(
              onTap: () =>
                  route.startsWith('/home') ||
                      route.startsWith('/products') ||
                      route.startsWith('/rfqs')
                  ? context.go(route)
                  : context.push(route),
              child: Text(label, style: light),
            ),
          ),
      ],
    );

    final brand = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandLogo(markSize: 34, onDark: true),
        const SizedBox(height: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            'The global B2B marketplace connecting verified suppliers and '
            'serious buyers across Africa and the world.',
            style: light,
          ),
        ),
      ],
    );
    final links = [
      column('Marketplace', const [
        ('Browse products', AppRoutes.products),
        ('Buying requests', AppRoutes.rfqs),
        ('Plans & pricing', AppRoutes.plans),
      ]),
      column('For suppliers', [
        // Suppliers never get the sign-up link again.
        if (stage == null || stage == SellerStage.notSupplier)
          ('Become a supplier', AppRoutes.becomeSupplier)
        else
          ('Company profile', AppRoutes.companyProfile),
        if (stage == SellerStage.verified)
          ('List a product', AppRoutes.newProduct),
        (
          stage == SellerStage.verified
              ? 'Verification status'
              : 'Get verified',
          AppRoutes.verification,
        ),
      ]),
    ];

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.lg),
      decoration: const BoxDecoration(
        color: AppColors.navyBrand,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        pageGutter(context).left,
        AppSpacing.xl,
        pageGutter(context).right,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (context.isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: brand),
                for (final l in links) Expanded(child: l),
              ],
            )
          else ...[
            brand,
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final l in links) Expanded(child: l)],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          const Divider(color: Colors.white24),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '© ${DateTime.now().year} ${AppStrings.owner}. '
            '${AppStrings.tagline}',
            style: light,
          ),
        ],
      ),
    );
  }
}
