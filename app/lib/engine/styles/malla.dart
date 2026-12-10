import '../malla.dart' as malla;
import '../oklab.dart';
import '../recipe.dart';
import 'style_generator.dart';

final class MallaGenerator implements StyleGenerator {
  const MallaGenerator();

  @override
  String get id => 'malla';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/malla.frag';

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      malla.paintedPigments(recipe);

  @override
  List<double> uniformsFor(Recipe recipe, Size size) =>
      uniformsAtSize(malla.fromRecipe(recipe), size);

  // Keep the legacy float32 parameters and write the physical size separately.
  List<double> uniformsAtSize(malla.MallaParams params, Size size) => [
    size.width,
    size.height,
    ...params.uniforms.skip(2),
  ];
}
