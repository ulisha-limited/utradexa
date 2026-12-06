import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_image.dart';
import '../../../models/buying_request.dart';
import '../../../models/conversation.dart';
import '../../../models/deal.dart';
import '../../deals/deal_providers.dart';
import '../../../models/product.dart';
import '../../../models/quote.dart';
import '../../../models/supplier.dart';
import '../../home/providers/home_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

class ProductsSection extends ConsumerWidget {
  const ProductsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = {
      for (final s
          in ref.watch(adminSuppliersProvider).value ?? const <Supplier>[])
        s.id: s.name,
    };
    return AdminAsync(
      value: ref.watch(adminProductsProvider),
      builder: (products) => AdminListView<Product>(
        items: products,
        emptyTitle: 'No products',
        searchText: (p) =>
            '${p.name} ${p.country} ${names[p.supplierId] ?? ''} ${p.description}',
        filters: {'Visible': (p) => p.isActive, 'Hidden': (p) => !p.isActive},
        itemBuilder: (context, p) => AdminTile(
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 52,
              child: AppImage(
                source: p.imageUrl,
                fallbackIcon: Icons.inventory_2_outlined,
              ),
            ),
          ),
          title: p.name,
          subtitle: [
            names[p.supplierId] ?? 'Unknown supplier',
            p.country,
            p.unit,
            'listed ${Formatters.date(p.createdAt)}',
          ].join(' · '),
          chips: [
            AdminChip(
              p.isActive ? 'Visible' : 'Hidden',
              color: p.isActive ? AppColors.verified : AppColors.textSecondary,
            ),
          ],
          actions: [
            AdminAction(
              p.isActive ? 'Hide' : 'Restore',
              onPressed: () =>
                  runAdminAction(
                    context,
                    ref,
                    (repo, by) => repo.setProductActive(by, p, !p.isActive),
                    done: p.isActive ? 'Product hidden' : 'Product restored',
                  ).then((ok) {
                    if (ok) ref.invalidate(productCatalogProvider);
                  }),
            ),
            AdminAction(
              'Delete',
              destructive: true,
              onPressed: () =>
                  runAdminAction(
                    context,
                    ref,
                    (repo, by) => repo.deleteProduct(by, p),
                    done: 'Product deleted',
                    confirm: 'Delete "${p.name}" permanently?',
                    confirmLabel: 'Delete',
                    destructive: true,
                  ).then((ok) {
                    if (ok) ref.invalidate(productCatalogProvider);
                  }),
            ),
          ],
        ),
      ),
    );
  }
}

class RequestsSection extends ConsumerWidget {
  const RequestsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoteCounts = <String, int>{};
    for (final q in ref.watch(adminQuotesProvider).value ?? const <Quote>[]) {
      quoteCounts[q.rfqId] = (quoteCounts[q.rfqId] ?? 0) + 1;
    }
    return AdminAsync(
      value: ref.watch(adminRequestsProvider),
      builder: (requests) => AdminListView<BuyingRequest>(
        items: requests,
        emptyTitle: 'No buying requests',
        searchText: (r) =>
            '${r.productName} ${r.buyerName ?? ''} ${r.destination} '
            '${r.buyerLocation}',
        filters: {'Open': (r) => r.isOpen, 'Closed': (r) => !r.isOpen},
        itemBuilder: (context, r) => AdminTile(
          title: r.productName,
          subtitle: [
            r.buyerName ?? 'Unknown buyer',
            r.quantity,
            'to ${r.destination}',
            'posted ${Formatters.date(r.postedAt)}',
            Formatters.count(quoteCounts[r.id] ?? 0, 'quotation'),
          ].join(' · '),
          chips: [
            AdminChip(
              r.status.label,
              color: r.isOpen ? AppColors.verified : AppColors.textSecondary,
            ),
          ],
          actions: [
            AdminAction(
              r.isOpen ? 'Close' : 'Reopen',
              onPressed: () =>
                  runAdminAction(
                    context,
                    ref,
                    (repo, by) => repo.setRequestStatus(
                      by,
                      r,
                      r.isOpen ? RequestStatus.closed : RequestStatus.open,
                    ),
                    done: r.isOpen ? 'Request closed' : 'Request reopened',
                  ).then((ok) {
                    if (ok) ref.invalidate(buyingRequestsProvider);
                  }),
            ),
            AdminAction(
              'Delete',
              destructive: true,
              onPressed: () =>
                  runAdminAction(
                    context,
                    ref,
                    (repo, by) => repo.deleteRequest(by, r),
                    done: 'Request deleted',
                    confirm: 'Delete the request for "${r.productName}"?',
                    confirmLabel: 'Delete',
                    destructive: true,
                  ).then((ok) {
                    if (ok) ref.invalidate(buyingRequestsProvider);
                  }),
            ),
          ],
        ),
      ),
    );
  }
}

class QuotationsSection extends ConsumerWidget {
  const QuotationsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(adminQuotesProvider),
      builder: (quotes) => AdminListView<Quote>(
        items: quotes,
        emptyTitle: 'No quotations',
        searchText: (q) => '${q.rfqTitle} ${q.supplierName} ${q.price}',
        filters: {
          for (final s in QuoteStatus.values)
            s.label: (Quote q) => q.status == s,
        },
        itemBuilder: (context, q) => AdminTile(
          title: '${q.supplierName} → ${q.rfqTitle}',
          subtitle: [
            q.price,
            q.leadTime,
            Formatters.date(q.createdAt),
          ].join(' · '),
          chips: [
            AdminChip(
              q.status.label,
              color: switch (q.status) {
                QuoteStatus.accepted => AppColors.verified,
                QuoteStatus.declined => AppColors.error,
                QuoteStatus.submitted => AppColors.primary,
              },
            ),
          ],
        ),
      ),
    );
  }
}

class DealsAdminSection extends ConsumerWidget {
  const DealsAdminSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(adminDealsProvider),
      builder: (deals) => AdminListView<Deal>(
        items: deals,
        emptyTitle: 'No deals yet',
        header: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Deals open when a buyer accepts a quotation. '
            '${deals.where((d) => d.isActive).length} in progress, '
            '${deals.where((d) => d.status == DealStatus.completed).length} '
            'completed.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        searchText: (d) => '${d.title} ${d.buyerName} ${d.supplierName}',
        filters: {
          for (final s in DealStatus.values) s.label: (Deal d) => d.status == s,
        },
        itemBuilder: (context, d) => AdminTile(
          title: '${d.supplierName} → ${d.buyerName}',
          subtitle: [
            d.title,
            d.price,
            'step ${d.stage.index + 1}/6: ${d.stage.label}',
            Formatters.date(d.updatedAt ?? d.createdAt),
          ].join(' · '),
          chips: [
            AdminChip(
              d.status.label,
              color: switch (d.status) {
                DealStatus.completed => AppColors.verified,
                DealStatus.cancelled => AppColors.error,
                DealStatus.active => AppColors.primary,
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ConversationsSection extends ConsumerWidget {
  const ConversationsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminAsync(
      value: ref.watch(adminConversationsProvider),
      builder: (items) => AdminListView<Conversation>(
        items: items,
        emptyTitle: 'No conversations',
        header: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Activity overview only. Message contents are private between '
            'the two members and are not visible to admins.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        searchText: (c) => '${c.names.values.join(' ')} ${c.subject ?? ''}',
        itemBuilder: (context, c) => AdminTile(
          title: c.names.values.join(' ↔ '),
          subtitle: [
            if (c.subject != null) c.subject!,
            'last activity ${Formatters.date(c.updatedAt)}',
          ].join(' · '),
        ),
      ),
    );
  }
}
