import 'package:material_ui/material_ui.dart';

/// Maps a category's `iconKey` (a plain string that can live in the
/// database) to a Material icon. Keeps Flutter types out of the data model.
abstract final class CategoryIcons {
  static const Map<String, IconData> _icons = {
    'agriculture': Icons.agriculture_rounded,
    'minerals': Icons.terrain_rounded,
    'energy': Icons.oil_barrel_rounded,
    'industrial': Icons.factory_rounded,
    'textiles': Icons.checkroom_rounded,
    'electronics': Icons.memory_rounded,
    'construction': Icons.foundation_rounded,
    'chemicals': Icons.science_rounded,
    'timber': Icons.forest_rounded,
    'machinery': Icons.precision_manufacturing_rounded,
  };

  static IconData of(String iconKey) =>
      _icons[iconKey] ?? Icons.category_rounded;
}
