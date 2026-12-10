import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'style_generator.dart';

enum _Contour { disk, wash, band }

final class TintaGenerator implements StyleGenerator {
  const TintaGenerator();

  @override
  String get id => 'tinta';
  @override
  int get engineVersion => 1;
  @override
  String get shaderAsset => 'shaders/tinta.frag';

  static int _inkCount(int seed) =>
      Rng(seed ^ 0x54494E54).pick(const [2, 3, 3]);

  static List<OkLab> _inks(List<OkLch> palette) => [
    palette.first.toLab(),
    palette[palette.length ~/ 2].toLab(),
    palette.last.toLab(),
  ];

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      _inks(recipe.effectivePalette).take(_inkCount(recipe.seed));

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final seed = recipe.seed ^ 0x54494E54;
    final inkCount = _inkCount(recipe.seed);
    // Keep the approved layouts' draw order after moving the ink choice.
    final layout = Rng(seed + recipe.variant)..nextUint32();
    final palette = recipe.effectivePalette;
    final inks = _inks(palette);
    final paper =
        (recipe.paletteOverride == null
                ? const OkLch(.963, .015, 88)
                : OkLch(.963, palette.first.c.clamp(0, .018), palette.first.h))
            .fitSrgb()
            .toLab();

    // Work in short-side units, with the same layouts on either orientation.
    final shortSide = size.width < size.height ? size.width : size.height;
    final longSide =
        (size.width > size.height ? size.width : size.height) / shortSide;
    final shifts = [
      for (var i = 0; i < 3; i++)
        (x: layout.range(-.018, .018), y: layout.range(-.018, .018)),
    ];
    final contours = layout.pick(const [
      [_Contour.wash, _Contour.band, _Contour.disk],
      [_Contour.band, _Contour.disk, _Contour.band],
      [_Contour.disk, _Contour.wash, _Contour.wash],
      [_Contour.wash, _Contour.disk, _Contour.band],
      [_Contour.disk, _Contour.band, _Contour.disk],
      [_Contour.wash, _Contour.wash, _Contour.band],
    ]);
    final plates = List.generate(3, (_) => <_Shape>[]);
    final firstPlate = layout.pick(List.generate(inkCount, (i) => i));
    final rise = layout.nextDouble() < .5 ? 1 : -1;
    final mirror = layout.nextDouble() < .5;
    final spacing = layout.pick(const [0, 0, 1, 2]);
    final anchors = switch (spacing) {
      1 => [
        layout.range(.13, .32),
        layout.range(.32, .49),
        layout.range(.67, .86),
      ],
      2 => [
        layout.range(.05, .28),
        layout.range(.49, .69),
        layout.range(.69, .88),
      ],
      _ => [
        layout.range(-.06, .30),
        layout.range(.32, .68),
        layout.range(.70, 1.06),
      ],
    };
    for (final (index, contour) in contours.indexed) {
      final anchor = anchors[index];
      final side = layout.range(.14, .86);
      final plate = (firstPlate + index) % inkCount;
      plates[plate].add(
        _Shape.create(
          layout,
          contour,
          mirror ? 1 - side : side,
          (rise > 0 ? anchor : 1 - anchor) * longSide,
        ),
      );
    }

    // Repeat one contour on a different plate. Its shifted edge remains
    // visible through the overprint, including with a one-color palette.
    final source = plates[firstPlate].first;
    final echo = plates[(firstPlate + 1) % inkCount];
    final offset = layout.range(.05, .14);
    final echoScale = layout.range(.78, 1.02);
    echo.add(
      _Shape(
        source.x + (mirror ? -offset : offset),
        source.y + rise * offset * .65,
        source.rx * echoScale,
        source.ry * echoScale,
        source.cosine,
        source.sine,
        source.contour,
        source.bend,
      ),
    );
    final spare = plates[(firstPlate + inkCount - 1) % inkCount];
    if (spare.length < 2) {
      final x = layout.range(.15, .85);
      final y = layout.range(.16, .84) * longSide;
      final r = layout.range(.085, .20);
      spare.add(_Shape(x, y, r, r, 1, 0, _Contour.disk, 0));
    }

