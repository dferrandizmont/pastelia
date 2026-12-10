import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/malla_layout.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';

void main() {
  test('a rejected first candidate reaches the bounded and valid fallback', () {
    final fallback = paletteForSeed(7, maxCandidates: 0);
    final cappedSeed = List.generate(50, (i) => i + 1).firstWhere(
      (seed) => identical(paletteForSeed(seed, maxCandidates: 1), fallback),
    );
    expect(paletteForSeed(cappedSeed), isNot(same(fallback)));
    expect(fallback, hasLength(4));
    for (var i = 0; i < fallback.length; i++) {
      final color = fallback[i];
      expect(color.h, fallback.first.h);
      expect(isInSrgbGamut(color.toLab().toLinearSrgb()), isTrue);
      for (final other in fallback.take(i)) {
        expect(
          color.toLab().distanceSquared(other.toLab()),
          greaterThan(0.0016),
        );
      }
    }
  });

  test('Terrosa tones fit sRGB and its seeded palettes keep separation', () {
    for (final tone in TerrosaTone.values) {
      expect(isInSrgbGamut(tone.color.toLab().toLinearSrgb()), isTrue);
    }
    final generated = <List<OkLch>>{};
    for (final seed in [for (var i = 0; i < 128; i++) i, 0xFFFFFFFF]) {
      final palette = paletteForSeed(seed, family: PaletteFamily.terrosa);
      generated.add(palette);
      expect(paletteForSeed(seed, family: PaletteFamily.terrosa), palette);
      expect(
        fitsMallaLayout(
          MallaLayout(mallaCompositionRng(seed), palette.length),
          palette,
        ),
        isTrue,
      );
      for (final (index, color) in palette.indexed) {
        final yellow = color.h >= 70 && color.h <= 135;
        final peach = color.h >= 40 && color.h < 70;
        final minL = yellow ? .91 : (peach ? .86 : (index == 0 ? .78 : .82));
        expect(color.l, inInclusiveRange(minL, yellow ? .95 : .94));
        expect(color.c, inInclusiveRange(.03, index == 0 ? .13 : .10));
        final lab = color.toLab();
        for (final other in palette.take(index)) {
          expect(
            lab.distanceSquared(other.toLab()),
            greaterThanOrEqualTo(.0016),
          );
        }
      }
    }
    expect(generated, hasLength(6));
  });

  test('version 1 palette fixtures', () {
    final expected = jsonDecode(
      File('test/golden/palettes_v1.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final seed in [1, 7, 42]) {
      final actual = [
        for (final color in paletteForSeed(seed))
          [
            for (final value in [color.l, color.c, color.h])
              double.parse(value.toStringAsFixed(4)),
          ],
      ];
      expect(actual, expected['$seed'], reason: 'seed $seed');
    }
  });

  test('seeds 1 to 2000 respect pastel gamut, limits and minimum delta E', () {
    for (var seed = 1; seed <= 2000; seed++) {
      final palette = paletteForSeed(seed);
      final reason = 'seed $seed';
      expect(palette.length, inInclusiveRange(4, 6), reason: reason);
      for (var i = 0; i < palette.length; i++) {
        final color = palette[i];
        final lab = color.toLab();
        final yellow = color.h >= 70 && color.h <= 135;
        final peach = color.h >= 40 && color.h < 70;
        final minL = yellow ? 0.91 : (peach ? 0.86 : (i == 0 ? 0.78 : 0.82));
        expect(
          color.l,
          inInclusiveRange(minL, yellow ? 0.95 : 0.94),
          reason: reason,
        );
        expect(
          color.c,
          inInclusiveRange(0.03, i == 0 ? (yellow ? 0.11 : 0.13) : 0.10),
          reason: reason,
        );
        expect(isInSrgbGamut(lab.toLinearSrgb()), isTrue, reason: reason);
        for (var j = 0; j < i; j++) {
          expect(
            lab.distanceSquared(palette[j].toLab()),
            greaterThanOrEqualTo(0.04 * 0.04),
            reason: reason,
          );
        }
      }

      final layout = MallaLayout(mallaCompositionRng(seed), palette.length);
      for (var i = 0; i < layout.cells.length; i++) {
        final a = layout.colorAt(i);
        for (var j = 0; j < i; j++) {
          final b = layout.colorAt(j);
          if (a == 0 || b == 0 || !layout.areAdjacent(i, j)) continue;
          if (palette[a].c <= 0.06 || palette[b].c <= 0.06) continue;
          final difference = (palette[a].h - palette[b].h).abs();
          final distance = difference <= 180 ? difference : 360 - difference;
          expect(distance, lessThanOrEqualTo(150), reason: reason);
        }
      }
    }
  });
}
