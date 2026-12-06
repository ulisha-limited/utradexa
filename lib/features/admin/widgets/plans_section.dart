import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_form.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/plan.dart';
import '../../account/providers/plan_providers.dart';
import '../providers/admin_providers.dart';
import 'admin_common.dart';

/// Plans exactly as stored (no defaults substituted), for management.
final storedPlansProvider = StreamProvider<List<Plan>>(
  (ref) => ref.watch(tradeRepositoryProvider).watchPlans(),
);

class PlansSection extends ConsumerWidget {
  const PlansSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final requests =
        ref.watch(adminPlanRequestsProvider).value ?? const <PlanRequest>[];
    final pending = requests
        .where((r) => r.status == PlanRequestStatus.pending)
        .toList();

    return AdminAsync(
      value: ref.watch(storedPlansProvider),
      builder: (plans) => ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text('Upgrade requests', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          if (pending.isEmpty)
            Text('No pending requests.', style: textTheme.bodySmall)
          else
            for (final r in pending) ...[
              _RequestTile(request: r),
              const SizedBox(height: AppSpacing.xs),
            ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(child: Text('Plans', style: textTheme.titleMedium)),
              AppButton(
                label: 'New Plan',
                icon: Icons.add_rounded,
                size: AppButtonSize.small,
                onPressed: () => showPlanEditor(context, null),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (plans.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.orangeSoft,
                borderRadius: AppRadius.lgAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No plans saved yet', style: textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    'Members currently see the built-in Free, Pro and '
                    'Premium defaults. Save them to Firestore to edit them.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label: 'Create Default Plans',
                    size: AppButtonSize.small,
                    onPressed: () => runAdminAction(
                      context,
                      ref,
                      (repo, by) => repo.seedDefaultPlans(by),
                      done: 'Free, Pro and Premium plans created',
                    ),
                  ),
                ],
              ),
            )
          else
            for (final p in plans) ...[
              AdminTile(
                title: '${p.name} · ${p.displayPrice}',
                subtitle: [
                  Plan.limitLabel(p.maxProducts, 'products'),
                  Plan.limitLabel(p.maxQuotesPerMonth, 'quotes / month'),
                  Plan.limitLabel(p.maxProductsPerMonth, 'uploads / month'),
                  Plan.limitLabel(
                    p.maxNewContactsPerWeek,
                    'new sellers / week',
                  ),
                  if (p.description.isNotEmpty) p.description,
                ].join(' · '),
                chips: [
                  if (!p.isActive)
                    AdminChip('Hidden', color: AppColors.textSecondary),
                  if (p.priorityListing) const AdminChip('Priority listing'),
                  if (p.featuredBadge)
                    const AdminChip('Featured badge', color: AppColors.orange),
                  AdminChip('id: ${p.id}', color: AppColors.navy),
                ],
                actions: [
                  AdminAction(
                    'Edit',
                    onPressed: () => showPlanEditor(context, p),
                  ),
                  if (p.id != Plan.freeId)
                    AdminAction(
                      'Delete',
                      destructive: true,
                      onPressed: () => runAdminAction(
                        context,
                        ref,
                        (repo, by) => repo.deletePlan(by, p),
                        done: '${p.name} deleted',
                        confirm:
                            'Delete the ${p.name} plan? Members already on it '
                            'keep their plan id and are treated as Free.',
                        confirmLabel: 'Delete',
                        destructive: true,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
          const SizedBox(height: AppSpacing.lg),
          Text('Request history', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          for (final r in requests.where(
            (r) => r.status != PlanRequestStatus.pending,
          ))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${r.memberName} → ${r.requestedPlanId}'),
              subtitle: Text(
                '${r.status.name} · ${Formatters.date(r.createdAt)}',
              ),
            ),
        ],
      ),
    );
  }
}

class _RequestTile extends ConsumerWidget {
  const _RequestTile({required this.request});

  final PlanRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = ref.watch(planByIdProvider(request.currentPlanId));
    final to = ref.watch(planByIdProvider(request.requestedPlanId));
    return AdminTile(
      title: '${request.memberName}: ${from.name} → ${to.name}',
      subtitle: [
        request.email,
        Formatters.date(request.createdAt),
        if (request.note != null && request.note!.isNotEmpty) request.note!,
      ].join(' · '),
      actions: [
        AdminAction(
          'Approve',
          primary: true,
          onPressed: () => runAdminAction(
            context,
            ref,
            (repo, by) =>
                repo.resolvePlanRequest(by, request, approvedPlan: to),
            done: '${request.memberName} moved to ${to.name}',
          ),
        ),
        AdminAction(
          'Decline',
          destructive: true,
          onPressed: () => runAdminAction(
            context,
            ref,
            (repo, by) =>
                repo.resolvePlanRequest(by, request, approvedPlan: null),
            done: 'Request declined',
          ),
        ),
      ],
    );
  }
}

Future<void> showPlanEditor(BuildContext context, Plan? plan) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: _PlanEditor(plan: plan),
      ),
    );

class _PlanEditor extends ConsumerStatefulWidget {
  const _PlanEditor({required this.plan});

  final Plan? plan;

