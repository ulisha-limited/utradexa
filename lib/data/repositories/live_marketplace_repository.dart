import 'package:flutter/foundation.dart' show debugPrint;

import '../../models/buying_request.dart';
import '../../models/category.dart';
import '../../models/product.dart';
import '../../models/supplier.dart';
import '../catalog/categories.dart';
import 'marketplace_repository.dart';
import 'trade_repository.dart';

/// Marketplace catalogue: members' real listings, companies and open buying
/// requests from Firestore. Categories are the fixed U-TRADE taxonomy.
///
/// If live data can't be loaded (offline, not configured) the lists are
/// empty and screens show their empty states.
class LiveMarketplaceRepository implements MarketplaceRepository {
  const LiveMarketplaceRepository({required this.trade});

  final TradeRepository trade;

  Future<List<T>> _live<T>(Future<List<T>> Function() load) async {
    try {
      return await load();
    } catch (error) {
      debugPrint('Live marketplace data unavailable: $error');
      return const [];
    }
  }

  @override
  Future<List<Category>> fetchCategories() async =>
      [...productCategories]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  Future<List<Supplier>> fetchSuppliers() => _live(trade.fetchSuppliers);

  @override
  Future<List<Product>> fetchFeaturedProducts() =>
      _live(trade.fetchLiveProducts);

  @override
  Future<List<BuyingRequest>> fetchLatestBuyingRequests() =>
      _live(trade.fetchOpenRequests);
}
