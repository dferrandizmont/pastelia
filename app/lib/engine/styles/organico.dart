import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

typedef _Cutout = ({
  List<double> position,
  List<double> shape,
  List<double> detail,
  OkLab color,
});

final class OrganicoGenerator implements StyleWithVariants {
  const OrganicoGenerator();

  @override
  String get id => 'organico';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/organico.frag';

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
    // The base seed selects the mode and palette. Variants change the drawing
    // within that mode. Amount sets density, softness opens the paper edges.
    const modes = [1, 2, 0, 2, 1, 2, 1, 0, 2, 1, 2, 1];
    final mode = modes[(recipe.seed - 1) % modes.length];
    final rng = layoutRng(recipe, 0x4F524741);
    final palette = recipe.effectivePalette;
    final order = lightestFirst(palette);
    final tone = order.first;
    final base = tone.toLab();
    if (recipe.paletteOverride != null &&
        order.every(
          (color) => base.distanceSquared(color.toLab()) < .04 * .04,
        )) {
      final direction = tone.l > .50 ? -1 : 1;
      for (final step in [.08, .16, .24]) {
        order.add(OkLch(tone.l + direction * step, tone.c, tone.h).fitSrgb());
      }
    }
    final colors = order.map((tone) => tone.toLab()).toList();
    final dark =
        recipe.effectiveOrganicoAccent?.color.toLab() ??
        order.reduce((a, b) => a.l <= b.l ? a : b).toLab();
    final colorRng = Rng(recipe.seed ^ 0x4F52414D);
    final aspect = size.height / size.width;
    final (shapes, warps) = switch (mode) {
      1 => _pieces(rng, colorRng, aspect, recipe.amount, colors, dark),
      2 => _bands(rng, colorRng, aspect, recipe.amount, colors, dark),
      _ => (
        _leaves(rng, colorRng, aspect, recipe.amount, colors, dark),
        <double>[],
      ),
    };
    pigments?.addAll([
      if (mode == 0) colors.first,
      for (final shape in shapes) shape.color,
    ]);
    return [
      size.width,
      size.height,
      mode.toDouble(),
      recipe.softness,
      recipe.grain,
      rng.range(0, 2 * detPi),
      shapes.length.toDouble(),
      ...labUniform(colors.first),
      ...warps,
      ...List<double>.filled(12 - warps.length, 0),
      for (var i = 0; i < 16; i++)
        if (i < shapes.length)
          ...shapes[i].position
        else ...const [0.0, 0.0, 0.0, 1.0],
      for (var i = 0; i < 16; i++)
        if (i < shapes.length) ...shapes[i].shape else ...const [0.0, 1.0],
      for (var i = 0; i < 16; i++)
        if (i < shapes.length)
          ...shapes[i].detail
        else ...const [0.0, 0.0, 0.0, 0.0],
      for (var i = 0; i < 16; i++)
        if (i < shapes.length)
          ...labUniform(shapes[i].color)
        else ...const [0.0, 0.0, 0.0],
    ];
  }
}

_Cutout _shape(
  double kind,
  double x,
  double y,
  double rotation,
  double size,
  double parameter,
  OkLab color, {
  List<double> detail = const [0, 0, 0, 0],
}) => (
  position: [x, y, rotation, size],
  shape: [kind, parameter],
  detail: detail,
  color: color,
);

(List<_Cutout>, List<double>) _pieces(
  Rng rng,
  Rng colorRng,
  double aspect,
  double amount,
  List<OkLab> colors,
  OkLab dark,
) {
  final rows = 4 + (2 * amount + colorRng.nextDouble()).floor();
  final darkRow = colorRng.pick(List.generate(rows - 2, (i) => i + 1));
  final darkSide = colorRng.pick(const [0, 1]);
  final sites = <_Cutout>[];
  for (var row = 0; row < rows; row++) {
    final y = (row + .5) / rows;
    for (var side = 0; side < 2; side++) {
      final x = side * .56 + rng.range(.06, .38);
      final py = (y + rng.range(-.30, .30) / rows) * aspect;
      final featured = row == darkRow && side == darkSide;
      final neighbors = [
        // Contrast with the same or adjacent row before jittering the sites.
        for (final site in sites.skip(row == 0 ? 0 : (row - 1) * 2)) site.color,
        // A custom palette can include the featured tone among its light inks.
        if ((row - darkRow).abs() <= 1) dark,
      ];
      final color = featured ? dark : _ink(colorRng, colors, neighbors);
      final weight = featured ? rng.range(.18, .24) : rng.range(0, .075);
      sites.add(_shape(0, x, py, weight, 1, 1, color));
    }
  }
  return (
    sites,
    [
      rng.range(.08, .15),
      rng.range(3, 5),
      rng.range(.035, .065),
      rng.range(7, 10),
      for (var i = 0; i < 4; i++) rng.range(0, 2 * detPi),
      0,
      0,
      0,
      0,
    ],
  );
}

