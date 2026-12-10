import 'dart:typed_data';

import 'detmath.dart';
import 'malla_layout.dart';
import 'oklab.dart';
import 'palette.dart';
import 'recipe.dart';

final class MallaParams {
  MallaParams._(List<double> values)
    : uniforms = Float32List.fromList(values).asUnmodifiableView();

  /// Float slots in shader declaration order. The first two are placeholders
  /// for the physical width and height, which are supplied by the renderer.
  final Float32List uniforms;
}

const _maxPoints = 9;

int _pointCount(Recipe recipe) => 5 + (4 * recipe.amount).round();

List<int> _pointColors(
  MallaLayout layout,
  List<OkLch> colors,
  int count,
  bool legacyConflict,
) {
  // Keep the accent visible if the point count is smaller than the palette.
  // Shuffle the full palette so changing amount never moves the sites.
  final replaceLastWithAccent = layout.colors.indexOf(0) >= count;
  final colorIndices = [
    for (var i = 0; i < count; i++)
      replaceLastWithAccent && i == count - 1 ? 0 : layout.colorAt(i),
  ];
  if (legacyConflict) {
    // Replay variant codes issued before variant creation could report failure.
    for (var i = 0; i < count; i++) {
      for (var j = 0; j < i; j++) {
        if (layout.areAdjacent(i, j) &&
            conflictingMallaColors(colors, colorIndices[i], colorIndices[j])) {
          colorIndices[i] = 0;
          break;
        }
      }
    }
  }
  return colorIndices;
}

Iterable<OkLab> paintedPigments(Recipe recipe) {
  final colors = recipe.effectivePalette;
  final (:layout, :legacyConflict, rng: _) = mallaComposition(
    recipe.seed,
    recipe.variant,
    colors,
  );
  return _pointColors(
    layout,
    colors,
    _pointCount(recipe),
    legacyConflict,
  ).map((index) => colors[index].toLab());
}

MallaParams fromRecipe(Recipe recipe) {
  final count = _pointCount(recipe);
  final colors = recipe.effectivePalette;
  final (:layout, :rng, :legacyConflict) = mallaComposition(
    recipe.seed,
    recipe.variant,
    colors,
  );
  final palette = [for (final color in colors) color.toLab()];
  final colorIndices = _pointColors(layout, colors, count, legacyConflict);

  final outsideAlongX = rng.pick([true, false]);
  final positions = <double>[];
  final pointColors = <double>[];
  final radiusWeight = <double>[];
  for (var i = 0; i < _maxPoints; i++) {
    final cell = layout.cells[i];
    final col = cell % 3;
    final row = cell ~/ 3;
    var x = 0.08 + 0.42 * col + rng.range(-0.17, 0.17);
    var y = 0.08 + 0.42 * row + rng.range(-0.17, 0.17);
    if (i == 0) {
      final bleed = rng.range(0.025, 0.12);
      if (outsideAlongX) {
        x = col == 0 ? -bleed : 1 + bleed;
      } else {
        y = row == 0 ? -bleed : 1 + bleed;
      }
    }
    final color = palette[i < count ? colorIndices[i] : 0];
    final radius = (0.18 + 0.29 * recipe.softness) * rng.range(0.82, 1.18);
    final weight = rng.range(0.82, 1.18);
    positions.addAll(i < count ? [x, y] : [0, 0]);
    pointColors.addAll(i < count ? [color.l, color.a, color.b] : [0, 0, 0]);
    radiusWeight.addAll(i < count ? [radius, weight] : [1, 0]);
  }

  final warp = <double>[];
  for (var octave = 0; octave < 3; octave++) {
    final frequency = 1 + 0.85 * octave;
    warp.addAll([
      rng.range(3.1, 5.3) * frequency,
      rng.range(3.1, 5.3) * frequency,
      rng.range(0, 2 * detPi),
      rng.range(0, 2 * detPi),
    ]);
  }
  return MallaParams._([
    0,
    0,
    count.toDouble(),
    ...positions,
    ...pointColors,
    ...radiusWeight,
    ...warp,
    0.025 + 0.105 * recipe.amount,
    (2 + 9 * recipe.grain) / 255,
    0.85,
  ]);
}
