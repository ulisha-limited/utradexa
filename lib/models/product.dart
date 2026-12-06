import 'package:flutter/foundation.dart' show immutable;

import 'json_utils.dart';

/// A product listed on the marketplace. Stored at `products/{id}`.
///
/// Prices are intentionally absent: B2B pricing on U-TRADE is negotiated
/// through quotations, so the UI never shows invented prices.
@immutable
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.description,
    required this.categoryId,
    required this.supplierId,
    required this.country,
    required this.unit,
    required this.imageUrl,
    required this.isVerified,
    required this.createdAt,
    this.minOrder,
    this.isActive = true,
  });

  factory Product.fromJson(Map<String, dynamic> json) => Product(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    categoryId: json['category_id'] as String,
    supplierId: json['supplier_id'] as String,
    country: json['country'] as String,
    unit: json['unit'] as String,
    imageUrl: json['image_url'] as String? ?? '',
    isVerified: json['is_verified'] as bool? ?? false,
    createdAt: parseDate(json['created_at']) ?? DateTime.now(),
    minOrder: json['min_order'] as String?,
    isActive: json['is_active'] as bool? ?? true,
  );

  final String id;
  final String name;
  final String description;
  final String categoryId;
  final String supplierId;

  /// Country (or region) of origin.
  final String country;

  /// Unit of trade, e.g. "Per Metric Tonne".
  final String unit;

  /// Either a bundled asset path (`assets/...`) or a remote URL
  /// (Firebase Storage). Empty means "no photo". `AppImage` handles all three.
  final String imageUrl;

  /// Denormalised copy of the supplier's verification status, convenient for
  /// list queries. The UI derives badges from the [Supplier] record itself.
  final bool isVerified;
  final DateTime createdAt;

  /// Minimum order quantity, e.g. "20 Metric Tonnes".
  final String? minOrder;

  /// Inactive (hidden) listings are only visible to their supplier.
  final bool isActive;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'category_id': categoryId,
    'supplier_id': supplierId,
    'country': country,
    'unit': unit,
    'image_url': imageUrl,
    'is_verified': isVerified,
    'created_at': createdAt.toIso8601String(),
    'min_order': minOrder,
    'is_active': isActive,
  };

  Product copyWith({
    String? id,
    String? name,
    String? description,
    String? categoryId,
    String? country,
    String? unit,
    String? imageUrl,
    String? Function()? minOrder,
    bool? isActive,
    bool? isVerified,
  }) => Product(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    categoryId: categoryId ?? this.categoryId,
    supplierId: supplierId,
    country: country ?? this.country,
    unit: unit ?? this.unit,
    imageUrl: imageUrl ?? this.imageUrl,
    isVerified: isVerified ?? this.isVerified,
    createdAt: createdAt,
    minOrder: minOrder != null ? minOrder() : this.minOrder,
    isActive: isActive ?? this.isActive,
  );

  @override
  bool operator ==(Object other) =>
      other is Product &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.categoryId == categoryId &&
      other.country == country &&
      other.unit == unit &&
      other.imageUrl == imageUrl &&
      other.minOrder == minOrder &&
      other.isActive == isActive;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    categoryId,
    country,
    unit,
    imageUrl,
    minOrder,
    isActive,
  );
}
