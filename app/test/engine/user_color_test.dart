import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/user_color.dart';

void main() {
  test('reads hex and decimal RGB in the supported forms', () {
    const cases = {
      '#aB3': '#AABB33',
      'fF0': '#FFFF00',
      '  #d56aa4  ': '#D56AA4',
      '00a5Ff': '#00A5FF',
      '213, 106, 164': '#D56AA4',
      '213  106\t164': '#D56AA4',
      'RGB( 213,106 ,164 )': '#D56AA4',
      '0,0,0': '#000000',
      '255 255 255': '#FFFFFF',
    };
    for (final entry in cases.entries) {
      final parsed = parseUserColor(entry.key);
      expect(parsed, isNotNull, reason: entry.key);
      expect(toHex(parsed!), entry.value, reason: entry.key);
    }
  });

  test('rejects invalid colors', () {
    for (final input in [
      '',
      '#12',
      '#1234',
      '#12zz34',
      '#12345678',
      '##123',
      'pink',
      '-1,2,3',
      '256,0,0',
      '1.0,2,3',
      '1,2',
      '1,2,3,4',
      '1 2,3',
      '1,,2,3',
      'rgb(1 2 3)',
      'rgb(1,2,3) trailing',
      'rgb(1%,2%,3%)',
    ]) {
      expect(parseUserColor(input), isNull, reason: input);
    }
  });

  test('converts exact 8-bit RGB and maps out-of-gamut colors to sRGB', () {
    for (final (r, g, b, hex) in const [
      (0, 0, 0, '#000000'),
      (255, 255, 255, '#FFFFFF'),
      (255, 0, 0, '#FF0000'),
      (0, 255, 0, '#00FF00'),
      (0, 0, 255, '#0000FF'),
      (128, 128, 128, '#808080'),
      (2, 200, 21, '#02C815'),
      (231, 173, 0, '#E7AD00'),
      (0, 148, 255, '#0094FF'),
    ]) {
      expect(toRgb(fromRgb(r, g, b)), (r: r, g: g, b: b));
      expect(toHex(fromRgb(r, g, b)), hex);
      expect(toRgb(parseUserColor(hex)!), (r: r, g: g, b: b));
    }
    expect(
      toHex(const OkLch(0.82, 0.4, 29)),
      toHex(const OkLch(0.82, 0.4, 29).fitSrgb()),
    );
    expect(() => fromRgb(256, 0, 0), throwsRangeError);
  });

  test(
    'pastel slider keeps hue and softens red and yellow at its extremes',
    () {
      for (final (hex, hue, minL, maxL) in const [
        ('#FF0000', 29.233885, 0.82, 0.94),
        ('#FFFF00', 109.769232, 0.91, 0.95),
        ('#0000FF', 264.052021, 0.82, 0.936834),
      ]) {
        final source = parseUserColor(hex)!;
        final vivid = pastelize(source, 0);
        final middle = pastelize(source);
        final soft = pastelize(source, 1);
        expect(vivid.l, closeTo(minL, 1e-6));
        expect(soft.l, closeTo(maxL, 1e-6));
        expect(soft.c, closeTo(0.03, 1e-10));
        expect(middle.l, inExclusiveRange(vivid.l, soft.l));
        expect(middle.c, inExclusiveRange(soft.c, vivid.c));
        for (final color in [vivid, middle, soft]) {
          expect(color.h, closeTo(hue, 1e-6));
          _expectPastel(color);
        }
      }
    },
  );

  test(
    'black, white and grey retain their relative lightness and share a tint',
    () {
      for (final (hex, lightness) in const [
        ('#000000', 0.865),
        ('#FFFFFF', 0.895),
        ('#808080', 0.882996),
      ]) {
        final source = parseUserColor(hex)!;
        expect(source.c, 0);
        final pastel = pastelize(source);
        expect(pastel.l, closeTo(lightness, 1e-6));
        expect(pastel.c, closeTo(0.05625, 1e-8));
        expect(pastel.h, 0);
        _expectPastel(pastel);
      }
    },
  );

  test('suggestions are distinct, sorted, and fit every hue interval', () {
    for (final source in [
      parseUserColor('#D56AA4')!,
      parseUserColor('#000000')!,
      const OkLch(0.7, 0.2, 39.9),
      const OkLch(0.7, 0.2, 69.9),
      const OkLch(0.7, 0.2, 70.0),
      const OkLch(0.7, 0.2, 72.9),
      const OkLch(0.7, 0.2, 73.0),
      const OkLch(0.7, 0.2, 135.0),
      const OkLch(0.7, 0.2, 135.1),
      for (var hue = 0; hue < 360; hue += 3) OkLch(0.5, 0.2, hue.toDouble()),
    ]) {
      final suggestions = suggestFrom(source);
      expect(suggestions.map((entry) => entry.harmony), Harmony.values);
      expect(suggestions.map((entry) => entry.pastelness), [
        1,
        0.75,
        0.5,
        0.25,
        0,
      ]);
      for (final suggestion in suggestions) {
        expect(suggestion.colors.length, inInclusiveRange(3, 5));
        _expectPalette(suggestion.colors);
      }
      expect(
        suggestions.first.colors.map((color) => color.h).toSet(),
        hasLength(1),
      );
    }
  });

  test(
    'completes one to four colors and repairs repetitions and opposition',
    () {
      for (final inputs in [
        [fromRgb(213, 106, 164)],
        [fromRgb(255, 0, 0), fromRgb(0, 255, 255)],
        [for (var i = 0; i < 3; i++) const OkLch(0.8, 0.2, 70)],
        [for (var i = 0; i < 4; i++) const OkLch(0.8, 0.2, 280)],
        [
          const OkLch(0.8, 0.2, 90),
          const OkLch(0.8, 0.2, 140),
          const OkLch(0.8, 0.2, 320),
        ],
      ]) {
        for (final t in [0.0, 0.5, 1.0]) {
          final palette = paletteFromUserColors(inputs, t: t);
          expect(palette, hasLength(6));
          expect(
            _coordinates(palette.first),
            _coordinates(pastelize(inputs.first, t)),
          );
          _expectPalette(palette);
        }
      }
      final inputs = [
        fromRgb(213, 106, 164),
        fromRgb(233, 180, 76),
        fromRgb(79, 179, 193),
      ];
      expect(
        paletteFromUserColors(inputs).take(3).map(_coordinates),
        inputs.map((color) => _coordinates(pastelize(color))),
      );
      expect(() => paletteFromUserColors([]), throwsRangeError);
      expect(
        () => paletteFromUserColors(List.filled(5, inputs.first)),
        throwsRangeError,
      );
    },
  );

  test('determinism preserves all coordinates across repeated calls', () {
    final anchor = parseUserColor('#D56AA4')!;
    final colors = [anchor, fromRgb(0, 184, 144), anchor];
    final expected = paletteFromUserColors(colors).map(_coordinates).toList();
    final suggestions = suggestFrom(anchor)
        .map((entry) => entry.colors.map(_coordinates).toList())
        .toList();
    for (var i = 0; i < 3; i++) {
      expect(paletteFromUserColors(colors).map(_coordinates), expected);
      expect(
        suggestFrom(anchor).map((entry) => entry.colors.map(_coordinates)),
        suggestions,
      );
    }
  });

  test('repairs a 150.01° separation with the least ΔE', () {
    const inputs = [
      OkLch(0.82, 0.1, 0),
      OkLch(0.82, 0.1, 150),
      OkLch(0.82, 0.1, 300.01),
    ];
    final palette = paletteFromUserColors(inputs, t: 0);
    final first = palette[1];
    final second = palette[2];
    expect(first.c, 0.1);
    expect(second.c, 0.1);
    expect(second.h - first.h, closeTo(150, 1e-10));

    double cost(OkLch a, OkLch b) =>
        a.toLab().distanceSquared(inputs[1].toLab()) +
        b.toLab().distanceSquared(inputs[2].toLab());
    final moveFirst = cost(const OkLch(0.82, 0.1, 150.01), inputs[2]);
    final moveSecond = cost(inputs[1], const OkLch(0.82, 0.1, 300));
    expect(cost(first, second), lessThanOrEqualTo(moveFirst));
    expect(cost(first, second), lessThanOrEqualTo(moveSecond));
    _expectPalette(palette);
  });

  test('a complete suggestion has stable OKLCH coordinates', () {
    final suggestion = suggestFrom(parseUserColor('#D56AA4')!)[2];
    expect(suggestion.harmony, Harmony.contrarioSuave);
    expect(suggestion.pastelness, 0.5);
    expect(suggestion.colors.map(_coordinates), const [
      (0.8850075406880266, 0.059050000000000005, 348.2082108018953),
      (0.9059585634148583, 0.04722112, 168.20821080189535),
      (0.87, 0.07, 168.20821080189535),
      (0.9199999999999999, 0.03, 348.2082108018953),
    ]);
  });

  test(
    'a custom palette round-trips in the Malla and Recorte recipe codes',
    () {
      final palette = paletteFromUserColors([
        fromRgb(213, 106, 164),
        fromRgb(79, 179, 193),
      ]);
      for (final (style, prefix) in [('malla', 'm1'), ('papel', 'rc1')]) {
        final recipe = Recipe(
          seed: 0x1234ABCD,
          style: style,
          paletteOverride: palette,
        );
        final code = recipe.toCode();
        expect(code, startsWith('$prefix-1234abcd-'));
        final restored = Recipe.fromCode(code);
        expect(restored.toJson(), recipe.toJson());
        expect(restored.toCode(), code);
      }
    },
  );
}

