import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/repositories/verification_repository.dart';
import '../../../models/product.dart';
import '../../../models/supplier.dart';
import '../../../models/verification.dart';
import '../../billing/billing_providers.dart' show urlOpenerProvider;
import '../../home/providers/home_providers.dart';
import '../../verification/verification_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

/// Supplier companies with their identity & business verification: review
/// submitted documents, approve, request changes, or revoke.
class VerificationSection extends ConsumerWidget {
  const VerificationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productCounts = <String, int>{};
    for (final p
        in ref.watch(adminProductsProvider).value ?? const <Product>[]) {
      productCounts[p.supplierId] = (productCounts[p.supplierId] ?? 0) + 1;
    }
    final requests = {
      for (final r
          in ref.watch(adminVerificationsProvider).value ??
              const <SupplierVerification>[])
        r.uid: r,
    };
    bool awaiting(Supplier s) =>
        requests[s.id]?.status == VerificationRequestStatus.submitted &&
        !s.isVerified;

    return AdminAsync(
      value: ref.watch(adminSuppliersProvider),
      builder: (all) {
        // Submissions waiting for review first.
        final suppliers = [...all]
          ..sort((a, b) => (awaiting(b) ? 1 : 0) - (awaiting(a) ? 1 : 0));
        return AdminListView<Supplier>(
          items: suppliers,
          emptyTitle: 'No supplier companies',
          header: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Suppliers can list products only after you approve their '
              'business registration and the representative\'s ID. '
              '${suppliers.where(awaiting).length} waiting for review.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          searchText: (s) =>
              '${s.name} ${s.country} ${requests[s.id]?.legalName ?? ''} '
              '${requests[s.id]?.registrationNumber ?? ''}',
          filters: {
            'Awaiting review': awaiting,
            'Verified': (s) => s.isVerified,
            'Needs changes': (s) =>
                requests[s.id]?.status == VerificationRequestStatus.rejected,
            'No documents': (s) => requests[s.id] == null && !s.isVerified,
          },
          itemBuilder: (context, s) {
            final r = requests[s.id];
            return AdminTile(
              title: s.name,
              subtitle: [
                if (r != null) '${r.legalName} · Reg. ${r.registrationNumber}',
                s.location,
                '${productCounts[s.id] ?? 0} products',
                if (r?.submittedAt != null)
                  'submitted ${Formatters.date(r!.submittedAt!)}'
                      '${r.attempts > 1 ? ' (attempt ${r.attempts})' : ''}',
              ].join(' · '),
              chips: [
                AdminChip(
                  s.isVerified
                      ? 'Verified'
                      : r == null
                      ? 'No documents'
                      : r.status.label,
                  color: s.isVerified
                      ? AppColors.verified
                      : r?.status == VerificationRequestStatus.submitted
                      ? AppColors.orange
                      : AppColors.error,
                ),
                if (r != null) AdminChip('${r.documents.length} files'),
              ],
              onTap: r == null ? null : () => _review(context, ref, s, r),
              actions: [
                if (r != null)
                  AdminAction(
                    awaiting(s) ? 'Review' : 'View documents',
                    primary: awaiting(s),
                    onPressed: () => _review(context, ref, s, r),
                  ),
                if (s.isVerified)
                  AdminAction(
                    'Revoke',
                    destructive: true,
                    onPressed: () =>
                        runAdminAction(
                          context,
                          ref,
                          (repo, by) => repo.setVerification(
                            by,
                            s,
                            VerificationStatus.unverified,
                          ),
                          done: '${s.name}: verification revoked',
                          confirm:
                              '${s.name} will lose the Verified badge and won\'t '
                              'be able to list new products.',
                          confirmLabel: 'Revoke',
                          destructive: true,
                        ).then((ok) {
                          if (ok) ref.invalidate(productCatalogProvider);
                        }),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  static Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    Supplier supplier,
    SupplierVerification request,
  ) async {
    final decision = await showDialog<_Decision>(
      context: context,
      builder: (_) => _ReviewDialog(supplier: supplier, request: request),
    );
    if (decision == null || !context.mounted) return;
    final repo = ref.read(verificationRepositoryProvider);
    final ok = await runAdminAction(
      context,
      ref,
      (_, by) => decision.approve
          ? repo.approve(by, request)
          : repo.reject(by, request, reason: decision.reason),
      done: decision.approve
          ? '${supplier.name} is now verified'
          : 'Changes requested from ${supplier.name}',
    );
    if (ok) ref.invalidate(productCatalogProvider);
  }
}

class _Decision {
  const _Decision.approve() : approve = true, reason = '';
  const _Decision.reject(this.reason) : approve = false;

  final bool approve;
  final String reason;
}

const _quickReasons = [
  'ID photo is blurred or cut off',
  'Selfie doesn\'t clearly show the face and ID',
  'Name on ID doesn\'t match the representative',
  'Registration certificate is missing or unreadable',
  'Business details don\'t match the certificate',
];

class _ReviewDialog extends ConsumerStatefulWidget {
  const _ReviewDialog({required this.supplier, required this.request});

  final Supplier supplier;
  final SupplierVerification request;

  @override
  ConsumerState<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends ConsumerState<_ReviewDialog> {
  final _reason = TextEditingController();
  bool _rejecting = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final textTheme = Theme.of(context).textTheme;
    final canDecide =
        r.status == VerificationRequestStatus.submitted &&
        !widget.supplier.isVerified;
    final missing = SupplierVerification.requiredFor(
      r.idType,
    ).where((k) => !r.documents.containsKey(k));

    Widget field(String k, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 150, child: Text(k, style: textTheme.bodySmall)),
          Expanded(
            child: SelectableText(
              v.isEmpty ? '—' : v,
              style: textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );

    return AlertDialog(
      title: Text('Verify ${widget.supplier.name}'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              field('Registered name', r.legalName),
              field('Registration no.', r.registrationNumber),
              field('Tax ID', r.taxId),
              field('Address', '${r.address}, ${r.country}'),
              field(
                'Representative',
                '${r.representativeName} · ${r.representativeRole}',
              ),
              field('ID type', r.idType.label),
              field(
                'Company profile',
                '${widget.supplier.name} · ${widget.supplier.location}',
              ),
              if (missing.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Missing: ${missing.map((k) => k.label).join(', ')}',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Text('Documents', style: textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final e in r.documents.entries)
                    _DocPreview(
                      label: e.key.label,
                      doc: e.value,
                      onOpen: () => ref.read(urlOpenerProvider)(
                        Uri.parse(e.value.url),
                        sameTab: false,
                      ),
                    ),
                ],
              ),
              if ((r.rejectionReason ?? '').isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Previous note: ${r.rejectionReason}',
                  style: textTheme.bodySmall,
                ),
              ],
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                child: _rejecting
                    ? Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'What should the supplier fix?',
                              style: textTheme.titleSmall,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final q in _quickReasons)
                                  ActionChip(
                                    label: Text(q),
                                    onPressed: () =>
                                        setState(() => _reason.text = q),
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            TextField(
                              controller: _reason,
                              maxLines: 2,
                              maxLength: 300,
                              decoration: const InputDecoration(
                                hintText: 'Note shown to the supplier',
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (canDecide && !_rejecting)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => setState(() => _rejecting = true),
            child: const Text('Request changes'),
          ),
        if (canDecide && _rejecting)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              final reason = _reason.text.trim();
              if (reason.isEmpty) return;
              Navigator.of(context).pop(_Decision.reject(reason));
            },
            child: const Text('Send to supplier'),
          ),
        if (canDecide && !_rejecting)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.verified),
            onPressed: missing.isEmpty
                ? () => Navigator.of(context).pop(const _Decision.approve())
                : null,
            icon: const Icon(Icons.verified_rounded, size: 18),
            label: const Text('Approve'),
          ),
      ],
    );
  }
}

class _DocPreview extends StatelessWidget {
  const _DocPreview({
    required this.label,
    required this.doc,
    required this.onOpen,
  });

  final String label;
  final VerificationDoc doc;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      child: Material(
        color: AppColors.backgroundLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 96,
                child: doc.isImage
                    ? Image.network(
                        doc.url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      )
                    : Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 40,
                        color: AppColors.error,
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