(List<_Cutout>, List<double>) _bands(
  Rng rng,
  Rng colorRng,
  double aspect,
  double amount,
  List<OkLab> colors,
  OkLab dark,
) {
  final angle = rng.range(.52, 1.12) * rng.pick(const [-1.0, 1.0]);
  final x = detCos(angle);
  final y = detSin(angle);
  final frequency = 1.9 + 1.55 * amount + rng.range(-.14, .14);
  final ramp = <OkLab>[colors.first];
  while (ramp.length < 4) {
    final unused = colors.where((color) => !ramp.contains(color)).toList();
    ramp.add(
      _ink(colorRng, unused.isEmpty ? colors : unused, [ramp.last, dark]),
    );
  }
  ramp.add(dark);
  return (
    [for (final tone in ramp) _shape(0, 0, 0, 0, 1, 1, tone)],
    [
      x,
      y,
      frequency,
      rng.range(3.0, 5.2) - frequency * (.5 * x + aspect * .5 * y),
      rng.range(.255, .36),
      rng.range(3, 4.4),
      rng.range(0, 2 * detPi),
      rng.range(0, 2 * detPi),
      rng.range(.051, .082),
      rng.range(6, 9),
      rng.range(0, 2 * detPi),
      rng.range(0, 2 * detPi),
    ],
  );
}

List<_Cutout> _leaves(
  Rng rng,
  Rng colorRng,
  double aspect,
  double amount,
  List<OkLab> colors,
  OkLab stemColor,
) {
  final elements = <_Cutout>[];
  final spots = [
    (.13, .22),
    (.86, .28),
    (.12, .53),
    (.86, .58),
    (.28, .82),
    (.77, .87),
  ];
  shuffle(spots, rng);
  final count = amount < .43 ? 2 : 3;

  for (var i = 0; i < count; i++) {
    final (sx, sy) = spots[i];
    final x = sx + rng.range(-.075, .075);
    final y = (sy + rng.range(-.055, .055)) * aspect;
    final inks = [colors.first, for (final e in elements) e.color];
    elements.add(
      _shape(
        0,
        x,
        y,
        rng.range(0, detPi),
        rng.range(.34, .51),
        rng.range(.67, 1.10),
        _ink(colorRng, colors, inks),
        detail: [
          rng.range(.06, .12),
          rng.range(.05, .11),
          rng.range(.022, .052),
          rng.range(0, 2 * detPi),
        ],
      ),
    );
  }
  final blobs = elements.toList();
  final branches = amount > .70 ? 2 : 1;
  for (var branch = 0; branch < branches; branch++) {
    final side = branch == 1 ? 2 : rng.pick(const [0, 0, 1, 2]);
    final (bx, by, angle) = switch (side) {
      0 => (
        rng.range(.24, .73),
        aspect + .03,
        -detPi / 2 + rng.range(-.26, .26),
      ),
      1 => (-.035, aspect * rng.range(.59, .87), rng.range(-1.03, -.63)),
      _ => (1.035, aspect * rng.range(.44, .75), -detPi + rng.range(.63, 1.03)),
    };
    final c = detCos(angle);
    final s = detSin(angle);
    final half = rng.range(.46, .64);
    final bend = rng.range(-.29, .29);
    final cx = bx + c * half;
    final cy = by + s * half;
    elements.add(
      _shape(
        2,
        cx,
        cy,
        angle,
        half,
        rng.range(.010, .015),
        stemColor,
        detail: [bend, 0, 0, 0],
      ),
    );

    final round = rng.nextDouble() < .38;
    final leaves = branches == 2 ? 4 : (amount < .42 ? 4 : 5);
    var sign = rng.pick(const [-1.0, 1.0]);
    var previous = stemColor;
    for (var i = 0; i <= leaves; i++) {
      final terminal = i == leaves;
      final x = terminal ? half : half * (-.44 + 1.20 * i / leaves);
      final y = bend * x * x;
      final lx = cx + c * x - s * y;
      final ly = cy + s * x + c * y;
      final leafAngle =
          angle +
          detAtan2(2 * bend * x, 1) +
          (terminal ? 0 : sign * rng.range(.65, 1.02));
      sign = -sign;
      final length = rng.range(.139, .190) * (1 - .24 * i / leaves);
      final width =
          length * (round ? rng.range(.62, .72) : rng.range(.32, .40));
      final px = lx + detCos(leafAngle) * length;
      final py = ly + detSin(leafAngle) * length;
      final color = _ink(colorRng, colors, [
        previous,
        colors.first,
        for (final blob in blobs) blob.color,
      ]);
      elements.add(
        _shape(
          1,
          px,
          py,
          leafAngle,
          length,
          width,
          color,
          detail: [rng.range(-.23, .23), 0, 0, 0],
        ),
      );
      previous = color;
    }
  }

  if (elements.length < 16) {
    final x = rng.range(.20, .80);
    final y = aspect * rng.range(.14, .41);
    final arch = rng.nextDouble() < .34;
    final color = _ink(colorRng, colors, [
      colors.first,
      for (final b in blobs) b.color,
    ]);
    elements.add(
      _shape(
        arch ? 4 : 3,
        x,
        y,
        rng.range(0, 2 * detPi),
        arch ? rng.range(.14, .20) : rng.range(.064, .096),
        .36,
        color,
      ),
    );
  }
  return elements;
}

OkLab _ink(Rng rng, List<OkLab> colors, List<OkLab> neighbors) {
  final options = [...colors];
  shuffle(options, rng);
  var best = options.first;
  var bestDistance = -1.0;
  for (final color in options) {
    var nearest = 1.0;
    for (final other in neighbors) {
      final distance = color.distanceSquared(other);
      if (distance < nearest) nearest = distance;
    }
    if (nearest >= .066 * .066) return color;
    if (nearest > bestDistance) {
      best = color;
      bestDistance = nearest;
    }
  }
  return best;
}
