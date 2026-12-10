import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import 'layered_color.dart';
import 'style_generator.dart';

typedef _Hill = ({double x, double y, double falloff, double height});

final class RelieveGenerator implements StyleGenerator {
  const RelieveGenerator();

  @override
  String get id => 'relieve';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/relieve.frag';

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final (valley, peak) = _neighboringTones(styleColors(recipe));
    return [valley, peak];
  }

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final rng = layoutRng(recipe, 0x52454C49);
    final (valley, peak) = _neighboringTones(styleColors(recipe));
    final aspect = size.height / size.width;
    final side = rng.pick(const [0, 1]);
    final basin = rng.pick(const [0, 1, 2, 3]);
    final hills = <_Hill>[];
    for (var i = 0; i < 4; i++) {
      final x = (i + side).isEven ? rng.range(-.14, .44) : rng.range(.56, 1.14);
      final y = (i + rng.range(.15, .85)) / 4 * aspect;
      final sigma = rng.range(.32, .48);
      hills.add((
        x: x,
        y: y,
        falloff: .5 / (sigma * sigma),
        height: rng.range(.65, 1.05) * (i == basin ? -1 : 1),
      ));
    }
    final phase = List.generate(3, (_) => rng.range(0, 2 * detPi));
    final levels = (13 + 15 * recipe.amount + rng.range(0, 3)).roundToDouble();
    var low = double.infinity;
    var high = double.negativeInfinity;
    // Estimate the full height range for the target aspect ratio.
    for (var j = 0; j <= 56; j++) {
      final y = j / 56 * aspect;
      final wx = .09 * detSin(3.9 * y + phase[0]);
      final wy = .045 * detSin(4.5 * y + phase[2]);
      for (var i = 0; i <= 28; i++) {
        final x = i / 28;
        final px = x + wx;
        final py = y + wy + .10 * detSin(3.5 * x + phase[1]);
        var height = 0.0;
        for (final hill in hills) {
          final dx = px - hill.x;
          final dy = py - hill.y;
          height += hill.height * detExpNeg((dx * dx + dy * dy) * hill.falloff);
        }
        if (height < low) low = height;
        if (height > high) high = height;
      }
    }
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      ...labUniforms(valley),
      ...labUniforms(peak),
      for (final hill in hills) ...[hill.x, hill.y, hill.falloff, hill.height],
      ...phase,
      low,
      1 / (high - low),
      levels,
    ];
  }
}

(OkLab, OkLab) _neighboringTones(List<OkLab> colors) {
  final lch = colors.map((color) => color.toLch()).toList();
  var valley = colors.first;
  var peak = valley;
  var best = 0.0;
  for (var i = 0; i < colors.length; i++) {
    for (var j = i + 1; j < colors.length; j++) {
      final hueGap = ((lch[i].h - lch[j].h + 180) % 360 - 180).abs();
      if (hueGap > 60 && lch[i].c > .018 && lch[j].c > .018) continue;
      final lightnessGap = (colors[i].l - colors[j].l).abs();
      final distance = detSqrt(colors[i].distanceSquared(colors[j]));
      final score = lightnessGap + .35 * distance;
      if (score <= best) continue;
      best = score;
      (valley, peak) = colors[i].l <= colors[j].l
          ? (colors[i], colors[j])
          : (colors[j], colors[i]);
    }
  }
  return (valley, peak);
}
