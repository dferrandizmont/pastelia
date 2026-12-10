import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'style_generator.dart';

final class SedaGenerator implements StyleGenerator {
  const SedaGenerator();

  @override
  String get id => 'seda';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/seda.frag';

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      recipe.effectivePalette.map((color) => color.toLab());

  // Softness flattens the folds and broadens their sheen. Grain controls
  // fine fabric texture. Amount increases fold frequency and deformation.
  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final layout = Rng((recipe.seed ^ 0x53454441) + recipe.variant);
    final remaining = paintedPigmentsFor(recipe, size).toList();
    var lightest = 0;
    for (var i = 1; i < remaining.length; i++) {
      if (remaining[i].l > remaining[lightest].l) lightest = i;
    }
    final ramp = <OkLab>[remaining.removeAt(lightest)];
    while (remaining.isNotEmpty) {
      var nearest = 0;
      for (var i = 1; i < remaining.length; i++) {
        if (_rampDistance(ramp.last, remaining[i]) <
            _rampDistance(ramp.last, remaining[nearest])) {
          nearest = i;
        }
      }
      ramp.add(remaining.removeAt(nearest));
    }
    final phases = List.generate(8, (_) => layout.range(0, 2 * detPi));
    final angle = layout.range(0, 2 * detPi);
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      (ramp.length - 1).toDouble(),
      for (final color in [
        ...ramp,
        ...List.filled(9 - ramp.length, ramp.last),
      ]) ...[color.l, color.a, color.b],
      ...phases,
      detCos(angle),
      detSin(angle),
      layout.range(6.7, 8.5) + 2.8 * recipe.amount,
      layout.range(.14, .23) + .075 * recipe.amount,
    ];
  }

  double _rampDistance(OkLab a, OkLab b) {
    final ca = detSqrt(a.a * a.a + a.b * a.b);
    final cb = detSqrt(b.a * b.a + b.b * b.b);
    final alignment = (a.a * b.a + a.b * b.b) / (ca * cb + 1e-8);
    return a.distanceSquared(b) + .022 * (1 - alignment);
  }
}
