import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_form.dart';
import '../../../core/widgets/country_field.dart';
import '../../../data/repositories/trade_repository.dart';
import '../../../models/conversation.dart';
import '../../../models/product_listing.dart';
import '../../../models/user_profile.dart';
import '../../auth/widgets/auth_widgets.dart';

/// Buyer's quotation request for a specific product. Sends a structured
/// enquiry to the supplier and opens the conversation.
Future<void> showEnquirySheet(
  BuildContext context, {
  required ProductListing listing,
  required UserProfile buyer,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _EnquiryForm(listing: listing, buyer: buyer),
    ),
  );
}

class _EnquiryForm extends ConsumerStatefulWidget {
  const _EnquiryForm({required this.listing, required this.buyer});

  final ProductListing listing;
  final UserProfile buyer;

  @override
  ConsumerState<_EnquiryForm> createState() => _EnquiryFormState();
}

class _EnquiryFormState extends ConsumerState<_EnquiryForm> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  late final _destination = TextEditingController(text: widget.buyer.country);
  late final _message = TextEditingController(
    text:
        'Hello, we are interested in ${widget.listing.product.name}. '
        'Please share your best price, specifications and shipping terms.',
  );
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    _destination.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final product = widget.listing.product;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(tradeRepositoryProvider)
          .sendMessage(
            from: ChatParty(
              uid: widget.buyer.uid,
              name: widget.buyer.displayName,
            ),
            to: ChatParty(
              uid: product.supplierId,
              name: widget.listing.supplierName,
            ),
            text: _message.text.trim(),
            kind: MessageKind.inquiry,
            subject: product.name,
            meta: {
              'Product': product.name,
              'Quantity': _quantity.text.trim(),
              'Destination': _destination.text.trim(),
            },
          );
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      unawaited(
        router.push(AppRoutes.chat(id, name: widget.listing.supplierName)),
      );
    } on TradeException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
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
            Text('Request a Quote', style: textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${widget.listing.product.name} · ${widget.listing.supplierName}',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (_error != null) ...[
              AuthMessageBanner(message: _error!),
              const SizedBox(height: AppSpacing.md),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppTextField(
                    label: 'Quantity',
                    controller: _quantity,
                    hint: 'e.g. 50 MT',
                    validator: requiredField('Enter a quantity.'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: CountryField(
                    label: 'Destination',
                    controller: _destination,
                    validator: requiredField('Enter a destination.'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Message',
              controller: _message,
              maxLines: 4,
              maxLength: 1500,
              validator: requiredField('Write a short message.', min: 5),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Your company name and message are shared with this supplier '
              'only. Contact details stay private until you share them.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            AuthSubmitButton(
              label: 'Send Enquiry',
              loading: _sending,
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}
