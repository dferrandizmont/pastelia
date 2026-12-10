import '../oklab.dart';
import '../recipe.dart';

/// Physical dimensions passed to the generator, independent of Flutter.
typedef Size = ({double width, double height});

abstract interface class StyleGenerator {
  String get id;
  int get engineVersion;
  String get shaderAsset;

  /// Float slots in shader declaration order, including physical dimensions.
  List<double> uniformsFor(Recipe recipe, Size size);

  /// Pigments assigned to the active parts of this composition, including
  /// the inputs of color ramps. Unused shader slots are excluded.
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size);
}

/// A generator that supports every variant index for its valid recipes.
abstract interface class StyleWithVariants implements StyleGenerator {}
