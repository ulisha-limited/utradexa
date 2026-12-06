import 'package:flutter/foundation.dart' show immutable;

import 'category.dart';
import 'plan.dart';
import 'product.dart';
import 'supplier.dart';

/// Read model joining a [Product] with its [Supplier] and [Category] so
/// widgets receive everything they need without performing lookups.
@immutable
class ProductListing {
  const ProductListing({
    required this.product,
    this.supplier,
    this.category,
    this.plan,
  });

  final Product product;
  final Supplier? supplier;
  final Category? category;

  /// The supplier's plan (drives priority placement and the badge).
  final Plan? plan;

  bool get isFeatured => plan?.featuredBadge ?? false;
  bool get isPrioritised => plan?.isPrioritised ?? false;

  String get id => product.id;

  /// Verification is shown only when the supplier record explicitly says so.
  bool get isSupplierVerified => supplier?.isVerified ?? false;

  String get supplierName => supplier?.name ?? 'Unknown supplier';
  String get categoryName => category?.name ?? 'Uncategorised';

  @override
  bool operator ==(Object other) =>
      other is ProductListing &&
      other.product == product &&
      other.supplier == supplier &&
      other.category == category;

  @override
  int get hashCode => Object.hash(product, supplier, category);
}
