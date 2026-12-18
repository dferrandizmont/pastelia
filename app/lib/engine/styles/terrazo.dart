import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

/// Composition of the aggregate across the slab.
enum _Spread { balanced, diagonal, quietTop, palladiana }

typedef _Pigments = ({OkLab ground, List<OkLab> inks, List<double> weights});

/// Polished pastel terrazzo.
///
/// The shader scatters the aggregate on four rotated cell grids whose sizes
/// halve from one to the next, so the count of pieces grows with the inverse
/// square of their size (a power law). Each piece is the Voronoi cell of its
/// site shrunk towards the site with a random factor per edge, which yields
/// convex, angular and often elongated fractures. Two finer grids add the
/// mineral dust of the matrix. Only the 3 x 3 cells around a pixel are read on
/// each grid, so the cost does not depend on how many pieces are visible.
final class TerrazoGenerator implements StyleWithVariants {
  const TerrazoGenerator();

  @override
  String get id => 'terrazo';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/terrazo.frag';

  /// Pigment slots in the shader: up to five inks and two neutral stones.
  static const pigmentSlots = 8;

  /// Aggregate grids, from the largest pieces to the smallest.
  static const layerCount = 4;

  /// Dust grids of the matrix.
  static const dustCount = 2;

  // Cell size (short-side units), presence, smallest and largest shrink.
  static const _layers = [
    (cell: .300, presence: .55, low: .50, high: .82),
    (cell: .150, presence: .62, low: .42, high: .78),
    (cell: .072, presence: .62, low: .38, high: .72),
    (cell: .034, presence: .66, low: .34, high: .68),
  ];

  // Cell size, presence and speck radius range (cell units).
  static const _dust = [
    (cell: .0150, presence: .58, low: .10, high: .24),
    (cell: .0072, presence: .62, low: .11, high: .26),
  ];

  _Pigments _pigments(Recipe recipe) {
    final palette = lightestFirst(recipe.effectivePalette);
    final base = palette.first;
    final ground = base.toLab();
    // Close samples keep their hue. Move their lightness away from the ground
    // so the pieces stay readable even with one supplied color.
    final direction = base.l >= .55 ? -1 : 1;
    OkLab shade(OkLch ink, double separation) =>
        OkLch(base.l + direction * separation, ink.c, ink.h).fitSrgb().toLab();
    OkLab apart(OkLab lab, OkLch ink) =>
        ground.distanceSquared(lab) < .05 * .05 ? shade(ink, .06) : lab;

    final inks = <OkLab>[
      for (final ink in palette.skip(1).take(5)) apart(ink.toLab(), ink),
    ];
    if (inks.isEmpty) inks.addAll([shade(base, .06), shade(base, .105)]);
    shuffle(inks, layoutRng(recipe, 0x54455049));

    // Neutral stones: a warm gray and a bone white. They keep the slab
    // natural with any palette and stay quiet next to pastel inks.
    final warm = _neutral(ground, base.l >= .55 ? -.105 : .12, .015, 48);
    final bone = _neutral(
      ground,
      base.l >= .9 ? -.065 : (base.l >= .55 ? .05 : .2),
      .012,
      88,
    );
    final share = .74 / inks.length;
    // The warm gray goes last: the largest pieces never draw it.
    return (
      ground: ground,
      inks: [...inks, bone, warm],
      weights: [for (final _ in inks) share, .16, .10],
    );
  }

