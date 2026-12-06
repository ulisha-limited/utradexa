import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../data/repositories/verification_repository.dart';
import '../../../models/verification.dart';
import '../../account/providers/account_providers.dart';
import '../verification_providers.dart';

/// A file chosen for verification.
typedef PickedVerificationFile = ({
  String name,
  Uint8List bytes,
  String contentType,
});

/// Picks a photo or PDF ([camera] takes a photo where supported).
/// Overridable in tests.
typedef VerificationFilePicker =
    Future<PickedVerificationFile?> Function({required bool camera});

final verificationFilePickerProvider = Provider<VerificationFilePicker>(
  (ref) => ({required bool camera}) async {
    if (camera) {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 85,
      );
      if (photo == null) return null;
      return (
        name: photo.name,
        bytes: await photo.readAsBytes(),
        contentType: photo.mimeType ?? 'image/jpeg',
      );
    }
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file == null) return null;
    final ext = (file.extension ?? '').toLowerCase();
    return (
      name: file.name,
      bytes: await file.readAsBytes(),
      contentType: switch (ext) {
        'pdf' => 'application/pdf',
        'png' => 'image/png',
        _ => 'image/jpeg',
      },
    );
  },
);

/// Supplier identity & business verification: a short wizard, then the
/// review status (under review, needs changes, verified).
class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  /// Showing the form to resubmit after changes were requested.
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final stage = ref.watch(sellerStageProvider);
    final request = ref.watch(myVerificationProvider).value;

    final Widget body;
    if (stage == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (stage == SellerStage.notSupplier ||
        stage == SellerStage.needsCompany) {
      body = EmptyStateView(
        icon: Icons.business_rounded,
        title: stage == SellerStage.notSupplier
            ? 'For supplier accounts'
            : 'Set up your company first',
        message: stage == SellerStage.notSupplier
            ? 'Verification is for companies selling on U-TRADE.'
            : 'Create your company profile, then verify it here.',
        actionLabel: stage == SellerStage.notSupplier
            ? 'Become a Supplier'
            : 'Set Up Company',
        onAction: () => context.push(
          stage == SellerStage.notSupplier
              ? AppRoutes.becomeSupplier
              : AppRoutes.companyProfile,
        ),
      );
    } else if (stage != SellerStage.verified &&
        (_editing ||
            stage == SellerStage.needsVerification ||
            request == null)) {
      body = _Wizard(
        previous: request,
        onSubmitted: () => setState(() => _editing = false),
      );
    } else {
      body = _StatusView(
        stage: stage,
        request: request,
        onResubmit: () => setState(() => _editing = true),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      appBar: AppBar(title: const Text('Business Verification')),
      body: AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.curve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey('$stage-$_editing-${request?.status}'),
          child: body,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ status

class _StatusView extends StatelessWidget {
  const _StatusView({
    required this.stage,
    required this.request,
    required this.onResubmit,
  });

  final SellerStage stage;

  /// Null for companies verified before document checks existed.
  final SupplierVerification? request;
  final VoidCallback onResubmit;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final verified = stage == SellerStage.verified;
    final rejected = stage == SellerStage.rejected;
    final (color, title, message) = verified
        ? (
            AppColors.verified,
            'You\'re verified!',
            'Buyers now see the Verified badge on your company and products. '
                'You can list products and quote on buying requests.',
          )
        : rejected
        ? (
            AppColors.error,
            'Changes needed',
            'U-TRADE couldn\'t verify your business yet. Update the details '
                'below and submit again.',
          )
        : (
            AppColors.primary,
            'Under review',
            'Thanks! Our team checks documents within 1–2 business days. '
                'We\'ll notify you as soon as there\'s a decision.',
          );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FadeSlideIn(
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: color.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        _StatusEmblem(
                          color: color,
                          icon: verified
                              ? Icons.verified_rounded
                              : rejected
                              ? Icons.report_gmailerrorred_rounded
                              : Icons.manage_search_rounded,
                          spinning: !verified && !rejected,
                          burst: verified,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (rejected &&
                            (request?.rejectionReason ?? '').isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.md),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            decoration: BoxDecoration(
                              color: AppColors.errorSoft,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: Text(
                              'Reviewer\'s note: ${request!.rejectionReason}',
                              style: textTheme.bodyMedium?.copyWith(
                                color: AppColors.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        if (verified) ...[
                          AppButton(
                            label: 'Add a Product',
                            icon: Icons.add_rounded,
                            expand: true,
                            onPressed: () => context.push(AppRoutes.newProduct),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          AppButton(
                            label: 'Go to My Products',
                            variant: AppButtonVariant.secondary,
                            expand: true,
                            onPressed: () => context.go(AppRoutes.products),
                          ),
                        ] else if (rejected)
                          AppButton(
                            label: 'Update & Resubmit',
                            icon: Icons.edit_note_rounded,
                            expand: true,
                            onPressed: onResubmit,
                          ),
                      ],
                    ),
                  ),
                ),
                if (request case final r?) ...[
                  const SizedBox(height: AppSpacing.md),
                  FadeSlideIn(
                    index: 1,
                    child: _ReviewTimeline(request: r, stage: stage),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FadeSlideIn(index: 2, child: _Summary(request: r)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Big status icon: a slowly orbiting ring while under review, a soft burst
/// of rays once verified.
class _StatusEmblem extends StatefulWidget {
  const _StatusEmblem({
    required this.color,
    required this.icon,
    required this.spinning,
    required this.burst,
  });

  final Color color;
  final IconData icon;
  final bool spinning;
  final bool burst;

  @override
  State<_StatusEmblem> createState() => _StatusEmblemState();
}

class _StatusEmblemState extends State<_StatusEmblem>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      // A few turns, then rest (also lets tests settle).
      widget.spinning ? _c.repeat(count: 4) : _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 112,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = Curves.easeOutBack.transform(
            (_c.value * 2).clamp(0.0, 1.0),
          );
          return CustomPaint(
            painter: _EmblemPainter(
              color: widget.color,
              progress: _c.value,
              spinning: widget.spinning,
              burst: widget.burst,
            ),
            child: Center(
              child: Transform.scale(
                scale: widget.burst ? 0.6 + 0.4 * t : 1,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(widget.icon, size: 36, color: widget.color),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmblemPainter extends CustomPainter {
  _EmblemPainter({
    required this.color,
    required this.progress,
    required this.spinning,
    required this.burst,
  });

  final Color color;
  final double progress;
  final bool spinning;
  final bool burst;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 4;
    final ring = Paint()
      ..color = color.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(c, r, ring);
    if (spinning) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        progress * 2 * math.pi - math.pi / 2,
        math.pi * 0.6,
        false,
        ring
          ..color = color
          ..strokeCap = StrokeCap.round,
      );
    }
    if (burst) {
      final t = Curves.easeOut.transform(progress);
      final ray = Paint()
        ..color = color.withValues(alpha: (1 - t) * 0.8)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6;
        final d = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(
          c + d * (r * 0.55 + 18 * t),
          c + d * (r * 0.7 + 22 * t),
          ray,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_EmblemPainter old) => old.progress != progress;
}

class _ReviewTimeline extends StatelessWidget {
  const _ReviewTimeline({required this.request, required this.stage});

  final SupplierVerification request;
  final SellerStage stage;

  @override
  Widget build(BuildContext context) {
    final decided =
        stage == SellerStage.verified || stage == SellerStage.rejected;
    final steps = [
      (
        'Submitted',
        request.submittedAt == null
            ? 'Just now'
            : Formatters.date(request.submittedAt!),
        true,
      ),
      ('In review', 'Documents checked by U-TRADE staff', true),
      (
        stage == SellerStage.rejected
            ? 'Changes requested'
            : stage == SellerStage.verified
            ? 'Approved'
            : 'Decision',
        decided && request.reviewedAt != null
            ? Formatters.date(request.reviewedAt!)
            : 'Usually within 1–2 business days',
        decided,
      ),
    ];
    return _Panel(
      title: 'Progress',
      child: Column(
        children: [
          for (final (i, (label, sub, done)) in steps.indexed)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Icon(
                      done
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: done
                          ? (stage == SellerStage.rejected && i == 2
                                ? AppColors.error
                                : AppColors.verified)
                          : AppColors.border,
                    ),
                    if (i < steps.length - 1)
                      Container(width: 2, height: 22, color: AppColors.border),
                  ],
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(sub, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.request});

  final SupplierVerification request;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 140, child: Text(k, style: textTheme.bodySmall)),
          Expanded(
            child: Text(v.isEmpty ? '—' : v, style: textTheme.bodyMedium),
          ),
        ],
      ),
    );
    return _Panel(
      title: 'What you submitted',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row('Legal name', request.legalName),
          row('Registration no.', request.registrationNumber),
          if (request.taxId.isNotEmpty) row('Tax ID', request.taxId),
          row('Address', '${request.address}, ${request.country}'),
          row(
            'Representative',
            '${request.representativeName} (${request.representativeRole})',
          ),
          row('ID type', request.idType.label),
          const SizedBox(height: AppSpacing.xs),
          for (final e in request.documents.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppColors.verified,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      e.key.label,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: AppSpacing.sm),
        child,
      ],
    ),
  );
}

// ------------------------------------------------------------------ wizard

const _stepTitles = ['Business', 'Representative', 'Documents', 'Review'];

class _Wizard extends ConsumerStatefulWidget {
  const _Wizard({required this.previous, required this.onSubmitted});

  /// Prefills the form when resubmitting.
  final SupplierVerification? previous;
  final VoidCallback onSubmitted;

  @override
  ConsumerState<_Wizard> createState() => _WizardState();
}

class _WizardState extends ConsumerState<_Wizard> {
  final _forms = [GlobalKey<FormState>(), GlobalKey<FormState>()];
  late final _legal = TextEditingController(text: widget.previous?.legalName);
  late final _regNo = TextEditingController(
    text: widget.previous?.registrationNumber,
  );
  late final _tax = TextEditingController(text: widget.previous?.taxId);
  late final _address = TextEditingController(text: widget.previous?.address);
  late final _country = TextEditingController(text: widget.previous?.country);
  late final _repName = TextEditingController(
    text: widget.previous?.representativeName,
  );
  late final _repRole = TextEditingController(
    text: widget.previous?.representativeRole,
  );
  late IdType _idType = widget.previous?.idType ?? IdType.nationalId;
  late final Map<VerificationDocKind, VerificationDoc> _docs = {
    ...?widget.previous?.documents,
  };
  final _uploading = <VerificationDocKind>{};
  int _step = 0;
  bool _forward = true;
  bool _consent = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // Prefill from the company and profile on a first submission.
    if (widget.previous == null) {
      final company = ref.read(mySupplierProvider).value;
      final profile = ref.read(currentProfileProvider);
      _legal.text = company?.name ?? '';
      _country.text = company?.country ?? profile?.country ?? '';
      _address.text = company?.city ?? '';
      _repName.text = profile?.fullName ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _legal,
      _regNo,
      _tax,
      _address,
      _country,
      _repName,
      _repRole,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<VerificationDocKind> get _required =>
      SupplierVerification.requiredFor(_idType);

  bool get _docsComplete => _required.every(_docs.containsKey);

  void _go(int step) {
    if (step > _step) {
      if (_step < 2 && !(_forms[_step].currentState?.validate() ?? false)) {
        return;
      }
      if (_step == 2 && !_docsComplete) {
        showAppSnackBar(context, 'Upload the required documents to continue.');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _forward = step > _step;
      _step = step;
    });
  }

  Future<void> _pick(VerificationDocKind kind, {required bool camera}) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    PickedVerificationFile? file;
    try {
      file = await ref.read(verificationFilePickerProvider)(camera: camera);
    } catch (_) {
      if (mounted) showAppSnackBar(context, 'Couldn\'t open that file.');
      return;
    }
    if (file == null || !mounted) return;
    if (file.bytes.lengthInBytes > 10 * 1024 * 1024) {
      showAppSnackBar(context, 'Choose a file under 10 MB.');
      return;
    }
    setState(() => _uploading.add(kind));
    try {
      final doc = await ref
          .read(verificationRepositoryProvider)
          .uploadDocument(
            uid: uid,
            kind: kind,
            fileName: file.name,
            bytes: file.bytes,
            contentType: file.contentType,
          );
      if (mounted) setState(() => _docs[kind] = doc);
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _uploading.remove(kind));
    }
  }

  Future<void> _submit() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || !_consent || !_docsComplete) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(verificationRepositoryProvider)
          .submit(
            SupplierVerification(
              uid: uid,
              legalName: _legal.text,
              registrationNumber: _regNo.text,
              taxId: _tax.text,
              address: _address.text,
              country: _country.text,
              representativeName: _repName.text,
              representativeRole: _repRole.text,
              idType: _idType,
              documents: {
                for (final e in _docs.entries)
                  // Don't send a back side for a passport.
                  if (e.key != VerificationDocKind.idBack || _idType.hasBack)
                    e.key: e.value,
              },
              attempts: (widget.previous?.attempts ?? 0) + 1,
            ),
          );
      if (!mounted) return;
      showAppSnackBar(context, 'Submitted for review');
      widget.onSubmitted();
    } on TradeException catch (e) {
      if (mounted) showAppSnackBar(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = switch (_step) {
      0 => _businessStep(),
      1 => _representativeStep(),
      2 => _documentsStep(),
      _ => _reviewStep(),
    };
    return Column(
      children: [
        Material(
          color: AppColors.background,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: _StepHeader(current: _step, onTap: _go),
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.medium,
            switchInCurve: Motion.curve,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) {
              final incoming = child.key == ValueKey(_step);
              final dx = (_forward == incoming ? 1 : -1) * 0.06;
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: Offset(dx, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: SingleChildScrollView(
              key: ValueKey(_step),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: step,
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.background,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Row(
                  children: [
                    if (_step > 0)
                      Expanded(
                        child: AppButton(
                          label: 'Back',
                          variant: AppButtonVariant.secondary,
                          onPressed: _submitting ? null : () => _go(_step - 1),
                        ),
                      ),
                    if (_step > 0) const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      flex: 2,
                      child: _step < 3
                          ? AppButton(
                              label: 'Continue',
                              trailingIcon: Icons.arrow_forward_rounded,
                              onPressed: _uploading.isEmpty
                                  ? () => _go(_step + 1)
                                  : null,
                            )
                          : AppButton(
                              label: _submitting
                                  ? 'Submitting…'
                                  : 'Submit for Review',
                              icon: Icons.verified_user_outlined,
                              onPressed: _consent && !_submitting
                                  ? _submit
                                  : null,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _intro(String title, String body) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _businessStep() => Form(
    key: _forms[0],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intro(
          'Your registered business',
          'Enter the details exactly as they appear on your registration '
              'certificate.',
        ),
        AppTextField(
          label: 'Registered business name',
          controller: _legal,
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter the registered name.', min: 2),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Registration number',
          hint: 'e.g. RC 1234567',
          controller: _regNo,
          validator: requiredField('Enter the registration number.', min: 3),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(label: 'Tax ID (TIN)', controller: _tax, optional: true),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Registered business address',
          controller: _address,
          maxLines: 2,
          validator: requiredField('Enter the business address.', min: 5),
        ),
        const SizedBox(height: AppSpacing.md),
        CountryField(
          label: 'Country of registration',
          controller: _country,
          validator: requiredField('Choose the country.', min: 2),
        ),
      ],
    ),
  );

  Widget _representativeStep() => Form(
    key: _forms[1],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intro(
          'Who represents the company?',
          'A director, owner or authorised person. Their government ID is '
              'checked against the selfie in the next step.',
        ),
        AppTextField(
          label: 'Full legal name',
          controller: _repName,
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter the full name.', min: 3),
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Role in the company',
          hint: 'e.g. Managing Director',
          controller: _repRole,
          textCapitalization: TextCapitalization.words,
          validator: requiredField('Enter their role.', min: 2),
        ),
        const SizedBox(height: AppSpacing.md),
        Text('ID document type', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final t in IdType.values)
              ChoiceChip(
                label: Text(t.label),
                selected: _idType == t,
                labelStyle: TextStyle(
                  color: _idType == t ? Colors.white : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() => _idType = t),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _documentsStep() {
    final kinds = [
      VerificationDocKind.idFront,
      if (_idType.hasBack) VerificationDocKind.idBack,
      VerificationDocKind.selfie,
      VerificationDocKind.businessCertificate,
      VerificationDocKind.proofOfAddress,
    ];
    final done = _required.where(_docs.containsKey).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intro(
          'Upload documents',
          'Clear photos or PDFs, up to 10 MB each. Only U-TRADE '
              'verification staff can see them.',
        ),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: done / _required.length),
                  duration: Motion.medium,
                  curve: Motion.curve,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    backgroundColor: AppColors.border,
                    color: AppColors.verified,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '$done of ${_required.length} required',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        for (final (i, k) in kinds.indexed)
          FadeSlideIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _DocTile(
                kind: k,
                required: _required.contains(k),
                doc: _docs[k],
                uploading: _uploading.contains(k),
                onPick: () => _pick(k, camera: false),
                onCamera: k == VerificationDocKind.selfie
                    ? () => _pick(k, camera: true)
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  Widget _reviewStep() {
    final textTheme = Theme.of(context).textTheme;
    final preview = SupplierVerification(
      uid: '',
      legalName: _legal.text,
      registrationNumber: _regNo.text,
      taxId: _tax.text,
      address: _address.text,
      country: _country.text,
      representativeName: _repName.text,
      representativeRole: _repRole.text,
      idType: _idType,
      documents: _docs,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intro(
          'Check and submit',
          'Our team reviews submissions within 1–2 business days.',
        ),
        _Summary(request: preview),
        const SizedBox(height: AppSpacing.md),
        Material(
          color: _consent ? AppColors.verifiedSoft : AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(
              color: _consent ? AppColors.verified : AppColors.border,
            ),
          ),
          child: CheckboxListTile(
            value: _consent,
            onChanged: (v) => setState(() => _consent = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              'I confirm these documents are genuine and that I am '
              'authorised to act for this business.',
              style: textTheme.bodyMedium,
            ),
          ),
        ),
      ],
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.current, required this.onTap});

  final int current;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        for (final (i, title) in _stepTitles.indexed) ...[
          if (i > 0)
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: i <= current ? 1 : 0),
                duration: Motion.medium,
                builder: (context, v, _) => Container(
                  height: 3,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    gradient: LinearGradient(
                      stops: [v, v],
                      colors: [AppColors.primary, AppColors.border],
                    ),
                  ),
                ),
              ),
            ),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: i < current ? () => onTap(i) : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: Motion.medium,
                  curve: Motion.curve,
                  width: i == current ? 30 : 26,
                  height: i == current ? 30 : 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < current
                        ? AppColors.verified
                        : i == current
                        ? AppColors.primary
                        : AppColors.background,
                    border: Border.all(
                      color: i <= current
                          ? Colors.transparent
                          : AppColors.border,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: i < current
                      ? const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        )
                      : Text(
                          '${i + 1}',
                          style: textTheme.labelMedium?.copyWith(
                            color: i == current
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: textTheme.labelSmall?.copyWith(
                    color: i == current
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: i == current
                        ? FontWeight.w800
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.kind,
    required this.required,
    required this.doc,
    required this.uploading,
    required this.onPick,
    this.onCamera,
  });

  final VerificationDocKind kind;
  final bool required;
  final VerificationDoc? doc;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback? onCamera;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final done = doc != null;
    return AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.curve,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: done ? AppColors.verifiedSoft : AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: done
              ? AppColors.verified.withValues(alpha: 0.5)
              : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: Motion.medium,
            transitionBuilder: (child, a) =>
                ScaleTransition(scale: a, child: child),
            child: Container(
              key: ValueKey('$done-$uploading'),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: done ? AppColors.verified : AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: uploading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      done
                          ? Icons.check_rounded
                          : switch (kind) {
                              VerificationDocKind.selfie =>
                                Icons.face_retouching_natural_rounded,
                              VerificationDocKind.businessCertificate =>
                                Icons.workspace_premium_outlined,
                              VerificationDocKind.proofOfAddress =>
                                Icons.home_work_outlined,
                              _ => Icons.badge_outlined,
                            },
                      color: done ? Colors.white : AppColors.primary,
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: kind.label),
                      if (!required)
                        TextSpan(
                          text: '  optional',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  style: textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  done ? doc!.name : kind.hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (onCamera != null)
            IconButton(
              tooltip: 'Take a photo',
              onPressed: uploading ? null : onCamera,
              icon: const Icon(Icons.photo_camera_outlined),
            ),
          TextButton(
            onPressed: uploading ? null : onPick,
            child: Text(done ? 'Replace' : 'Upload'),
          ),
        ],
      ),
    );
  }
}
