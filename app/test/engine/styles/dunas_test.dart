import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/dunas.dart';

import 'a3_generator_cases.dart';

void main() {
  const generator = DunasGenerator();
  generatorTests(generator, 'du', 89);

  test('another version keeps all the light and shadow pigments', () {
    for (final amount in [.2, .5, 1.0]) {
      final recipe = Recipe(style: 'dunas', seed: 3, amount: amount);
      final original = generator.uniformsFor(recipe, size);
      for (final index in [1, 7, 0xffffffff]) {
        final variant = generator.uniformsFor(
          recipe.anotherVersion(index)!,
          size,
        );
        expect(variant[2], original[2]);
        expect(variant.sublist(5, 89), isNot(original.sublist(5, 89)));
        expect(variant.skip(89), original.skip(89));
      }
    }
  });

  test('shadow pigments steer away from the olive hue range', () {
    for (var seed = 0; seed <= 128; seed++) {
      final recipe = Recipe(style: 'dunas', seed: seed, amount: 1);
      final uniforms = generator.uniformsFor(recipe, size);
      for (var fold = 0; fold < uniforms[2]; fold++) {
        final i = 107 + 3 * fold;
        final color = OkLab(uniforms[i], uniforms[i + 1], uniforms[i + 2]);
        final lch = color.toLch();
        if (lch.c > .025) expect(lch.h < 68 || lch.h >= 153, isTrue);
      }
    }
  });
}
