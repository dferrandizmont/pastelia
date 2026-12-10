import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/organico.dart';
import 'package:pastelia/engine/styles/styles.dart';

import 'a3_generator_cases.dart';

void main() {
  const generator = OrganicoGenerator();
  generatorTests(generator, 'or', 7);

  test('pinning through Mesh keeps the exact dark band and its role', () {
    final accents = <TerrosaTone>{};
    for (final seed in [2, 4, 6, 9, 11]) {
      final original = Recipe(style: 'organico', seed: seed);
      final before = generator.uniformsFor(original, size);
      expect(before[2], 2);
      final accent = original.effectiveOrganicoAccent!;
      accents.add(accent);

      final pinned = original.withStylePinned('malla');
      expect(pinned.organicoAccent, accent);
      final mesh = styles['malla']!.generator;
      final baseOnly = Recipe(
        seed: seed,
        paletteOverride: pinned.paletteOverride,
      );
      expect(mesh.uniformsFor(pinned, size), mesh.uniformsFor(baseOnly, size));

      for (final restored in [
        pinned,
        Recipe.fromCode(pinned.toCode()),
        Recipe.fromJson(pinned.toJson()),
      ]) {
        final returned = restored.withStylePinned('organico');
        final after = generator.uniformsFor(returned, size);
        const darkBand = 182 + 4 * 3;
        expect(
          after.sublist(darkBand, darkBand + 3),
          before.sublist(darkBand, darkBand + 3),
        );
        expect(after.sublist(7, 10), before.sublist(7, 10));
        expect(after[7], greaterThan(.8));
        expect(Recipe.fromCode(returned.toCode()).organicoAccent, accent);
      }
    }
    expect(accents, {TerrosaTone.marron, TerrosaTone.petroleo});
  });

  test('another version keeps the pigments, including the band ramp', () {
    for (final seed in [1, 2, 3]) {
      final recipe = Recipe(style: 'organico', seed: seed);
      final original = generator.uniformsFor(recipe, size);
      for (final index in [1, 7, 0xffffffff]) {
        final variant = generator.uniformsFor(
          recipe.anotherVersion(index)!,
          size,
        );
        expect(variant.sublist(7, 10), original.sublist(7, 10));
        expect(variant.sublist(10, 182), isNot(original.sublist(10, 182)));
        expect(variant.skip(182), original.skip(182));
      }
    }
  });

  test('the mode stays with the seed and reserved tones are separate from the ground', () {
    for (final (seed, mode) in [(1, 1), (2, 2), (3, 0)]) {
      final recipe = Recipe(style: 'organico', seed: seed);
      for (final variant in [0, 1, 7, 0xffffffff]) {
        final params = generator.uniformsFor(
          recipe.anotherVersion(variant)!,
          size,
        );
        expect(params[2], mode);
        expect(params[7], greaterThan(.8));
        final lightness = [
          for (var i = 0; i < params[6]; i++) params[182 + i * 3],
        ];
        expect(lightness.where((l) => l < .46), isNotEmpty);

        final custom = recipe.copyWith(paletteOverride: const [customTone]);
        final overridden = generator.uniformsFor(
          custom.anotherVersion(variant)!,
          size,
        );
        for (var i = 0; i < overridden[6]; i++) {
          expect(overridden[182 + i * 3], greaterThan(.56));
        }
      }
    }
  });
}
