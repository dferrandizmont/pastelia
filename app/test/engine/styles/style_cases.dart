import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';

const styleSize = (width: 270.0, height: 600.0);

void testStyle({
  required String id,
  required String prefix,
  required Iterable<double> Function(List<double>) paletteSlots,
}) {
  final style = styles[id]!;
  List<double> uniforms(Recipe recipe) =>
      style.generator.uniformsFor(recipe, styleSize);

  test(
    'v${style.engineVersion} matches the four seeds and variant uniforms',
    () {
      expect(style.available, isTrue);
      final actual = [
        for (final (seed, family, variant) in [
          (1, PaletteFamily.pastel, 0),
          (7, PaletteFamily.pastel, 0),
          (42, PaletteFamily.terrosa, 0),
          (0xffffffff, PaletteFamily.pastel, 0),
          (7, PaletteFamily.pastel, 3),
        ])
          Float32List.fromList(
            uniforms(
              Recipe(
                style: id,
                seed: seed,
                paletteFamily: family,
                variant: variant,
              ),
            ),
          ),
      ];
      final expected = jsonDecode(
        File('test/golden/${id}_v${style.engineVersion}.json')
            .readAsStringSync(),
      ) as List<dynamic>;
      expect(actual, expected);
    },
  );

  test('short code and anotherVersion replay the same layout', () {
    final base = Recipe(style: id, seed: 7);
    expect(base.toCode(), '$prefix-00000007-d');
    final variant = base.anotherVersion(3)!;
    expect(variant.toCode(), '$prefix-00000007-EAAAAAM');
    expect(uniforms(Recipe.fromCode(variant.toCode())), uniforms(variant));
    expect(uniforms(variant), isNot(uniforms(base)));
    expect(uniforms(variant.anotherVersion(0)!), uniforms(base));
    expect(
      variant.fittedPalette.map((c) => (c.l, c.c, c.h)),
      base.fittedPalette.map((c) => (c.l, c.c, c.h)),
    );
  });

  test('explicit palette takes precedence and generation is repeatable', () {
    const color = OkLch(.85, .045, 140);
    final base = Recipe(
      style: id,
      seed: 42,
      paletteFamily: PaletteFamily.terrosa,
    );
    final explicit = base
        .copyWith(paletteOverride: const [color])
        .anotherVersion(9)!;
    final lab = color.toLab();
    final first = uniforms(explicit);
    final slots = paletteSlots(first).toList();
    expect(slots, isNotEmpty);
    for (var i = 0; i < slots.length; i += 3) {
      expect(slots.sublist(i, i + 3), [lab.l, lab.a, lab.b]);
    }
    expect(first, uniforms(explicit));
    expect(first, uniforms(Recipe.fromCode(explicit.toCode())));
    expect(first, isNot(uniforms(base.copyWith(variant: explicit.variant))));
  });

  test('each control affects its shader parameters', () {
    final base = Recipe(style: id, seed: 1);
    for (final (low, high) in [
      (base.copyWith(softness: 0), base.copyWith(softness: 1)),
      (base.copyWith(grain: 0), base.copyWith(grain: 1)),
      (base.copyWith(amount: 0), base.copyWith(amount: 1)),
    ]) {
      expect(uniforms(low), isNot(uniforms(high)));
    }
  });
}
