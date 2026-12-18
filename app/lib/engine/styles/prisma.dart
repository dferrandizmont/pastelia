import '../detmath.dart';
import '../oklab.dart';
import '../palette.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

final class PrismaGenerator implements StyleWithVariants {
  const PrismaGenerator();

  @override
  String get id => 'prisma';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/prisma.frag';

  static const _slots = 6;

  // Centers run in staggered rows. Color conflicts are checked between
  // horizontal and vertical neighbors before jittering the centers.
  static const _centers = [
    (.20, .13),
    (.80, .16),
    (.17, .85),
    (.83, .88),
    (.34, .47),
    (.73, .55),
  ];
  static const _neighbors = [
    (0, 1),
    (0, 2),
    (1, 3),
    (2, 3),
    (0, 4),
    (2, 4),
    (1, 5),
    (3, 5),
    (4, 5),
  ];

  List<OkLab> _pigments(Recipe recipe) {
    final palette = recipe.effectivePalette;
    final rng = Rng(recipe.seed ^ 0x5052434F);
    final minimum = palette.length.clamp(4, _slots);
    final count = rng.range(minimum.toDouble(), _slots + 1.0).floor();
    final indices = [for (var i = 0; i < count; i++) i % palette.length];
    var best = [...indices];
    var bestScore = 100;
    for (var attempt = 0; attempt < 16; attempt++) {
      shuffle(indices, rng);
      var score = 0;
      for (final (a, b) in _neighbors) {
        if (b >= count) continue;
        if (conflictingMallaColors(palette, indices[a], indices[b])) score += 4;
        if (indices[a] == indices[b]) score++;
      }
      if (score < bestScore) {
        best = [...indices];
        bestScore = score;
        if (score == 0) break;
      }
    }
    return [for (final index in best) palette[index].toLab()];
  }

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      _pigments(recipe);

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final rng = layoutRng(recipe, 0x50524953);
    final pigments = _pigments(recipe);
    final angle = rng.range(-detPi / 18, detPi / 18);
    final direction = rng.pick(const [-1.0, 1.0]);
    final drift = rng.range(-.46, .46);
    final phase = rng.nextDouble();
    final reflection = rng.range(.22, .78);
    final masses = <double>[];
    for (final (x, y) in _centers.take(pigments.length)) {
      masses.addAll([
        .5 + direction * (x - .5) + drift * (y - .5) + rng.range(-.16, .16),
        y + rng.range(-.13, .13),
        1 / rng.range(.29, .54),
        1 / rng.range(.22, .40),
      ]);
    }
    // Vary the rhythm of seed renders at the default setting while keeping
    // the endpoints at exactly 12 and 34 reeds.
    final amount = recipe.amount;
    final density = 22 * amount + 4 * amount * (1 - amount) * rng.range(-4, 4);
    return [
      size.width,
      size.height,
      12.0 + density.round(),
      recipe.softness,
      recipe.grain,
      detCos(angle),
      detSin(angle),
      phase,
      reflection,
      ...masses,
      for (var i = pigments.length; i < _slots; i++) ...[0, 0, 0, 0],
      for (final pigment in pigments) ...labUniform(pigment),
      for (var i = pigments.length; i < _slots; i++) ...[0, 0, 0],
    ];
  }
}
