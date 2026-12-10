import '../detmath.dart';
import '../oklab.dart';
import '../palette.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

typedef _Bounds = ({double left, double top, double right, double bottom});

typedef _Shape = ({
  int kind,
  double x,
  double y,
  double radius,
  double rotation,
  double parameter,
  List<_Bounds> bounds,
});

final class ComposicionGenerator implements StyleWithVariants {
  const ComposicionGenerator();

  @override
  String get id => 'composicion';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/composicion.frag';

  static const _colorSalt = 0x434F4C52;

  static List<OkLch> _orderedColors(Recipe recipe) {
    final palette = recipe.effectivePalette;
    return recipe.paletteOverride == null ? lightestFirst(palette) : palette;
  }

  static (OkLab, OkLab) _grounds(List<OkLch> ordered, List<OkLch> tones) {
    final ground = ordered.first.toLab();
    return (ground, _ink(tones, [ground]));
  }

  bool hasLightBackground(Recipe recipe) {
    final ordered = _orderedColors(recipe);
    final tones = [...ordered];
    shuffle(tones, Rng(recipe.seed ^ _colorSalt));
    final (first, second) = _grounds(ordered, tones);
    return first.l >= .82 && second.l >= .82;
  }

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
    final earthy = recipe.effectivePaletteFamily == PaletteFamily.terrosa;
    final ordered = _orderedColors(recipe);
    final colorRng = Rng(recipe.seed ^ _colorSalt);
    final tones = [...ordered];
    shuffle(tones, colorRng);
    final (ground, secondGround) = _grounds(ordered, tones);
    final accent = earthy && colorRng.nextDouble() < .28
        ? colorRng.pick([TerrosaTone.marron, TerrosaTone.marino]).color.toLab()
        : null;
    final flip = colorRng.nextDouble() < .5;
    final phase = colorRng.range(0, 2 * detPi);

    final rng = layoutRng(recipe, 0x434F4D50);
    // The shader maps both poster axes to the physical canvas, with the long
    // axes aligned. Use that mapping to keep the shared chord away from level.
    const aspect = 20 / 9;
    final usesArcs = rng.nextDouble() < .52;
    final arcs = usesArcs ? (rng.nextDouble() < .38 ? 3 : 2) : 1;
    final tilt = rng.pick(const [-1.0, 1.0]);
    final angle = switch (arcs) {
      3 => rng.range(1.40, 1.73) * tilt,
      2 =>
        rng.nextDouble() < .18
            ? rng.range(-.29, .29)
            : rng.range(1.02, 1.90) * tilt,
      _ => switch (rng.nextDouble()) {
        < .22 => rng.range(-.20, .20),
        < .68 => rng.range(.44, 1.02) * tilt,
        _ => rng.range(1.24, 1.80) * tilt,
      },
    };
    final tilted = _tiltSplit(angle, size, aspect);
    final rotation = rng.nextDouble() < .5 ? tilted : tilted + detPi;
    final nx = -detSin(rotation);
    final ny = detCos(rotation);
    final thickness = rng.range(.53, .68);
    final silhouette = _protagonistBounds(arcs, nx, ny, thickness);
    final left = silhouette.map((box) => box.left).reduce(_min);
    final right = silhouette.map((box) => box.right).reduce(_max);
    final top = silhouette.map((box) => box.top).reduce(_min);
    final bottom = silhouette.map((box) => box.bottom).reduce(_max);
    final width = switch (arcs) {
      3 => rng.range(.40, .53),
      2 when nx.abs() < .5 => rng.range(.54, .59),
      _ => rng.range(.43, .59),
    };
    final radius = _max(
      .35 / (right - left),
      _min(width / (right - left), aspect * .54 / (bottom - top)),
    );
    final x = rng.range(.34, .66) - (left + right) * radius / 2;
    final y = aspect * rng.range(.42, .58) - (top + bottom) * radius / 2;
    final offset = (x - .5) * nx + (y - aspect / 2) * ny;
    final hero = (
      kind: switch (arcs) {
        2 => 5,
        3 => 6,
        _ => 2,
      },
      x: x,
      y: y,
      radius: radius,
      rotation: rotation,
      parameter: thickness,
      bounds: [
        for (final box in silhouette)
          (
            left: x + box.left * radius,
            right: x + box.right * radius,
            top: y + box.top * radius,
            bottom: y + box.bottom * radius,
          ),
      ],
    );
    final figures = <_Shape>[hero];
    final mirror = rng.nextDouble() < .5;
    final reverse = rng.nextDouble() < .5;

