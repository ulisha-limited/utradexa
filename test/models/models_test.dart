import 'package:flutter_test/flutter_test.dart';
import 'package:utrade/data/catalog/categories.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/category.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/supplier.dart';

import '../helpers/marketplace_fixtures.dart';

/// JSON round-trips guard the snake_case contract future Supabase tables
/// will use.
void main() {
  test('Product round-trips through JSON', () {
    for (final p in mockProducts) {
      final copy = Product.fromJson(p.toJson());
      expect(copy.toJson(), p.toJson());
    }
    expect(mockProducts.first.toJson().keys, contains('category_id'));
  });

  test('Supplier round-trips through JSON', () {
    for (final s in mockSuppliers) {
      expect(Supplier.fromJson(s.toJson()).toJson(), s.toJson());
    }
  });

  test('Category round-trips through JSON', () {
    for (final c in productCategories) {
      expect(Category.fromJson(c.toJson()).toJson(), c.toJson());
    }
  });

  test('BuyingRequest round-trips through JSON', () {
    for (final r in mockBuyingRequests) {
      expect(BuyingRequest.fromJson(r.toJson()).toJson(), r.toJson());
    }
  });

  test('unknown verification status falls back to unverified', () {
    expect(
      VerificationStatus.fromJson('something-new'),
      VerificationStatus.unverified,
    );
    expect(VerificationStatus.fromJson(null), VerificationStatus.unverified);
  });
}
