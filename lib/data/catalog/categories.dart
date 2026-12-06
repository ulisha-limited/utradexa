import '../../models/category.dart';

/// Category identifiers referenced by other mock records.
abstract final class CategoryIds {
  static const agriculture = 'cat-agriculture-food';
  static const minerals = 'cat-minerals-metals';
  static const energy = 'cat-energy-petroleum';
  static const industrial = 'cat-industrial-products';
  static const textiles = 'cat-textiles-fashion';
  static const electronics = 'cat-electronics';
  static const construction = 'cat-construction-materials';
  static const chemicals = 'cat-chemicals';
  static const timber = 'cat-timber-forestry';
  static const machinery = 'cat-machinery-equipment';
}

const List<Category> productCategories = [
  Category(
    id: CategoryIds.agriculture,
    name: 'Agriculture & Food',
    iconKey: 'agriculture',
    sortOrder: 1,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.minerals,
    name: 'Minerals & Metals',
    iconKey: 'minerals',
    sortOrder: 2,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.energy,
    name: 'Energy & Petroleum',
    iconKey: 'energy',
    sortOrder: 3,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.industrial,
    name: 'Industrial Products',
    iconKey: 'industrial',
    sortOrder: 4,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.textiles,
    name: 'Textiles & Fashion',
    iconKey: 'textiles',
    sortOrder: 5,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.electronics,
    name: 'Electronics',
    iconKey: 'electronics',
    sortOrder: 6,
    isFeatured: true,
  ),
  Category(
    id: CategoryIds.construction,
    name: 'Construction Materials',
    iconKey: 'construction',
    sortOrder: 7,
  ),
  Category(
    id: CategoryIds.chemicals,
    name: 'Chemicals',
    iconKey: 'chemicals',
    sortOrder: 8,
  ),
  Category(
    id: CategoryIds.timber,
    name: 'Timber & Forestry',
    iconKey: 'timber',
    sortOrder: 9,
  ),
  Category(
    id: CategoryIds.machinery,
    name: 'Machinery & Equipment',
    iconKey: 'machinery',
    sortOrder: 10,
  ),
];
