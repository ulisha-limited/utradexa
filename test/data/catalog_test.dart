import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/data/catalog/categories.dart';

import '../helpers/marketplace_fixtures.dart';

void main() {
  test('the category catalog has 10 unique categories', () {
    expect(productCategories, hasLength(10));
    expect(productCategories.map((c) => c.id).toSet(), hasLength(10));
    expect(productCategories.where((c) => c.isFeatured), isNotEmpty);
  });

  test('fixtures reference real categories and suppliers', () {
    final supplierIds = mockSuppliers.map((s) => s.id).toSet();
    final categoryIds = productCategories.map((c) => c.id).toSet();
    for (final p in mockProducts) {
      expect(supplierIds, contains(p.supplierId), reason: p.name);
      expect(categoryIds, contains(p.categoryId), reason: p.name);
    }
  });
}