    // Calibrate the union of the printed contours. Cropping and overlaps
    // vary by seed, so the sum of individual areas would overestimate it.
    final registered = [
      for (final (i, plate) in plates.indexed)
        for (final shape in plate)
          _Shape(
            shape.x + shifts[i].x,
            shape.y + shifts[i].y,
            shape.rx,
            shape.ry,
            shape.cosine,
            shape.sine,
            shape.contour,
            shape.bend,
          ),
    ];
    final target = .48 + .13 * recipe.amount + layout.range(-.025, .025);
    var small = .25;
    var large = 4.0;
    for (var step = 0; step < 8; step++) {
      final scale = (small + large) * .5;
      var covered = 0;
      const columns = 22;
      const rows = 38;
      for (var y = 0; y < rows; y++) {
        for (var x = 0; x < columns; x++) {
          final px = (x + .5) / columns;
          final py = (y + .5) * longSide / rows;
          for (final shape in registered) {
            if (shape.contains(px, py, scale)) {
              covered++;
              break;
            }
          }
        }
      }
      if (covered < target * columns * rows) {
        small = scale;
      } else {
        large = scale;
      }
    }
    final scale = (small + large) * .5;
    final screenAngles = [.22, .72, 1.24];
    final angleOffset = layout.range(-.09, .09);
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      paper.l,
      paper.a,
      paper.b,
      for (final ink in inks) ...[ink.l, ink.a, ink.b],
      for (final (i, angle) in screenAngles.indexed) ...[
        detCos(angle + angleOffset),
        detSin(angle + angleOffset),
        layout.range(42, 52) + i * 5,
        layout.range(.72, .96),
      ],
      for (final shift in shifts) ...[shift.x, shift.y],
      for (final plate in plates) ...[
        for (final shape in plate) ...shape.uniforms(scale),
        for (var i = plate.length; i < 2; i++) ...List.filled(8, 0.0),
      ],
    ];
  }
}

final class _Shape {
  const _Shape(
    this.x,
    this.y,
    this.rx,
    this.ry,
    this.cosine,
    this.sine,
    this.contour,
    this.bend,
  );

  factory _Shape.create(Rng rng, _Contour contour, double x, double y) {
    final (rx, ry, bend) = switch (contour) {
      _Contour.disk => (rng.range(.32, .66), 0.0, 0.0),
      _Contour.wash => (
        rng.range(.40, .78),
        rng.range(.28, .52),
        rng.range(-.65, .65),
      ),
      _Contour.band => (
        rng.range(.65, 1.15),
        rng.range(.15, .35),
        rng.range(-.62, .62),
      ),
    };
    final angle = rng.range(-1.3, 1.3);
    return _Shape(
      x,
      y,
      rx,
      ry == 0 ? rx : ry,
      detCos(angle),
      detSin(angle),
      contour,
      bend,
    );
  }

  final double x, y, rx, ry, cosine, sine, bend;
  final _Contour contour;

  // Match the shader's contour at unit distance.
  bool contains(double px, double py, double scale) {
    final dx = (px - x) / scale;
    final dy = (py - y) / scale;
    var u = (dx * cosine + dy * sine) / rx;
    var v = (dy * cosine - dx * sine) / ry;
    switch (contour) {
      case _Contour.disk:
        break;
      case _Contour.wash:
        u -= bend * (v.clamp(-1, 1) * v.clamp(-1, 1) - .35);
        v += bend * .32 * u.clamp(-1, 1);
      case _Contour.band:
        final t = u.clamp(-1, 1);
        v -= bend * (t * t - .35);
        final distance = u.abs() - .45;
        u = distance > 0 ? distance / .55 : 0;
    }
    return u * u + v * v <= 1;
  }

  List<double> uniforms(double scale) => [
    x,
    y,
    rx * scale,
    ry * scale,
    cosine,
    sine,
    contour.index.toDouble(),
    bend,
  ];
}
