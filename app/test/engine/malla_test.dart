import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/malla.dart';
import 'package:pastelia/engine/malla_layout.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';

void main() {
  test('version 1 uniforms for three recipes', () {
    final data = jsonDecode(
      File('test/golden/malla_v1.json').readAsStringSync(),
    ) as List<dynamic>;
    expect(data, hasLength(3));
    for (final entry in data.cast<Map<String, dynamic>>()) {
      final recipe = Recipe.fromJson(entry['recipe'] as Map<String, dynamic>);
      final params = fromRecipe(recipe);
      expect(params.uniforms, hasLength(81));
      final actual = [
        for (final value in params.uniforms)
          double.parse(value.toStringAsFixed(5)),
      ];
      expect(actual, entry['uniforms'], reason: recipe.toCode());
    }
  });

  test('amount and softness map to site count, radius and warp', () {
    final recipe = Recipe(
      seed: 1234,
      paletteOverride: [
        ...paletteForSeed(7),
        ...paletteForSeed(1),
      ].take(9).toList(),
    );
    final low = fromRecipe(recipe.copyWith(amount: 0, softness: 0)).uniforms;
    final high = fromRecipe(recipe.copyWith(amount: 1, softness: 1)).uniforms;
    expect(low[2], 5);
    expect(high[2], 9);
    expect(low.sublist(3, 13), high.sublist(3, 13));
    expect(high[48], greaterThan(low[48]));
    expect(low.sublist(66, 78), high.sublist(66, 78));
    expect(high[78], greaterThan(low[78]));
  });

  test('a composition variation is fully specified by its recipe code', () {
    final original = Recipe(seed: 7, softness: .73);
    final variant = original.anotherVersion(42)!;
    final replay = Recipe.fromCode(variant.toCode());
    expect(replay.toJson(), variant.toJson());
    expect(Recipe.fromJson(variant.toJson()).toCode(), variant.toCode());
    expect(variant.seed, original.seed);
    expect(variant.anotherVersion(0)!.toCode(), original.toCode());
    expect(fromRecipe(variant).uniforms, fromRecipe(replay).uniforms);
    expect(fromRecipe(variant).uniforms, isNot(fromRecipe(original).uniforms));
  });

  test(
    'variants validate neighbors and preserve the base assignment on fallback',
    () {
      const seed = 13;
      final layout = MallaLayout(mallaCompositionRng(seed), 9);
      final palette = List<OkLch>.filled(9, const OkLch(.8, 0, 0));
      for (var i = 0; i < 9; i++) {
        if (layout.colorAt(i) == 0) continue;
        palette[layout.colorAt(i)] = switch (layout.cells[i] % 3) {
          0 => const OkLch(.8, .10, 20),
          1 => const OkLch(.8, .02, 70),
          _ => const OkLch(.8, .10, 200),
        };
      }
      final original = Recipe(seed: seed, amount: 1, paletteOverride: palette);
      final originalColors = _cellColors(original);
      var changed = false;
      var preserved = false;
      for (var n = 1; n <= 100; n++) {
        final variant = original.anotherVersion(n)!;
        final colors = _cellColors(variant);
        expect(_hasConflict(variant), isFalse, reason: 'variant $n');
        expect(variant.paletteOverride, original.paletteOverride);
        expect(
          fromRecipe(variant).uniforms,
          isNot(fromRecipe(original).uniforms),
        );
        final same = colors.entries.every(
          (e) => e.value == originalColors[e.key],
        );
        changed |= !same;
        preserved |= same;
      }
      expect(changed, isTrue);
      expect(preserved, isTrue);
    },
  );

  test('variants of generated palettes avoid conflicts', () {
    for (var seed = 1; seed <= 30; seed++) {
      for (var n = 1; n <= 5; n++) {
        expect(
          _hasConflict(Recipe(seed: seed, amount: 1).anotherVersion(n)!),
          isFalse,
        );
      }
    }
  });

  test(
    'variants with new colors change the layout and keep safe neighbors',
    () {
      for (var seed = 1; seed <= 30; seed++) {
        var current = Recipe(seed: seed, amount: 1);
        for (var n = 1; n <= 5; n++) {
          final next = current.nextVersion(changePalette: true)!;
          final reason = 'seed $seed, variant $n';
          expect(_hasConflict(next), isFalse, reason: reason);
          expect(
            fromRecipe(next).uniforms.sublist(3, 21),
            isNot(fromRecipe(current).uniforms.sublist(3, 21)),
            reason: reason,
          );
          current = next;
        }
      }
    },
  );

  test('an irreparable legacy palette exhausts all variant attempts', () {
    // Removing the accent cell leaves the grid connected, so the two groups
    // of four opposite colors always share at least one edge.
    final legacy = Recipe(
      seed: 1,
      amount: 1,
      paletteOverride: [
        const OkLch(.8, 0, 0),
        for (var i = 0; i < 8; i++) OkLch(.8, .10, i.isEven ? 380 : -160),
      ],
    );
    expect(_hasConflict(legacy), isTrue);
    final colors = _cellColors(legacy);
    expect(legacy.anotherVersion(1), isNull);
    expect(_cellColors(legacy.anotherVersion(0)!), colors);
    final issued = Recipe.fromCode(
      'm1-00000001-HAAAAAE_8AAAAAAAAD_pmZmZmZmaAAAAAAAAAAAAAAAAAAAAAD_pmZmZmZmaP7mZmZmZmZpAd8AAAAAAAD_pmZmZmZmaP7mZmZmZmZrAZAAAAAAAAD_pmZmZmZmaP7mZmZmZmZpAd8AAAAAAAD_pmZmZmZmaP7mZmZmZmZrAZAAAAAAAAD_pmZmZmZmaP7mZmZmZmZpAd8AAAAAAAD_pmZmZmZmaP7mZmZmZmZrAZAAAAAAAAD_pmZmZmZmaP7mZmZmZmZpAd8AAAAAAAD_pmZmZmZmaP7mZmZmZmZrAZAAAAAAAAA',
    );
    // Recorded by running the engine at 63eae76 with this issued recipe.
    expect(fromRecipe(issued).uniforms, [
      0.0,
      0.0,
      9.0,
      1.1101248264312744,
      0.17503538727760315,
      -0.07526260614395142,
      0.09984255582094193,
      0.8626421689987183,
      0.7503376603126526,
      0.1968420147895813,
      0.7964016199111938,
      0.33315199613571167,
      -0.03133974224328995,
      0.5224507451057434,
      0.42627161741256714,
      0.8664772510528564,
      0.44379371404647827,
      0.018388140946626663,
      0.5214008688926697,
      0.6166755557060242,
      0.9278507828712463,
      0.800000011920929,
      0.09396926313638687,
      0.03420201316475868,
      0.800000011920929,
      -0.09396926313638687,
      -0.03420201316475868,
      0.800000011920929,
      -0.09396926313638687,
      -0.03420201316475868,
      0.800000011920929,
      0.09396926313638687,
      0.03420201316475868,
      0.800000011920929,
      0.0,
      0.0,
      0.800000011920929,
      0.0,
      0.0,
      0.800000011920929,
      0.0,
      0.0,
      0.800000011920929,
      0.0,
      0.0,
      0.800000011920929,
      0.0,
      0.0,
      0.40693342685699463,
      1.0683135986328125,
      0.4093743860721588,
      0.9934361577033997,
      0.4152514934539795,
      0.9489368200302124,
      0.3927936255931854,
      1.1429407596588135,
      0.3993780016899109,
      1.1363027095794678,
      0.342542827129364,
      0.9622859358787537,
      0.3261982500553131,
      1.1103479862213135,
      0.35170993208885193,
      0.9113844633102417,
      0.4015974998474121,
      1.0991778373718262,
      4.825538635253906,
      4.748067855834961,
      0.8302026987075806,
      0.2799627184867859,
      9.755867004394531,
      6.71826171875,
      1.2099049091339111,
      4.430787563323975,
      9.312261581420898,
      11.510849952697754,
      0.19762249290943146,
      1.1120854616165161,
      0.12999999523162842,
      0.020196078345179558,
      0.8500000238418579,
    ]);
    expect(_hasConflict(issued), isFalse);
    expect(issued.anotherVersion(1), isNull);
  });
}

