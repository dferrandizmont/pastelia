import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/engine/detmath.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/prisma.dart';
import 'package:pastelia/engine/styles/styles.dart';

const _generator = PrismaGenerator();
const _size = (width: 270.0, height: 600.0);
const _massOffset = 9;
const _pigmentOffset = _massOffset + 6 * 4;

void main() {
  test('pr1 recipes resolve and Prisma is in both galleries', () {
    final style = styleFor('prisma', engineVersion: 1)!;
    expect(style.available, isTrue);
    expect(styleForCodePrefix('pr1'), same(style));
    expect(styleFor('prisma', engineVersion: 2), isNull);
    expect(styles['prisma'], same(style));
    expect(Recipe.supportedStyles, contains('prisma'));
    final recipe = Recipe(seed: 7, style: 'prisma');
    final catalog = Catalog(featured: [recipe]);
    final slot = Catalog.styles.indexOf('prisma');
    expect(slot, 13);
    expect(catalog.recipeAt(0, style: 'prisma'), same(recipe));
    expect(catalog.findNearby(recipe, 0), slot);
    const code = 'pr1-00000007-d';
    expect(recipe.toCode(), code);
    expect(Recipe.fromCode(code).toCode(), code);
    expect(Recipe.hasUnsupportedCodePrefix(code), isFalse);
  });

  test('variants change geometry and replay deterministically', () {
    final original = Recipe(seed: 7, style: 'prisma');
    final baseline = _generator.uniformsFor(original, _size);
    expect(
      _generator.uniformsFor(Recipe(seed: 8, style: 'prisma'), _size),
      isNot(baseline),
    );
    for (final index in [1, 7, 0xffffffff]) {
      final variant = original.anotherVersion(index)!;
      final code = variant.toCode();
      final restored = Recipe.fromCode(code);
      final actual = _generator.uniformsFor(variant, _size);
      expect(restored.toJson(), variant.toJson());
      expect(_generator.uniformsFor(restored, _size), actual);
      expect(
        actual.sublist(5, _pigmentOffset),
        isNot(baseline.sublist(5, _pigmentOffset)),
      );
      expect(actual.skip(_pigmentOffset), baseline.skip(_pigmentOffset));
      expect(variant.anotherVersion(0)!.toCode(), original.toCode());
    }

    final recolored = original.nextVersion(changePalette: true)!;
    expect(recolored.variant, 1);
    expect(recolored.paletteOverride, isNotNull);
    expect(
      _generator.uniformsFor(recolored, _size).skip(_pigmentOffset),
      isNot(baseline.skip(_pigmentOffset)),
    );
  });

  test('lens density, controls and mass geometry stay in range', () {
    final counts = <int>{};
    final defaultDensities = <double>{};
    for (var seed = 0; seed <= 64; seed++) {
      for (final amount in [0.0, .5, 1.0]) {
        final recipe = Recipe(
          seed: seed,
          style: 'prisma',
          amount: amount,
          softness: amount,
          grain: 1 - amount,
        );
        final values = _generator.uniformsFor(recipe, _size);
        expect(values, hasLength(_pigmentOffset + 6 * 3));
        expect(values.every((value) => value.isFinite), isTrue);
        expect(values.take(2), [_size.width, _size.height]);
        expect(values.sublist(3, 5), [amount, 1 - amount]);
        final density = values[2];
        expect(density, density.roundToDouble());
        expect(density, switch (amount) {
          0.0 => 12,
          1.0 => 34,
          _ => inInclusiveRange(19, 27),
        });
        if (amount == .5) defaultDensities.add(density);
        final [cos, sin, phase, reflection] = values.sublist(5, _massOffset);
        expect(cos * cos + sin * sin, closeTo(1, 1e-8));
        expect(sin.abs(), lessThanOrEqualTo(detSin(detPi / 18)));
        expect(cos, greaterThan(0));
        expect(phase, allOf(greaterThanOrEqualTo(0), lessThan(1)));
        expect(reflection, inInclusiveRange(.22, .78));
        final count = _generator.paintedPigmentsFor(recipe, _size).length;
        counts.add(count);
        for (var i = 0; i < 6; i++) {
          final start = _massOffset + 4 * i;
          final [x, y, rx, ry] = values.sublist(start, start + 4);
          if (i < count) {
            expect(x, inInclusiveRange(-.2, 1.2));
            expect(y, inInclusiveRange(0, 1.02));
            expect(rx, inInclusiveRange(1 / .54, 1 / .29));
            expect(ry, inInclusiveRange(1 / .40, 1 / .22));
          } else {
            expect([x, y, rx, ry], [0, 0, 0, 0]);
          }
        }
      }
    }
    expect(counts, {4, 5, 6});
    expect(defaultDensities.length, greaterThan(1));
  });

  test('painted pigments match active slots and retain every user color', () {
    const user = [
      OkLch(.85, .060, 24),
      OkLch(.88, .056, 26),
      OkLch(.83, .067, 172),
      OkLch(.72, .080, 245),
    ];
    (double, double, double) lab(OkLab c) => (c.l, c.a, c.b);
    for (final (family, palette) in [
      (PaletteFamily.pastel, null),
      (PaletteFamily.terrosa, null),
      for (var count = 1; count <= 4; count++)
        (PaletteFamily.terrosa, user.take(count).toList()),
    ]) {
      for (final variant in [0, 7, 0xffffffff]) {
        final recipe = Recipe(
          seed: 8,
          style: 'prisma',
          paletteFamily: family,
          paletteOverride: palette,
          variant: variant,
        );
        final pigments = _generator.paintedPigmentsFor(recipe, _size).map(lab);
        final expected = recipe.effectivePalette.map((c) => lab(c.toLab()));
        expect(pigments.toSet(), expected.toSet());
        final uniforms = _generator.uniformsFor(recipe, _size);
        for (final (i, (l, a, b)) in pigments.indexed) {
          final offset = _pigmentOffset + 3 * i;
          expect(uniforms.sublist(offset, offset + 3), [l, a, b]);
        }
        expect(
          uniforms.skip(_pigmentOffset + 3 * pigments.length),
          everyElement(0),
        );
      }
    }
  });
}
