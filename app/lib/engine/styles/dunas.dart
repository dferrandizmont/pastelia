import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

final class DunasGenerator implements StyleWithVariants {
  const DunasGenerator();

  @override
  String get id => 'dunas';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/dunas.frag';

  static const _layoutSalt = 0x44554E41;

  static int _foldCount(Recipe recipe) =>
      2 +
      (3 * recipe.amount + Rng(recipe.seed ^ _layoutSalt).nextDouble()).floor();

  static List<OkLch> _shuffledColors(Recipe recipe, Rng rng) {
    final colors = recipe.effectivePalette;
    shuffle(colors, rng);
    return colors;
  }

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final colors = _shuffledColors(recipe, Rng(recipe.seed ^ 0x4455434F));
    return colors.take(_foldCount(recipe) + 1).map((color) => color.toLab());
  }

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final rng = layoutRng(recipe, _layoutSalt);
    final colorRng = Rng(recipe.seed ^ 0x4455434F);
    final colors = _shuffledColors(recipe, colorRng);
    final aspect = size.height / size.width;
    // Amount controls the number of folds. Softness opens the crests and
    // softens the within-face shading. Grain controls the paper texture.
    final count = _foldCount(recipe);
    final start = rng.range(0, 2 * detPi);
    final shapes = <double>[];
    final warps = <double>[];
    final crests = <double>[];
    final waves = <double>[];
    final lights = <double>[];
    final shadows = <double>[];

    for (var i = 0; i < 6; i++) {
      if (i > count) {
        shapes.addAll(const [0, 0, 1, 1]);
        warps.addAll(const [1, 0, 0, 0]);
        crests.addAll(const [1, 0, 0, 0]);
        waves.addAll(const [0, 0]);
        lights.addAll(const [0, 0, 0]);
        shadows.addAll(const [0, 0, 0]);
        continue;
      }
      final base = i == 0;
      final angle = start + i * (2 * detPi / count) + rng.range(-.36, .36);
      final x = base ? .5 : .5 + detCos(angle) * rng.range(.40, .72);
      final y = base
          ? .5 * aspect
          : aspect * (.5 + detSin(angle) * rng.range(.44, .68));
      final rx = base ? 1.1 : rng.range(.53, .86);
      final ry = base ? 1.6 : rng.range(1.0, 1.68);
      final rotation = base ? rng.range(-.66, .75) : rng.range(-.82, .82);
      final cos = detCos(rotation);
      final sin = detSin(rotation);
      final direction = rng.pick(const [-1.0, 1.0]);
      final color = colors[i % colors.length];
      final shade = _shade(
        color,
        colorRng.range(.072, .096),
        colorRng.range(7, 16),
      );

      shapes.addAll([x, y, rx, ry]);
      warps.addAll([
        cos,
        sin,
        base ? 0 : rng.range(.015, .048),
        rng.range(0, 2 * detPi),
      ]);
      crests.addAll([
        direction * cos,
        direction * sin,
        rng.range(-.19, .19) * rx,
        rng.range(.018, .052),
      ]);
      waves.addAll([rng.range(2.8, 5.4), rng.range(0, 2 * detPi)]);
      lights.addAll(labUniform(color.toLab()));
      shadows.addAll(labUniform(shade.toLab()));
    }

    return [
      size.width,
      size.height,
      count + 1.0,
      recipe.softness,
      recipe.grain,
      ...shapes,
      ...warps,
      ...crests,
      ...waves,
      ...lights,
      ...shadows,
    ];
  }

  OkLch _shade(OkLch color, double depth, double shift) {
    final hue = color.h % 360;
    // Yellow-greens move toward mint, warm yellows toward amber. Lowering
    // lightness while keeping these hues in the yellow-green band reads olive.
    final shadowHue = switch (hue) {
      >= 68 && < 109 => 61.0,
      >= 109 && < 153 => 158.0,
      >= 37 && < 68 => hue - shift * .65,
      _ => hue + shift,
    };
    final chroma =
        color.c * .91 +
        ((shadowHue == 61 || shadowHue == 158) && color.c > .025 ? .008 : 0);
    return OkLch(
      (color.l - depth).clamp(0, 1).toDouble(),
      chroma,
      shadowHue,
    ).fitSrgb();
  }
}
