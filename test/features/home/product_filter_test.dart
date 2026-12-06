import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/data/catalog/categories.dart';
import 'package:utrade/features/home/providers/product_filter.dart';
import 'package:utrade/models/product_listing.dart';

import '../../helpers/marketplace_fixtures.dart';

void main() {
  final suppliers = {for (final s in mockSuppliers) s.id: s};
  final categories = {for (final c in productCategories) c.id: c};
  final listings = [
    for (final p in mockProducts)
      ProductListing(
        product: p,
        supplier: suppliers[p.supplierId],
        category: categories[p.categoryId],
      ),
  ];

  List<String> names(ProductFilter filter) =>
      applyProductFilter(listings, filter).map((l) => l.product.name).toList();

  group('applyProductFilter', () {
    test('empty or whitespace query returns everything', () {
      expect(names(const ProductFilter()), hasLength(6));
      expect(names(const ProductFilter(query: '   ')), hasLength(6));
    });

    test('matches product names case-insensitively', () {
      expect(names(const ProductFilter(query: 'COCOA')), ['Cocoa Beans']);
    });

    test('matches supplier names', () {
      expect(names(const ProductFilter(query: 'greenfields')), [
        'Premium Sesame Seeds',
      ]);
    });

    test('matches countries', () {
      expect(names(const ProductFilter(query: 'nigeria')), [
        'Premium Sesame Seeds',
        'Iron Ore',
        'Refined Palm Oil',
      ]);
      expect(names(const ProductFilter(query: 'china')), [
        'Industrial Steel Pipes',
      ]);
    });

    test('matches category names', () {
      expect(names(const ProductFilter(query: 'industrial products')), [
        'Industrial Steel Pipes',
      ]);
    });

    test('matches descriptions', () {
      expect(names(const ProductFilter(query: 'battery')), [
        'Lithium Spodumene Ore',
      ]);
    });

    test('requires every token to match', () {
      expect(names(const ProductFilter(query: 'nigeria palm')), [
        'Refined Palm Oil',
      ]);
      expect(names(const ProductFilter(query: 'ghana steel')), isEmpty);
    });

    test('returns nothing for unknown terms', () {
      expect(names(const ProductFilter(query: 'semiconductor')), isEmpty);
    });

    test('filters by category', () {
      expect(names(const ProductFilter(categoryId: CategoryIds.minerals)), [
        'Iron Ore',
        'Lithium Spodumene Ore',
      ]);
      expect(
        names(const ProductFilter(categoryId: CategoryIds.electronics)),
        isEmpty,
      );
    });

    test('verifiedOnly keeps only verified suppliers', () {
      expect(names(const ProductFilter(verifiedOnly: true)), [
        'Premium Sesame Seeds',
        'Cocoa Beans',
        'Refined Palm Oil',
      ]);
    });

    test('combines query, category and verification', () {
      expect(
        names(
          const ProductFilter(
            query: 'nigeria',
            categoryId: CategoryIds.agriculture,
            verifiedOnly: true,
          ),
        ),
        ['Premium Sesame Seeds', 'Refined Palm Oil'],
      );
    });
  });

  group('ProductFilter', () {
    test('copyWith can clear the category', () {
      const filter = ProductFilter(categoryId: CategoryIds.minerals);
      expect(filter.copyWith(categoryId: () => null).categoryId, isNull);
      expect(filter.copyWith(query: 'x').categoryId, CategoryIds.minerals);
    });

    test('reports active state', () {
      expect(const ProductFilter().isActive, isFalse);
      expect(const ProductFilter(query: ' ').hasQuery, isFalse);
      expect(const ProductFilter(verifiedOnly: true).hasRefinements, isTrue);
    });
  });
}