  @override
  ConsumerState<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends ConsumerState<_PlanEditor> {
  final _formKey = GlobalKey<FormState>();
  late final Plan? _p = widget.plan;
  late final _id = TextEditingController(text: _p?.id);
  late final _name = TextEditingController(text: _p?.name);
  late final _price = TextEditingController(text: _p?.priceLabel);
  late final _description = TextEditingController(text: _p?.description);
  late final _features = TextEditingController(text: _p?.features.join('\n'));
  late final _maxProducts = TextEditingController(
    text: _p?.maxProducts?.toString(),
  );
  late final _maxQuotes = TextEditingController(
    text: _p?.maxQuotesPerMonth?.toString(),
  );
  late final _perMonth = TextEditingController(
    text: _p?.maxProductsPerMonth?.toString(),
  );
  late final _contacts = TextEditingController(
    text: _p?.maxNewContactsPerWeek?.toString(),
  );
  late final _sort = TextEditingController(text: '${_p?.sortOrder ?? 0}');
  late final _amount = TextEditingController(
    text: _p?.priceAmount == null ? '' : Plan.formatAmount(_p!.priceAmount!),
  );
  late String _currency = _p?.currency ?? 'NGN';
  late BillingInterval _interval = _p?.interval ?? BillingInterval.month;
  late bool _priority = _p?.priorityListing ?? false;
  late bool _featured = _p?.featuredBadge ?? false;
  late bool _active = _p?.isActive ?? true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _id,
      _name,
      _price,
      _description,
      _features,
      _maxProducts,
      _maxQuotes,
      _perMonth,
      _contacts,
      _sort,
      _amount,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _limit(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final n = int.tryParse(t);
    return (n == null || n < 0) ? 'Whole number, or blank for unlimited' : null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    int? limit(TextEditingController c) => int.tryParse(c.text.trim());
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim());
    final plan = Plan(
      id: _p?.id ?? _id.text.trim().toLowerCase(),
      name: _name.text.trim(),
      priceAmount: (amount ?? 0) > 0 ? amount : null,
      currency: (amount ?? 0) > 0 ? _currency : null,
      interval: _interval,
      priceLabel: _price.text.trim().isNotEmpty
          ? _price.text.trim()
          : (amount ?? 0) > 0
          ? '$_currency ${Plan.formatAmount(amount!)} / ${_interval.name}'
          : 'Free',
      description: _description.text.trim(),
      features: [
        for (final line in _features.text.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ],
      maxProducts: limit(_maxProducts),
      maxQuotesPerMonth: limit(_maxQuotes),
      maxProductsPerMonth: limit(_perMonth),
      maxNewContactsPerWeek: limit(_contacts),
      priorityListing: _priority,
      featuredBadge: _featured,
      sortOrder: int.tryParse(_sort.text.trim()) ?? 0,
      isActive: _active,
    );
    final ok = await runAdminAction(
      context,
      ref,
      (repo, by) => repo.savePlan(by, plan),
      done: '${plan.name} saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _p == null ? 'New Plan' : 'Edit ${_p.name}',
              style: textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.md),
            if (_p == null) ...[
              AppTextField(
                label: 'Plan id',
                controller: _id,
                hint: 'e.g. enterprise',
                textCapitalization: TextCapitalization.none,
                helper:
                    'Lowercase letters, numbers and dashes. Can\'t be '
                    'changed later.',
                validator: (v) =>
                    RegExp(r'^[a-z0-9-]{2,30}$').hasMatch(v?.trim() ?? '')
                    ? null
                    : 'Use 2–30 lowercase letters, numbers or dashes.',
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    label: 'Name',
                    controller: _name,
                    validator: requiredField('Enter a name.'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppTextField(
                    label: 'Price label',
                    optional: true,
                    controller: _price,
                    hint: 'Shown when there is no online price',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: AppTextField(
                    label: 'Online price',
                    optional: true,
                    controller: _amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    hint: 'e.g. 25000',
                    helper: 'Blank or 0 = can\'t be bought online.',
                    validator: (v) {
                      final t = (v ?? '').replaceAll(',', '').trim();
                      if (t.isEmpty) return null;
                      final n = double.tryParse(t);
                      return (n == null || n < 0) ? 'Enter an amount.' : null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: AppDropdownField<String>(
                    label: 'Currency',
                    value: _currency,
                    items: const [
                      'NGN',
                      'GHS',
                      'KES',
                      'ZAR',
                      'USD',
                      'EUR',
                      'GBP',
                    ],
                    itemLabel: (c) => c,
                    onChanged: (v) => setState(() => _currency = v ?? 'NGN'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: AppDropdownField<BillingInterval>(
                    label: 'Per',
                    value: _interval,
                    items: BillingInterval.values,
                    itemLabel: (i) => i.name,
                    onChanged: (v) =>
                        setState(() => _interval = v ?? BillingInterval.month),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Description',
              optional: true,
              controller: _description,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Features (one per line)',
              optional: true,
              controller: _features,
              maxLines: 5,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    label: 'Max products',
                    controller: _maxProducts,
                    keyboardType: TextInputType.number,
                    hint: 'blank = unlimited',
                    validator: _limit,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppTextField(
                    label: 'Quotes / month',
                    controller: _maxQuotes,
                    keyboardType: TextInputType.number,
                    hint: 'blank = unlimited',
                    validator: _limit,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  width: 80,
                  child: AppTextField(
                    label: 'Order',
                    controller: _sort,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    label: 'New uploads / month',
                    controller: _perMonth,
                    keyboardType: TextInputType.number,
                    hint: 'blank = unlimited',
                    validator: _limit,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppTextField(
                    label: 'New sellers / week',
                    controller: _contacts,
                    keyboardType: TextInputType.number,
                    hint: 'blank = unlimited',
                    validator: _limit,
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Priority listing'),
              subtitle: const Text('Products appear before other listings'),
              value: _priority,
              onChanged: (v) => setState(() => _priority = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Featured badge'),
              subtitle: const Text('Products show a "Featured" badge'),
              value: _featured,
              onChanged: (v) => setState(() => _featured = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Offered to members'),
              subtitle: const Text(
                'Hidden plans stay valid for existing members',
              ),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: _saving ? 'Saving…' : 'Save Plan',
              expand: true,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
