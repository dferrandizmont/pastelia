import 'dart:math' show max;

import '../oklab.dart';
import '../recipe.dart';
import 'layered_color.dart';
import 'style_generator.dart';

const _columns = 4;
const _rows = 9;
const _moduleSlots = 12;

typedef _Module = ({
  int x,
  int y,
  int width,
  int height,
  int shape,
  int rotation,
  int ground,
  int ink,
});

final class ModuloGenerator implements StyleGenerator {
  const ModuloGenerator();

  @override
  String get id => 'modulo';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/modulo.frag';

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
    final rng = layoutRng(recipe, 0x4D4F4455);
    final palette = styleColors(recipe);
    final lightest = lightestColorIndex(palette);
    final colors = [palette.removeAt(lightest), ...palette];
    if (recipe.paletteOverride == null) {
      final ground = colors.first;
      colors[0] = OkLab(ground.l.clamp(.94, 1), ground.a * .75, ground.b * .75);
    }
    if (colors.length == 1) {
      final base = colors.first;
      colors.add(OkLab(base.l + (base.l > .5 ? -.12 : .12), base.a, base.b));
    }

    final modules = <_Module>[];
    final occupied = List<bool>.filled(_columns * _rows, false);

    void place(int x, int y, int width, int height) {
      final tall = width < height;
      final shapes = switch ((width, tall)) {
        (2, _) => const [0, 1, 1, 2],
        (_, true) => const [3, 4],
        _ => const [0, 1, 2, 5],
      };
      final shape = rng.pick(shapes);
      final rotation = rng.pick(tall ? const [0, 2] : const [0, 1, 2, 3]);
      final ground = rng.nextDouble() < (width == 2 ? .48 : .28)
          ? 1 + rng.range(0, colors.length - 1.0).floor()
          : 0;
      final inks = [
        for (var i = 0; i < colors.length; i++)
          if (i != ground) i,
      ];
      final contrasting = inks
          .where(
            (i) => colors[i].distanceSquared(colors[ground]) >= .045 * .045,
          )
          .toList();
      final ink = rng.pick(contrasting.isEmpty ? inks : contrasting);
      modules.add((
        x: x,
        y: y,
        width: width,
        height: height,
        shape: shape,
        rotation: rotation,
        ground: ground,
        ink: ink,
      ));
      for (var dy = 0; dy < height; dy++) {
        for (var dx = 0; dx < width; dx++) {
          occupied[(y + dy) * _columns + x + dx] = true;
        }
      }
    }

    // Reserve room at one edge. Placing squares on paired rows leaves
    // even-length runs in each column for the tall pieces.
    final firstRow = rng.nextDouble() < .85 ? 1 : 0;
    final endRow = firstRow + _rows - 1;
    final availableBands = [for (var y = firstRow; y < endRow; y += 2) y];
    final squares = rng.nextDouble() < .35 + .5 * recipe.amount ? 3 : 2;
    for (var i = 0; i < squares; i++) {
      final y = rng.pick(availableBands);
      availableBands.remove(y);
      place(rng.range(0, _columns - 1.0).floor(), y, 2, 2);
    }

    final filledCells =
        18 + (5 * recipe.amount).floor() + (recipe.amount == 1 ? 2 : 0);
    final tallCount = max(2, (filledCells - 4 * squares - 3) ~/ 2);
    final tallSlots = <(int, int)>[];
    for (var x = 0; x < _columns; x++) {
      for (var y = firstRow; y < endRow; y += 2) {
        if (occupied[y * _columns + x]) continue;
        final start = y;
        while (y + 2 < endRow && !occupied[(y + 2) * _columns + x]) {
          y += 2;
        }
        // Leave a cell at each end of some runs to offset the vertical pieces.
        final offset = y > start && rng.nextDouble() < .55 ? 1 : 0;
        for (var top = start + offset; top <= y - offset; top += 2) {
          tallSlots.add((x, top));
        }
      }
    }
    for (var i = 0; i < tallCount; i++) {
      final slot = rng.pick(tallSlots);
      tallSlots.remove(slot);
      place(slot.$1, slot.$2, 1, 2);
    }

    final singleSlots = [
      for (var y = firstRow; y < endRow; y++)
        for (var x = 0; x < _columns; x++)
          if (!occupied[y * _columns + x]) (x, y),
    ];
    final singles = filledCells - 4 * squares - 2 * tallCount;
    for (var i = 0; i < singles; i++) {
      final slot = rng.pick(singleSlots);
      singleSlots.remove(slot);
      place(slot.$1, slot.$2, 1, 1);
    }

    pigments?.addAll([
      colors.first,
      for (final m in modules) ...[colors[m.ground], colors[m.ink]],
    ]);
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      for (var i = 0; i < 9; i++)
        ...labUniforms(i < colors.length ? colors[i] : colors.first),
      for (final m in modules) ...[
        m.x.toDouble(),
        m.y.toDouble(),
        m.width.toDouble(),
        m.height.toDouble(),
      ],
      for (var i = modules.length; i < _moduleSlots; i++) ...[0, 0, 0, 0],
      for (final m in modules) ...[
        m.shape.toDouble(),
        m.rotation.toDouble(),
        m.ground.toDouble(),
        m.ink.toDouble(),
      ],
      for (var i = modules.length; i < _moduleSlots; i++) ...[0, 0, 0, 0],
    ];
  }
}
