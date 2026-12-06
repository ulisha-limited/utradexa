import 'package:flutter/foundation.dart' show immutable;

/// A product category / industry sector.
///
/// Maps to a future `categories` table.
@immutable
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.iconKey,
    this.sortOrder = 0,
    this.isFeatured = false,
  });

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String,
    name: json['name'] as String,
    iconKey: json['icon_key'] as String,
    sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    isFeatured: json['is_featured'] as bool? ?? false,
  );

  final String id;
  final String name;

  /// Stable key resolved to an icon in the UI layer (see `CategoryIcons`).
  final String iconKey;
  final int sortOrder;

  /// Featured categories are shown in the home screen's quick-access strip.
  final bool isFeatured;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon_key': iconKey,
    'sort_order': sortOrder,
    'is_featured': isFeatured,
  };

  @override
  bool operator ==(Object other) => other is Category && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
