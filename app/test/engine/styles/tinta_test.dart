import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/tinta.dart';

import 'style_cases.dart';

void main() {
  testStyle(
    id: 'tinta',
    prefix: 'ti1',
    paletteSlots: (uniforms) => uniforms.getRange(7, 16), // three inks
  );

  test('variants keep the same active inks from a three-color palette', () {
    const palette = [
      OkLch(.85, .045, 40),
      OkLch(.85, .045, 140),
      OkLch(.85, .045, 260),
    ];
    const generator = TintaGenerator();
    for (final (seed, inkCount) in [(1, 3), (7, 2)]) {
      final recipe = Recipe(
        style: 'tinta',
        seed: seed,
        paletteOverride: palette,
      );
      final inks = [
        for (final ink
            in recipe.fittedPalette
                .take(inkCount)
                .map((color) => color.toLab())) ...[ink.l, ink.a, ink.b],
      ];
      final original = generator.uniformsFor(recipe, styleSize);
      for (final variant in [0, 2, 3]) {
        final uniforms = generator.uniformsFor(
          recipe.anotherVersion(variant)!,
          styleSize,
        );
        final activeInks = [
          for (var plate = 0; plate < 3; plate++)
            if (uniforms[34 + 16 * plate + 2] > 0)
              ...uniforms.getRange(7 + 3 * plate, 10 + 3 * plate),
        ];
        expect(activeInks, inks, reason: 'seed $seed, variant $variant');
        if (variant > 0) {
          expect(uniforms.getRange(28, 34), isNot(original.getRange(28, 34)));
          expect(uniforms.skip(34), isNot(original.skip(34)));
        }
      }
    }
  });
}
