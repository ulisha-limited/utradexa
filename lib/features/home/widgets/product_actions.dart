import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/utils/feedback.dart';
import '../../../models/product_listing.dart';
import '../../account/account_guard.dart';
import '../../account/widgets/plan_limit_screen.dart';
import '../../account/providers/plan_providers.dart';
import '../../messages/widgets/enquiry_sheet.dart';
import '../providers/favourites_provider.dart';

/// Shared product interactions used by cards and the details sheet.
abstract final class ProductActions {
  /// Opens a quotation enquiry to the product's supplier.
  static Future<void> requestQuote(
    BuildContext context,
    ProductListing listing,
  ) async {
    final buyer = requireMember(
      context,
      reason: 'Sign in to request a quotation from ${listing.supplierName}.',
      returnTo: AppRoutes.home,
    );
    if (buyer == null || !context.mounted) return;
    if (buyer.uid == listing.product.supplierId) {
      showAppSnackBar(context, 'This is your own listing.');
      return;
    }
    // Plans limit how many new sellers a member can contact per week.
    final blocked = await checkNewContact(
      ProviderScope.containerOf(context, listen: false),
      listing.product.supplierId,
    );
    if (!context.mounted) return;
    if (blocked != null) {
      return showPlanLimitSheet(
        context,
        title: 'Weekly seller limit reached',
        message: blocked,
      );
    }
    return showEnquirySheet(context, listing: listing, buyer: buyer);
  }

  /// Toggles the saved state and confirms with an undoable snackbar.
  static Future<void> toggleFavourite(
    BuildContext context,
    WidgetRef ref,
    ProductListing listing,
  ) async {
    final notifier = ref.read(favouritesProvider.notifier);
    final saved = await notifier.toggle(listing.id);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      saved
          ? '${listing.product.name} saved to your favourites'
          : '${listing.product.name} removed from favourites',
      icon: saved ? Icons.favorite_rounded : Icons.heart_broken_outlined,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => notifier.toggle(listing.id),
      ),
    );
  }
}
