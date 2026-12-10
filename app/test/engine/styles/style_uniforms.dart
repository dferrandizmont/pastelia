import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';

void testStyleUniforms(
  String id,
  String prefix,
  int colorOffset,
  int colorCount, {
  int engineVersion = 1,
}) {
  const size = (width: 270.0, height: 600.0);
  final generator = styleFor(id, engineVersion: engineVersion)!.generator;
  Recipe base(int seed) =>
      Recipe(style: id, engineVersion: engineVersion, seed: seed);
  List<double> uniforms(Recipe recipe) => generator.uniformsFor(recipe, size);
  final recipes = [
    base(0),
    base(1),
    base(9),
    base(0xffffffff),
    base(9).anotherVersion(17)!,
  ];

  test('v$engineVersion parameter goldens for four seeds and one variant', () {
    final values = jsonDecode(
      File('test/golden/${id}_v$engineVersion.json').readAsStringSync(),
    ) as List<dynamic>;
    expect(values, hasLength(recipes.length));
    for (final (index, recipe) in recipes.indexed) {
      final expected = (values[index] as List<dynamic>).cast<num>();
      expect(
        uniforms(recipe),
        orderedEquals(expected.map((slot) => closeTo(slot, 1e-10))),
        reason: recipe.toCode(),
      );
    }
  });

  test('v$engineVersion codes round-trip settings, palettes and variants', () {
    expect(base(9).toCode(), '$prefix$engineVersion-00000009-d');
    final custom = base(1).copyWith(
      softness: .3,
      grain: .1,
      amount: .8,
      paletteFamily: PaletteFamily.terrosa,
      paletteOverride: const [OkLch(.88, .04, 53), OkLch(.83, .05, 248)],
    );
    for (final recipe in [...recipes, custom.anotherVersion(6)!]) {
      final decoded = Recipe.fromCode(recipe.toCode());
      expect(decoded.toJson(), recipe.toJson());
      expect(uniforms(decoded), uniforms(recipe));
    }
    final variant = recipes.last;
    expect(variant.anotherVersion(0)!.toCode(), base(9).toCode());
    expect(
      variant.fittedPalette.map((c) => (c.l, c.c, c.h)),
      base(9).fittedPalette.map((c) => (c.l, c.c, c.h)),
    );
    expect(uniforms(variant), isNot(uniforms(base(9))));
  });

  test('v$engineVersion honors an explicit palette across variants', () {
    const override = OkLch(.83, .047, 146);
    final color = override.fitSrgb().toLab();
    final recipe = base(9).copyWith(paletteOverride: const [override]);
    for (final version in [recipe, recipe.anotherVersion(12)!]) {
      final values = uniforms(version);
      expect(
        values,
        uniforms(version.copyWith(paletteFamily: PaletteFamily.terrosa)),
      );
      for (var i = 0; i < colorCount; i++) {
        final offset = colorOffset + 3 * i;
        expect(values.sublist(offset, offset + 3), [color.l, color.a, color.b]);
      }
    }
  });

  test(
    'v$engineVersion repeats exactly and each adjustment affects parameters',
    () {
      for (final recipe in recipes) {
        expect(uniforms(recipe), uniforms(recipe));
      }
      final recipe = base(1);
      final values = uniforms(recipe);
      expect(uniforms(recipe.copyWith(softness: 0)), isNot(values));
      expect(uniforms(recipe.copyWith(grain: 0)), isNot(values));
      expect(uniforms(recipe.copyWith(amount: 0)), isNot(values));
    },
  );
}
