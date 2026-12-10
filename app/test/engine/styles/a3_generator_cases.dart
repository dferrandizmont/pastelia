import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/style_generator.dart';

const size = (width: 270.0, height: 600.0);
const customTone = OkLch(.82, .078, 307);

void generatorTests(
  StyleGenerator generator,
  String prefix,
  int overrideOffset, {
  List<int> extraSeeds = const [],
}) {
  final id = generator.id;
  final version = generator.engineVersion;

  test('the sample seeds and variant match the v$version uniform literals', () {
    final path = 'test/golden/${id}_v$version.json';
    final fixtures = jsonDecode(File(path).readAsStringSync()) as Map;
    expect(fixtures.keys, [
      '$prefix$version-00000001-d',
      '$prefix$version-00000002-d',
      '$prefix$version-00000003-d',
      '$prefix$version-ffffffff-d',
      '$prefix$version-00000003-EAAAAAc',
      for (final seed in extraSeeds) Recipe(seed: seed, style: id).toCode(),
    ]);
    for (final entry in fixtures.entries) {
      final recipe = Recipe.fromCode(entry.key as String);
      final expected = (entry.value as List).cast<num>();
      final actual = generator.uniformsFor(recipe, size);
      expect(actual, hasLength(expected.length));
      for (var i = 0; i < expected.length; i++) {
        expect(
          actual[i],
          closeTo(expected[i], 5.1e-9),
          reason: '${entry.key}, uniform $i',
        );
      }
    }
  });

  test(
    'a variant round-trips the code and deterministically changes layout',
    () {
      final recipe = Recipe(
        style: id,
        engineVersion: version,
        seed: 3,
        paletteOverride: const [customTone],
      );
      final variant = recipe.anotherVersion(7)!;
      final code = variant.toCode();
      final restored = Recipe.fromCode(code);
      expect(restored.toCode(), code);
      expect(restored.toJson(), variant.toJson());
      expect(restored.paletteOverride, hasLength(1));

      final base = generator.uniformsFor(recipe, size);
      final uniforms = generator.uniformsFor(variant, size);
      expect(uniforms, isNot(base));
      expect(generator.uniformsFor(restored, size), uniforms);
      expect(generator.uniformsFor(variant, size), uniforms);
      expect(generator.uniformsFor(recipe, size), base);
      expect(recipe.anotherVersion(0)?.toCode(), recipe.toCode());
    },
  );

  test('the original custom pigment survives gamut fitting and variants', () {
    final recipe = Recipe(
      style: id,
      engineVersion: version,
      seed: 1,
      paletteOverride: const [customTone],
    );
    final lab = customTone.fitSrgb().toLab();
    final expected = [lab.l, lab.a, lab.b];
    for (final variant in [0, 7, 0xffffffff]) {
      final uniforms = generator.uniformsFor(
        recipe.anotherVersion(variant)!,
        size,
      );
      bool hasColorAt(int offset) => uniforms
          .sublist(offset, offset + 3)
          .indexed
          .every((entry) => (entry.$2 - expected[entry.$1]).abs() < 1e-12);
      // Composición can swap its two background fields.
      expect(
        hasColorAt(overrideOffset) ||
            (id == 'composicion' && hasColorAt(overrideOffset + 3)),
        isTrue,
      );
    }
  });

  test('each control has an effect across its supported range', () {
    final recipe = Recipe(style: id, engineVersion: version, seed: 2);
    for (final (low, high) in [
      (recipe.copyWith(softness: 0), recipe.copyWith(softness: 1)),
      (recipe.copyWith(grain: 0), recipe.copyWith(grain: 1)),
      (recipe.copyWith(amount: 0), recipe.copyWith(amount: 1)),
    ]) {
      expect(
        generator.uniformsFor(low, size),
        isNot(generator.uniformsFor(high, size)),
      );
    }
  });
}