Map<int, (double, double, double)> _cellColors(Recipe recipe) {
  final uniforms = fromRecipe(recipe).uniforms;
  return {
    for (var i = 0; i < uniforms[2]; i++)
      ((uniforms[4 + 2 * i] - .08) / .42).round().clamp(0, 2) * 3 +
          ((uniforms[3 + 2 * i] - .08) / .42).round().clamp(0, 2): (
        uniforms[21 + 3 * i],
        uniforms[22 + 3 * i],
        uniforms[23 + 3 * i],
      ),
  };
}

bool _hasConflict(Recipe recipe) {
  final colors = _cellColors(recipe);
  expect(colors, hasLength(9));
  final accent = (recipe.paletteOverride ?? paletteForSeed(recipe.seed)).first
      .fitSrgb()
      .toLab();
  for (final first in colors.entries) {
    final firstLab = OkLab(first.value.$1, first.value.$2, first.value.$3);
    if (firstLab.distanceSquared(accent) < 1e-12) continue;
    final a = firstLab.toLch();
    for (final second in colors.entries) {
      if (second.key >= first.key) continue;
      final distance =
          (first.key ~/ 3 - second.key ~/ 3).abs() +
          (first.key % 3 - second.key % 3).abs();
      if (distance != 1) continue;
      final secondLab = OkLab(
        second.value.$1,
        second.value.$2,
        second.value.$3,
      );
      if (secondLab.distanceSquared(accent) < 1e-12) continue;
      final b = secondLab.toLch();
      final hue = (a.h - b.h).abs();
      if (a.c > .06 && b.c > .06 && hue > 150 && hue < 210) return true;
    }
  }
  return false;
}
