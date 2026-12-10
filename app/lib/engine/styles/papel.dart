import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import 'layered_color.dart';
import 'style_generator.dart';

final class PapelGenerator implements StyleGenerator {
  const PapelGenerator();

  @override
  String get id => 'papel';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/papel.frag';

  // Softness controls the penumbra, grain the paper fiber and amount the
  // number of cutouts. A variant changes the angles and shapes of the cuts.
  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final pigments = <OkLab>[];
    _uniformsFor(recipe, size, pigments: pigments);
    return pigments;
  }

  @override
  List<double> uniformsFor(Recipe recipe, Size size) =>
      _uniformsFor(recipe, size);

  List<double> _uniformsFor(Recipe recipe, Size size, {List<OkLab>? pigments}) {
    final rng = layoutRng(recipe, 0x50415045);
    final palette = styleColors(recipe);
    final ground = lightestColorIndex(palette);
    final count = 5 + (3 * recipe.amount).round();
    final colors = [...labUniforms(palette[ground])];
    pigments?.add(palette[ground]);
    final cuts = <double>[];
    final waves = <double>[];
    var previous = ground;
    var angle = rng.range(0, 2 * detPi);
    final aspect = size.height / size.width;
    for (var i = 0; i < 8; i++) {
      if (palette.length > 1) {
        // Draw from every color except the preceding cutout.
        final draw = rng.range(0, (palette.length - 1).toDouble()).floor();
        previous = draw < previous ? draw : draw + 1;
      }
      colors.addAll(labUniforms(palette[previous]));
      if (i < count) pigments?.add(palette[previous]);
      angle += rng.range(-.56, .56) + (rng.nextDouble() < .32 ? 2.4 : 0);
      final cosine = detCos(angle);
      // Keep cuts diagonal or vertical even when several layers nearly align.
      final dx = cosine.sign * (.43 + .57 * cosine.abs());
      final dy = detSin(angle).sign * detSqrt((1 - dx * dx).clamp(0, 1));
      final half = (dx.abs() + dy.abs() * aspect) * .5;
      final cover = .9 - i * .74 / (count - 1) + rng.range(-.033, .033);
      cuts.addAll([dx, dy, half * (2 * cover - 1), rng.range(.032, .086)]);
      waves.addAll([
        rng.range(3, 7),
        rng.range(0, 2 * detPi),
        rng.range(7, 13),
        rng.range(0, 2 * detPi),
      ]);
    }
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      count.toDouble(),
      rng.range(0, 2 * detPi),
      ...colors,
      ...cuts,
      ...waves,
    ];
  }
}
