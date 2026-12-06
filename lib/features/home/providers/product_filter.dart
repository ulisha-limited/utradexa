import 'package:flutter/foundation.dart' show immutable;

import '../../../models/product_listing.dart';

/// Immutable description of the active search and filter criteria.
@immutable
class ProductFilter {
  const ProductFilter({
    this.query = '',
    this.categoryId,
    this.verifiedOnly = false,
  });

  final String query;
  final String? categoryId;
  final bool verifiedOnly;

  bool get hasQuery => query.trim().isNotEmpty;
  bool get hasRefinements => categoryId != null || verifiedOnly;
  bool get isActive => hasQuery || hasRefinements;

  ProductFilter copyWith({
    String? query,
    String? Function()? categoryId,
    bool? verifiedOnly,
  }) => ProductFilter(
    query: query ?? this.query,
    categoryId: categoryId != null ? categoryId() : this.categoryId,
    verifiedOnly: verifiedOnly ?? this.verifiedOnly,
  );

  @override
  bool operator ==(Object other) =>
      other is ProductFilter &&
      other.query == query &&
      other.categoryId == categoryId &&
      other.verifiedOnly == verifiedOnly;

  @override
  int get hashCode => Object.hash(query, categoryId, verifiedOnly);
}

/// Pure filtering logic, kept free of Flutter/Riverpod so it is trivially
/// unit-testable and can later move server-side (e.g. Postgres full-text
/// search) without changing its contract.
///
/// Search is case-insensitive and token-based: every word in the query must
/// match at least one of the product name, category, supplier, description
/// or country.
List<ProductListing> applyProductFilter(
  List<ProductListing> listings,
  ProductFilter filter,
) {
  final tokens = filter.query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList(growable: false);

  return listings
      .where((listing) {
        if (filter.categoryId != null &&
            listing.product.categoryId != filter.categoryId) {
          return false;
        }
        if (filter.verifiedOnly && !listing.isSupplierVerified) {
          return false;
        }
        if (tokens.isEmpty) return true;

        final haystack = [
          listing.product.name,
          listing.categoryName,
          listing.supplierName,
          listing.product.description,
          listing.product.country,
        ].join(' ').toLowerCase();

        return tokens.every(haystack.contains);
      })
      .toList(growable: false);
}
