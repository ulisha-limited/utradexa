import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/buying_request.dart';
import '../../models/category.dart';
import '../../models/product.dart';
import '../../models/supplier.dart';
import 'live_marketplace_repository.dart';
import 'trade_repository.dart';

/// Read access to marketplace catalogue data.
///
/// Production uses [LiveMarketplaceRepository] (members' real data from
/// Firestore).
abstract interface class MarketplaceRepository {
  Future<List<Category>> fetchCategories();
  Future<List<Supplier>> fetchSuppliers();
  Future<List<Product>> fetchFeaturedProducts();
  Future<List<BuyingRequest>> fetchLatestBuyingRequests();
}

/// Thrown when catalogue data cannot be loaded.
class MarketplaceException implements Exception {
  const MarketplaceException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'MarketplaceException: $message';
}

final marketplaceRepositoryProvider = Provider<MarketplaceRepository>(
  (ref) => LiveMarketplaceRepository(trade: ref.watch(tradeRepositoryProvider)),
);