(double, double, double) _coordinates(OkLch color) =>
    (color.l, color.c, color.h);

void _expectPastel(OkLch color) {
  final yellow = color.h >= 70 && color.h <= 135;
  final minL = yellow ? 0.91 : (color.h >= 40 && color.h < 70 ? 0.86 : 0.82);
  final reason = _coordinates(color).toString();
  expect(isInSrgbGamut(color.toLab().toLinearSrgb()), isTrue, reason: reason);
  expect(color.l, inInclusiveRange(minL, yellow ? 0.95 : 0.94), reason: reason);
  expect(color.c, inInclusiveRange(0.03, 0.10), reason: reason);
}

void _expectPalette(List<OkLch> palette) {
  for (final (index, color) in palette.indexed) {
    _expectPastel(color);
    for (final (otherIndex, other) in palette.take(index).indexed) {
      final reason = '${_coordinates(color)} vs ${_coordinates(other)}';
      expect(
        color.toLab().distanceSquared(other.toLab()),
        greaterThanOrEqualTo(0.0016),
        reason: reason,
      );
      if (otherIndex == 0 || color.c <= 0.06 || other.c <= 0.06) continue;
      final angle = (color.h - other.h).abs();
      expect(angle > 150 && angle < 210, isFalse, reason: reason);
    }
  }
}
