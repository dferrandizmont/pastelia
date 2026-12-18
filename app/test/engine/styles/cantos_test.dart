import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/cantos.dart';
import 'package:pastelia/engine/styles/styles.dart';

const _generator = CantosGenerator();
const _size = (width: 270.0, height: 600.0);
const _shapeStart = 11;
const _formStart = _shapeStart + 7 * 4;
const _paintStart = _formStart + 7 * 4;

void main() {
  test('ct1 recipes resolve and Cantos is published', () {
    final recipe = Recipe(seed: 42, style: 'cantos');
    final style = styleFor('cantos', engineVersion: 1)!;
    expect(style.available, isTrue);
    expect(styleForCodePrefix('ct1'), same(style));
    expect(styleForCodePrefix('ct2'), isNull);
    expect(styles['cantos'], same(style));
    expect(Recipe.supportedStyles, contains('cantos'));
    expect(recipe.toCode(), 'ct1-0000002a-d');
    expect(Recipe.fromCode(recipe.toCode()).toJson(), recipe.toJson());
  });

  test('layouts and palettes repeat from the code at any variant index', () {
    final recipe = Recipe(
      seed: 42,
      style: 'cantos',
      paletteOverride: const [OkLch(.86, .062, 7)],
    );
    final base = _generator.uniformsFor(recipe, _size);
    expect(recipe.anotherVersion(0)!.toCode(), recipe.toCode());
    for (final index in [1, 7, 0xffffffff]) {
      final variant = recipe.anotherVersion(index)!;
      final restored = Recipe.fromCode(variant.toCode());
      final uniforms = _generator.uniformsFor(variant, _size);
      expect(
        uniforms.sublist(_shapeStart, _paintStart),
        isNot(base.sublist(_shapeStart, _paintStart)),
      );
      expect(_generator.uniformsFor(restored, _size), uniforms);
      expect(
        _generator.paintedPigmentsFor(variant, _size).map(_lab),
        _generator.paintedPigmentsFor(recipe, _size).map(_lab),
      );
    }

    final recolored = recipe.nextVersion(
      changePalette: true,
      generatedFamily: PaletteFamily.terrosa,
    )!;
    expect(recolored.variant, 1);
    expect(recolored.paletteOverride, isNot(recipe.paletteOverride));
    expect(Recipe.fromCode(recolored.toCode()).toJson(), recolored.toJson());
  });

  test('piece counts, bounds, rotations and material controls are valid', () {
    for (final seed in [0, for (var i = 1; i <= 24; i++) i, 0xffffffff]) {
      for (final (amount, count) in [(0.0, 3), (.25, 4), (.5, 5), (1.0, 7)]) {
        final recipe = Recipe(
          style: 'cantos',
          seed: seed,
          amount: amount,
          softness: amount,
          grain: 1 - amount,
        );
        final uniforms = _generator.uniformsFor(recipe, _size);
        expect(uniforms, hasLength(95));
        expect(uniforms.every((value) => value.isFinite), isTrue);
        expect(uniforms.take(5), [270, 600, count, amount, 1 - amount]);
        for (var i = 0; i < count; i++) {
          final shape = _shapeStart + 4 * i;
          final form = _formStart + 4 * i;
          expect(uniforms[shape], inInclusiveRange(-.10, 1.10));
          expect(uniforms[shape + 1], inInclusiveRange(0, 1.04));
          expect(uniforms[shape + 2], inInclusiveRange(.14, .68));
          expect(uniforms[shape + 3], inInclusiveRange(.10, .42));
          final cos = uniforms[form];
          final sin = uniforms[form + 1];
          expect(cos * cos + sin * sin, closeTo(1, 1e-10));
          expect(uniforms[form + 2].abs(), inInclusiveRange(.10, .22));
          expect(uniforms[form + 3], inInclusiveRange(-.17, .17));
        }
      }
    }
  });

  test('reports the ground and active paint slots for every palette size', () {
    const custom = [
      OkLch(.85, .050, 10),
      OkLch(.86, .050, 11),
      OkLch(.76, .079, 183),
      OkLch(.94, .033, 89),
    ];
    for (final family in PaletteFamily.values) {
      for (final palette in [
        null,
        for (var i = 1; i <= 4; i++) custom.sublist(0, i),
      ]) {
        for (final amount in [0.0, 1.0]) {
          final recipe = Recipe(
            style: 'cantos',
            seed: 8,
            variant: 7,
            amount: amount,
            paletteFamily: family,
            paletteOverride: palette,
          );
          final uniforms = _generator.uniformsFor(recipe, _size);
          final count = uniforms[2].toInt();
          final painted = _generator
              .paintedPigmentsFor(recipe, _size)
              .map(_lab);
          final fitted = recipe.effectivePalette.map((c) => _lab(c.toLab()));
          final ground = _slot(uniforms, 8);
          expect(painted, [
            ground,
            for (var i = 0; i < count; i++)
              _slot(uniforms, _paintStart + 4 * i),
          ]);
          expect(painted.skip(1), everyElement(isIn(fitted)));
          if (amount == 1) expect(painted.skip(1), containsAll(fitted));
        }
      }
    }
  });
}

(double, double, double) _lab(OkLab c) => (c.l, c.a, c.b);

(double, double, double) _slot(List<double> values, int index) =>
    (values[index], values[index + 1], values[index + 2]);
