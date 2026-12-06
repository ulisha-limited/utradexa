import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../providers/home_providers.dart';
import 'buying_request_card.dart';

/// The latest open buying requests from members.
class BuyingRequestsList extends ConsumerWidget {
  const BuyingRequestsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(buyingRequestsProvider);

    return Padding(
      padding: AppSpacing.pagePadding,
      child: requests.when(
        loading: () => const Pulse(
          child: Column(
            children: [
              SkeletonBox(height: 150, width: double.infinity, radius: 16),
              SizedBox(height: AppSpacing.sm),
              SkeletonBox(height: 150, width: double.infinity, radius: 16),
            ],
          ),
        ),
        error: (_, _) => ErrorStateView(
          message: 'Buying requests could not be loaded.',
          onRetry: () => ref.invalidate(buyingRequestsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.request_quote_outlined,
              title: 'No buying requests yet',
              message: 'New sourcing requests from buyers will appear here.',
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1–3 columns depending on the available width.
              LayoutBuilder(
                builder: (context, c) {
                  final columns = c.maxWidth >= 1100
                      ? 3
                      : c.maxWidth >= 700
                      ? 2
                      : 1;
                  final width =
                      (c.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
                  return Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final (i, request) in items.take(6).indexed)
                        SizedBox(
                          width: width,
                          child: FadeSlideIn(
                            index: i,
                            child: BuyingRequestCard(request: request),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