    void place(int kind, double r, double parameter, double px, double py) {
      figures.add(
        _satellite(
          figures,
          aspect: aspect,
          kind: kind,
          radius: r,
          parameter: parameter,
          anchorX: mirror ? 1 - px : px,
          anchorY: (reverse ? 1 - py : py) * aspect,
        ),
      );
    }

    place(1, rng.range(.136, .15), 0, rng.range(.24, .45), rng.range(.14, .24));
    final diamondWidth = rng.range(.086, .11);
    final diamondRatio = rng.range(.64, .83);
    place(
      3,
      diamondWidth / diamondRatio,
      diamondRatio,
      rng.range(.57, .81),
      rng.range(.74, .88),
    );
    place(
      1,
      rng.range(.066, .091),
      0,
      rng.range(.19, .40),
      rng.range(.68, .84),
    );
    // The disk spans at least 5% along either poster axis, including when
    // the long poster axis maps to the physical width of a landscape canvas.
    place(
      1,
      rng.range(.025 * aspect, .064),
      0,
      rng.range(.63, .82),
      rng.range(.28, .40),
    );

    if (recipe.amount > rng.range(.32, .61)) {
      final halfWidth = rng.range(.063, .095);
      final ratio = rng.range(.61, .83);
      place(
        3,
        halfWidth / ratio,
        ratio,
        rng.range(.67, .82),
        rng.range(.12, .23),
      );
    }

    if (recipe.amount > .74 && rng.nextDouble() < .42) {
      final right = rng.nextDouble() < .5;
      final bottom = rng.nextDouble() < .5;
      final edge = rng.range(.16, .25);
      final cornerX = right ? 1.0 : 0.0;
      final cornerY = bottom ? aspect : 0.0;
      final box = (
        left: right ? 1 - edge : 0.0,
        right: right ? 1.0 : edge,
        top: bottom ? aspect - edge : 0.0,
        bottom: bottom ? aspect : edge,
      );
      if (_clearance(box, figures) >= .04) {
        figures.add((
          kind: rng.nextDouble() < .5 ? 4 : 7,
          x: cornerX,
          y: cornerY,
          radius: edge,
          rotation: right
              ? (bottom ? detPi : detPi / 2)
              : (bottom ? -detPi / 2 : 0),
          parameter: 0,
          bounds: [box],
        ));
      }
    }

    final colors = <OkLab>[];
    final field1 = flip ? secondGround : ground;
    final field2 = flip ? ground : secondGround;
    for (final (index, figure) in figures.indexed) {
      final neighbors = <OkLab>[
        if (figure.bounds.any(
          (box) => _splitRange(box, nx, ny, offset, aspect).$1 < .02,
        ))
          field1,
        if (figure.bounds.any(
          (box) => _splitRange(box, nx, ny, offset, aspect).$2 > -.02,
        ))
          field2,
        for (final box in figure.bounds)
          for (var i = 0; i < index; i++)
            if (_clearance(box, [figures[i]]) < .02) colors[i],
      ];
      final order = [...tones];
      shuffle(order, colorRng);
      colors.add(
        _ink(
          order,
          neighbors,
          accent: index == 4 ? accent : null,
          minimum: index == 0 ? .095 : .070,
        ),
      );
    }
    final arcInk = arcs > 1
        ? _ink(tones, [field1, field2, colors.first])
        : colors.first;
    pigments?.addAll([field1, field2, ...colors, arcInk]);
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      phase,
      figures.length.toDouble(),
      nx,
      ny,
      offset,
      aspect,
      ...labUniform(field1),
      ...labUniform(field2),
      for (var i = 0; i < 7; i++)
        if (i < figures.length) ...[
          figures[i].x,
          figures[i].y,
          figures[i].radius,
          figures[i].rotation,
        ] else ...const [0.0, 0.0, 1.0, 0.0],
      for (var i = 0; i < 7; i++)
        if (i < figures.length) ...[
          figures[i].kind.toDouble(),
          figures[i].parameter,
        ] else ...const [1.0, 0.0],
      for (var i = 0; i < 7; i++)
        if (i < colors.length)
          ...labUniform(colors[i])
        else ...const [0.0, 0.0, 0.0],
      ...labUniform(arcInk),
    ];
  }
}

double _min(double a, double b) => a < b ? a : b;
double _max(double a, double b) => a > b ? a : b;

double _tiltSplit(double angle, Size size, double aspect) {
  // The hero's straight edge lies on the split. Require a slope of about
  // 26° in physical pixels, after stretching and rotating the poster.
  const minSlope = .49;
  final landscape = size.width > size.height;
  final scale = landscape
      ? size.width / (size.height * aspect)
      : size.height / (size.width * aspect);
  final dx = detCos(angle);
  final dy = detSin(angle);
  final (run, rise) = landscape ? (dy * scale, dx) : (dx, dy * scale);
  if (rise.abs() >= minSlope * run.abs()) return angle;

  // Preserve the drawn quadrant and change only the slope.
  final minRise = landscape ? 1.0 : minSlope / scale;
  final minRun = landscape ? minSlope * scale : 1.0;
  return detAtan2(dy < 0 ? -minRise : minRise, dx < 0 ? -minRun : minRun);
}