  static OkLab _neutral(OkLab ground, double shift, double chroma, double hue) {
    var step = shift >= 0 ? .03 : -.03;
    var l = (ground.l + shift).clamp(.05, .975).toDouble();
    var lab = OkLch(l, chroma, hue).fitSrgb().toLab();
    // A neutral can land on top of a near-white or near-gray ground; push it
    // further until it reads as its own stone.
    for (var i = 0; i < 16 && ground.distanceSquared(lab) < .05 * .05; i++) {
      if (l + step > .975 || l + step < .05) step = -step;
      l += step;
      lab = OkLch(l, chroma, hue).fitSrgb().toLab();
    }
    return lab;
  }

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final pigments = _pigments(recipe);
    return [pigments.ground, ...pigments.inks];
  }

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final pigments = _pigments(recipe);
    final rng = layoutRng(recipe, 0x54455252);
    final spread = rng.pick(_Spread.values);
    final short = size.width < size.height ? size.width : size.height;
    final width = size.width / short;
    final height = size.height / short;
    final scale = rng.range(.88, 1.12);
    final density = .80 + .40 * recipe.amount;

    final noiseX = rng.range(0, 256).floorToDouble();
    final noiseY = rng.range(0, 256).floorToDouble();

    // A broad, faint reflection across the polished slab.
    final sheenAngle = rng.range(.55, 1.05) * (rng.nextDouble() < .5 ? 1 : -1);
    final sheenX = detCos(sheenAngle);
    final sheenY = detSin(sheenAngle);
    final sheenOffset =
        rng.range(.25, .75) * width * sheenX +
        rng.range(.2, .8) * height * sheenY;

    // Density field: presence scales along a direction across the slab.
    var densityX = 0.0;
    var densityY = 1.0;
    var densityStrength = 0.0;
    switch (spread) {
      case _Spread.balanced || _Spread.palladiana:
        break;
      case _Spread.diagonal:
        final angle =
            rng.range(.6, 1.0) + (rng.nextDouble() < .5 ? 0 : detPi / 2);
        densityX = detCos(angle);
        densityY = detSin(angle);
        densityStrength = rng.range(.45, .7);
      case _Spread.quietTop:
        densityStrength = rng.range(.4, .6);
    }
    final densityCenter = .5 * (width * densityX + height * densityY);

    final mean = _mean(pigments.inks, pigments.weights);
    final bigLimit = 1 - pigments.weights.last;
    var cumulative = 0.0;
    final pigmentUniforms = <double>[];
    for (var i = 0; i < pigmentSlots; i++) {
      if (i < pigments.inks.length) {
        cumulative += pigments.weights[i];
        final last = i == pigments.inks.length - 1;
        pigmentUniforms
          ..addAll(labUniform(pigments.inks[i]))
          ..add(last ? 1.0 : cumulative);
      } else {
        // Padding repeats the last ink above any hash value.
        pigmentUniforms
          ..addAll(labUniform(pigments.inks.last))
          ..add(2.0);
      }
    }

    final layerUniforms = <double>[];
    final frameUniforms = <double>[];
    for (final (index, layer) in _layers.indexed) {
      final big = spread == _Spread.palladiana && index == 0;
      layerUniforms.addAll([
        layer.cell * scale * (big ? 1.25 : 1),
        (layer.presence * density * (big ? 1.35 : 1)).clamp(0, .95).toDouble(),
        big ? .58 : layer.low,
        big ? .86 : layer.high,
      ]);
      frameUniforms.addAll(_frame(rng));
    }
    final dustUniforms = <double>[];
    final dustFrames = <double>[];
    for (final dust in _dust) {
      dustUniforms.addAll([
        dust.cell * scale,
        (dust.presence * density).clamp(0, .95).toDouble(),
        dust.low,
        dust.high,
      ]);
      dustFrames.addAll(_frame(rng));
    }

    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      noiseX,
      noiseY,
      ...labUniform(pigments.ground),
      ...labUniform(mean),
      sheenX,
      sheenY,
      sheenOffset,
      .011,
      densityX,
      densityY,
      densityStrength,
      densityCenter,
      bigLimit,
      ...pigmentUniforms,
      ...layerUniforms,
      ...frameUniforms,
      ...dustUniforms,
      ...dustFrames,
    ];
  }

  /// Rotation (cosine, sine) and offset (cells) of one grid.
  static List<double> _frame(Rng rng) {
    final angle = rng.range(0, 2 * detPi);
    return [
      detCos(angle),
      detSin(angle),
      rng.range(0, 64).floorToDouble() + rng.nextDouble(),
      rng.range(0, 64).floorToDouble() + rng.nextDouble(),
    ];
  }

  static OkLab _mean(List<OkLab> inks, List<double> weights) {
    var l = 0.0;
    var a = 0.0;
    var b = 0.0;
    var total = 0.0;
    for (var i = 0; i < inks.length; i++) {
      l += inks[i].l * weights[i];
      a += inks[i].a * weights[i];
      b += inks[i].b * weights[i];
      total += weights[i];
    }
    return OkLab(l / total, a / total, b / total);
  }
}
