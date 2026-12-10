import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'style_generator.dart';

final class VidrioGenerator implements StyleGenerator {
  const VidrioGenerator();

  @override
  String get id => 'vidrio';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/vidrio.frag';

  static List<OkLab> _orderedColors(Recipe recipe) {
    final ordered = recipe.effectivePalette.indexed.toList()
      ..sort((first, second) {
        final byLightness = second.$2.l.compareTo(first.$2.l);
        return byLightness == 0 ? first.$1.compareTo(second.$1) : byLightness;
      });
    return [for (final (_, color) in ordered) color.toLab()];
  }

  static int _edgeCount(Recipe recipe) => 5 + (4 * recipe.amount).round();

  static OkLab _spotColor(List<OkLab> palette, int i) =>
      palette[(i < 2 ? i + 2 : i - 1) % palette.length];

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final palette = _orderedColors(recipe);
    return [
      palette.first,
      palette[1 % palette.length],
      for (var i = 0; i < _edgeCount(recipe) + 2; i++) _spotColor(palette, i),
    ];
  }

  // Softness spreads the matte blur. Grain controls the frost and dither.
  // Amount adds discs around the panes and, at the high end, loose discs.
  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final layout = Rng((recipe.seed ^ 0x56494452) + recipe.variant);
    final palette = _orderedColors(recipe);
    final background = [palette.first, palette[1 % palette.length]];
    final aspect = size.height / size.width;
    final centersX = [
      layout.range(.30, .42),
      layout.range(.58, .70),
      layout.range(.34, .64),
    ];
    const centersY = [.37, .60, .80];
    final panes = [
      for (var i = 0; i < 3; i++)
        (
          x: centersX[i],
          y: aspect * centersY[i] + layout.range(-.05, .05),
          width: layout.range(.17, .245),
          height: layout.range(.28, .46),
          angle: (i.isOdd ? 1 : -1) * layout.range(.16, .43),
        ),
    ];
    final paneCorners = [
      for (final pane in panes)
        layout.nextDouble() < .5 ? pane.width * .98 : layout.range(.065, .12),
    ];
    final spots = <double>[
      for (var i = 0; i < 2; i++) ...[
        layout.range(.15, .85),
        aspect * layout.range(.22, .77),
        layout.range(.43, .58),
        .56,
      ],
    ];
    final edgeCount = _edgeCount(recipe);
    for (var i = 0; i < 9; i++) {
      final pane = panes[i % panes.length];
      final t = layout.range(0, 2 * detPi);
      final lx = detCos(t) * pane.width * .89;
      final ly = detSin(t) * pane.height * .87;
      final c = detCos(pane.angle);
      final s = detSin(pane.angle);
      final radius = layout.range(.117, .215);
      spots.addAll([
        if (i < 7) ...[
          pane.x + c * lx - s * ly,
          pane.y + s * lx + c * ly,
          radius,
        ] else ...[
          layout.range(.13, .87),
          aspect * layout.range(.28, .91),
          radius * .70,
        ],
        i < edgeCount ? .92 : 0,
      ]);
    }
    // Keep the color order fixed while the panes and discs move.
    final spotColors = [for (var i = 0; i < 11; i++) _spotColor(palette, i)];

    return [
      size.width,
      size.height,
      .045 + .09 * recipe.softness,
      recipe.grain,
      for (final color in background) ...[color.l, color.a, color.b],
      ...spots,
      for (final color in spotColors) ...[color.l, color.a, color.b],
      for (final pane in panes) ...[pane.x, pane.y, pane.width, pane.height],
      for (final (i, pane) in panes.indexed) ...[
        detCos(pane.angle),
        detSin(pane.angle),
        paneCorners[i],
      ],
    ];
  }
}
