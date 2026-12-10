import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import 'layered_color.dart';
import 'style_generator.dart';

final class CapasGenerator implements StyleGenerator {
  const CapasGenerator();

  @override
  String get id => 'capas';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/capas.frag';

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      styleColors(recipe);

  // Softness changes the shadows' strength and spread, grain adds surface
  // texture, and amount sets the band count. Variants change the widths,
  // tilt and wave phases along the same color path.
  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final rng = layoutRng(recipe, 0x43415041);
    final palette = colorPath(styleColors(recipe));
    final colors = (recipe.seed ~/ 9).isOdd
        ? palette.reversed.toList()
        : palette;
    final angle = rng.range(.49, .85) * (rng.nextDouble() < .5 ? -1 : 1);
    final dx = detSin(angle);
    final dy = detCos(angle);
    final amplitude = rng.range(.024, .044);
    double phase() => rng.range(0, 2 * detPi);
    final shape = [
      dx,
      dy,
      amplitude,
      phase(),
      rng.range(3.2, 5.6),
      phase(),
      rng.range(6, 9),
      phase(),
      rng.range(1.8, 3.4),
      rng.range(1, 2.4),
    ];
    final half = (dx.abs() + dy.abs() * size.height / size.width) * .5;
    final bound = half + amplitude * 2.6 + .04;
    final count = 20 + (recipe.amount * 9).round();
    final widths = List.generate(
      count,
      (_) =>
          rng.nextDouble() < .17 ? rng.range(2.35, 4.65) : rng.range(.65, 1.65),
    );
    final total = widths.reduce((a, b) => a + b);
    final edges = <double>[];
    final labs = <double>[];
    var position = -bound;
    for (final width in widths) {
      final step = width / total * 2 * bound;
      final t = (position + step / 2 + bound) / (2 * bound);
      edges.add(position);
      final color = _samplePath(colors, t);
      labs.addAll(
        labUniforms(
          recipe.paletteOverride == null ? _lightenYellow(color) : color,
        ),
      );
      position += step;
    }
    for (var i = count; i < 29; i++) {
      edges.add(bound);
      labs.addAll(labs.sublist(labs.length - 3));
    }
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      ...shape,
      ...edges,
      bound,
      ...labs,
    ];
  }
}

OkLab _samplePath(List<OkLab> colors, double t) {
  if (colors.length == 1) return colors.single;
  final position = t * (colors.length - 1);
  final index = position.floor();
  return mixRamp(colors[index], colors[index + 1], position - index);
}

// Keep the yellow-green part of a mixed ramp as pale as the input yellows.
// In particular, a sage-to-terracotta transition can otherwise turn olive.
OkLab _lightenYellow(OkLab color) {
  final chroma = detSqrt(color.a * color.a + color.b * color.b);
  if (chroma < 1e-4 || color.l >= .925) return color;
  final t = ((color.b / chroma - .62) / .19).clamp(0.0, 1.0);
  return OkLab(
    color.l + (.925 - color.l) * t * t * (3 - 2 * t),
    color.a,
    color.b,
  );
}
