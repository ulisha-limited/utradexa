// Marketplace records used by tests (formerly the app's bundled demo data).
// Seed them into a FakeTradeRepository with [withMarketplaceFixtures].
import 'package:utrade/data/catalog/categories.dart';
import 'package:utrade/models/buying_request.dart';
import 'package:utrade/models/product.dart';
import 'package:utrade/models/supplier.dart';

import 'fake_trade_repository.dart';

/// Supplier identifiers referenced by other mock records.
abstract final class SupplierIds {
  static const greenFields = 'sup-greenfields-exports';
  static const globalMineral = 'sup-global-mineral-resources';
  static const africanMineral = 'sup-african-mineral-trading';
  static const goldenHarvest = 'sup-golden-harvest-exports';
  static const industrialMaterials = 'sup-industrial-materials-group';
  static const primeAgro = 'sup-prime-agro-commodities';
}

/// Fixture suppliers used by tests.
final List<Supplier> mockSuppliers = [
  Supplier(
    id: SupplierIds.greenFields,
    name: 'GreenFields Exports',
    country: 'Nigeria',
    businessType: 'Exporter',
    verificationStatus: VerificationStatus.verified,
    createdAt: DateTime.utc(2026, 3, 14),
  ),
  Supplier(
    id: SupplierIds.globalMineral,
    name: 'Global Mineral Resources',
    country: 'Nigeria',
    businessType: 'Mining & Trading Company',
    verificationStatus: VerificationStatus.unverified,
    createdAt: DateTime.utc(2026, 5, 2),
  ),
  Supplier(
    id: SupplierIds.africanMineral,
    name: 'African Mineral Trading',
    country: 'Africa',
    businessType: 'Trading Company',
    verificationStatus: VerificationStatus.pending,
    createdAt: DateTime.utc(2026, 8, 19),
  ),
  Supplier(
    id: SupplierIds.goldenHarvest,
    name: 'Golden Harvest Exports',
    country: 'Ghana',
    businessType: 'Exporter',
    verificationStatus: VerificationStatus.verified,
    createdAt: DateTime.utc(2026, 2, 7),
  ),
  Supplier(
    id: SupplierIds.industrialMaterials,
    name: 'Industrial Materials Group',
    country: 'China',
    businessType: 'Manufacturer',
    verificationStatus: VerificationStatus.unverified,
    createdAt: DateTime.utc(2026, 6, 23),
  ),
  Supplier(
    id: SupplierIds.primeAgro,
    name: 'Prime Agro Commodities',
    country: 'Nigeria',
    businessType: 'Processor & Exporter',
    verificationStatus: VerificationStatus.verified,
    createdAt: DateTime.utc(2026, 4, 11),
  ),
];