// Bounds of the unit-radius half-circles projected onto the poster axes.
List<_Bounds> _protagonistBounds(
  int arcs,
  double nx,
  double ny,
  double thickness,
) {
  final step = 2 - thickness;
  return [
    for (var i = 0; i < arcs; i++)
      (
        left:
            (i - (arcs - 1) / 2) * step * ny -
            (nx * (i.isEven ? 1 : -1) < 0 ? 1 : ny.abs()),
        right:
            (i - (arcs - 1) / 2) * step * ny +
            (nx * (i.isEven ? 1 : -1) > 0 ? 1 : ny.abs()),
        top:
            -(i - (arcs - 1) / 2) * step * nx -
            (ny * (i.isEven ? 1 : -1) < 0 ? 1 : nx.abs()),
        bottom:
            -(i - (arcs - 1) / 2) * step * nx +
            (ny * (i.isEven ? 1 : -1) > 0 ? 1 : nx.abs()),
      ),
  ];
}

(double, double) _splitRange(
  _Bounds box,
  double nx,
  double ny,
  double offset,
  double aspect,
) {
  final left = (box.left - .5) * nx;
  final right = (box.right - .5) * nx;
  final top = (box.top - aspect / 2) * ny;
  final bottom = (box.bottom - aspect / 2) * ny;
  return (
    _min(left, right) + _min(top, bottom) - offset,
    _max(left, right) + _max(top, bottom) - offset,
  );
}

double _clearance(_Bounds box, List<_Shape> figures) {
  var nearest = double.infinity;
  for (final figure in figures) {
    for (final other in figure.bounds) {
      final dx = _max(other.left - box.right, box.left - other.right);
      final dy = _max(other.top - box.bottom, box.top - other.bottom);
      nearest = _min(nearest, _max(dx, dy));
    }
  }
  return nearest;
}

_Shape _satellite(
  List<_Shape> figures, {
  required double aspect,
  required int kind,
  required double radius,
  required double parameter,
  required double anchorX,
  required double anchorY,
}) {
  final halfWidth = kind == 3 ? radius * parameter : radius;
  final marginX = halfWidth + .043;
  final marginY = radius + .043;
  var score = double.infinity;
  late _Shape best;
  // Search around the intended grouping before reaching across the poster.
  for (var row = 0; row <= 20; row++) {
    final y = marginY + (aspect - 2 * marginY) * row / 20;
    for (var column = 0; column <= 16; column++) {
      final x = marginX + (1 - 2 * marginX) * column / 16;
      final distance = distanceSquared(x - anchorX, y - anchorY);
      if (distance >= score) continue;
      final bounds = (
        left: x - halfWidth,
        right: x + halfWidth,
        top: y - radius,
        bottom: y + radius,
      );
      final gap = _clearance(bounds, figures);
      final candidateScore = distance + 8 * _max(0, .05 - gap);
      if (candidateScore >= score) continue;
      score = candidateScore;
      best = (
        kind: kind,
        x: x,
        y: y,
        radius: radius,
        rotation: 0,
        parameter: parameter,
        bounds: [bounds],
      );
    }
  }
  return best;
}

OkLab _ink(
  List<OkLch> palette,
  List<OkLab> neighbors, {
  OkLab? accent,
  double minimum = .070,
}) {
  bool fits(OkLab color) => neighbors.every(
    (other) => color.distanceSquared(other) >= minimum * minimum,
  );
  if (accent != null && fits(accent)) return accent;
  for (final tone in palette) {
    final lab = tone.toLab();
    if (fits(lab)) return lab;
  }
  for (final step in const [.08, -.08, .15, -.15, .23, -.23, .33, -.33]) {
    for (final tone in palette) {
      final l = (tone.l + step).clamp(.06, .97).toDouble();
      final lab = OkLch(l, tone.c, tone.h).fitSrgb().toLab();
      if (fits(lab)) return lab;
    }
  }
  // With at most three neighbors (figures are spaced apart), steps across
  // the lightness range also cover narrow custom palettes.
  final tone = palette.first;
  for (var i = 0; i <= 12; i++) {
    final lab = OkLch(.02 + i * .08, tone.c, tone.h).fitSrgb().toLab();
    if (fits(lab)) return lab;
  }
  throw StateError('No contrasting pigment for Composición');
}