/// Fixture product listings used by tests.
final List<Product> mockProducts = [
  Product(
    id: 'prd-premium-sesame-seeds',
    name: 'Premium Sesame Seeds',
    description:
        'Natural white sesame seeds, machine-cleaned and sorted for export. '
        'Suitable for food processing, bakery and oil extraction.',
    categoryId: CategoryIds.agriculture,
    supplierId: SupplierIds.greenFields,
    country: 'Nigeria',
    unit: 'Per Metric Tonne',
    imageUrl: '',
    isVerified: true,
    createdAt: DateTime.utc(2026, 11, 18),
  ),
  Product(
    id: 'prd-iron-ore',
    name: 'Iron Ore',
    description:
        'Iron ore supplied in bulk for steel production. Specifications and '
        'assay reports are provided by the supplier on request.',
    categoryId: CategoryIds.minerals,
    supplierId: SupplierIds.globalMineral,
    country: 'Nigeria',
    unit: 'Per Metric Tonne',
    imageUrl: '',
    isVerified: false,
    createdAt: DateTime.utc(2026, 11, 16),
  ),
  Product(
    id: 'prd-lithium-spodumene-ore',
    name: 'Lithium Spodumene Ore',
    description:
        'Spodumene ore, a primary source of lithium for battery supply '
        'chains. Grade and moisture content confirmed through quotation.',
    categoryId: CategoryIds.minerals,
    supplierId: SupplierIds.africanMineral,
    country: 'Africa',
    unit: 'Per Metric Tonne',
    imageUrl: '',
    isVerified: false,
    createdAt: DateTime.utc(2026, 11, 14),
  ),
  Product(
    id: 'prd-cocoa-beans',
    name: 'Cocoa Beans',
    description:
        'Fermented and sun-dried cocoa beans for chocolate and cocoa '
        'processing. Packed in jute bags for export.',
    categoryId: CategoryIds.agriculture,
    supplierId: SupplierIds.goldenHarvest,
    country: 'Ghana',
    unit: 'Per Metric Tonne',
    imageUrl: '',
    isVerified: true,
    createdAt: DateTime.utc(2026, 11, 12),
  ),
  Product(
    id: 'prd-industrial-steel-pipes',
    name: 'Industrial Steel Pipes',
    description:
        'Seamless carbon steel pipes for construction, oil and gas, and '
        'industrial applications. Sizes and standards quoted per order.',
    categoryId: CategoryIds.industrial,
    supplierId: SupplierIds.industrialMaterials,
    country: 'China',
    unit: 'Bulk Order',
    imageUrl: '',
    isVerified: false,
    createdAt: DateTime.utc(2026, 11, 10),
  ),
  Product(
    id: 'prd-refined-palm-oil',
    name: 'Refined Palm Oil',
    description:
        'Refined palm oil for food manufacturing and industrial use. '
        'Available in drums, flexitanks or bulk shipments.',
    categoryId: CategoryIds.agriculture,
    supplierId: SupplierIds.primeAgro,
    country: 'Nigeria',
    unit: 'Per Metric Tonne',
    imageUrl: '',
    isVerified: true,
    createdAt: DateTime.utc(2026, 11, 8),
  ),
];

/// Buying requests used by tests.
final List<BuyingRequest> mockBuyingRequests = [
  BuyingRequest(
    id: 'rfq-sample-sesame-india',
    productName: 'Sesame Seeds',
    quantity: '500 Metric Tonnes',
    destination: 'India',
    buyerLocation: 'India',
    postedAt: DateTime.utc(2026, 11, 21),
    categoryId: CategoryIds.agriculture,
    details:
        'Looking for hulled or natural sesame seeds for food processing. '
        'Suppliers should state origin, quality specification and '
        'shipment terms.',
  ),
  BuyingRequest(
    id: 'rfq-sample-iron-ore-china',
    productName: 'Iron Ore',
    quantity: '5,000 Metric Tonnes',
    destination: 'China',
    buyerLocation: 'China',
    postedAt: DateTime.utc(2026, 11, 19),
    categoryId: CategoryIds.minerals,
    details:
        'Seeking iron ore for steel production. Suppliers should include '
        'Fe content, assay documentation and loading port.',
  ),
  BuyingRequest(
    id: 'rfq-sample-cocoa-netherlands',
    productName: 'Cocoa Beans',
    quantity: 'Bulk Order',
    destination: 'Netherlands',
    buyerLocation: 'Netherlands',
    postedAt: DateTime.utc(2026, 11, 17),
    categoryId: CategoryIds.agriculture,
    details:
        'Sourcing fermented, dried cocoa beans for processing. Suppliers '
        'should provide bean count, moisture content and certifications.',
  ),
];

/// Adds the fixture suppliers, products and buying requests to [trade].
FakeTradeRepository withMarketplaceFixtures(FakeTradeRepository trade) {
  for (final s in mockSuppliers) {
    trade.suppliers[s.id] = s;
  }
  for (final p in mockProducts) {
    trade.products[p.id] = p;
  }
  for (final r in mockBuyingRequests) {
    trade.requests[r.id] = r;
  }
  return trade;
}
