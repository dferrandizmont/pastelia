import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/user_color.dart';

void main() {
  void expectSpaced(List<OkLch> palette) {
    expect(palette, hasLength(6));
    for (var i = 0; i < palette.length; i++) {
      for (var j = i + 1; j < palette.length; j++) {
        expect(
          palette[i].toLab().distanceSquared(palette[j].toLab()),
          greaterThanOrEqualTo(0.04 * 0.04),
          reason: 'swatches $i and $j are too close',
        );
      }
    }
  }

  test('two blacks at different levels still make six spaced swatches', () {
    final black = parseUserColor('#000000')!;
    final palette = paletteFromUserColorLevels([black, black], [0.75, 1]);
    expectSpaced(palette);
    // The old way, one run of the engine per color, left these two at
    // a distance of 0.0016.
    expect(
      palette[0].toLab().distanceSquared(palette[1].toLab()),
      greaterThanOrEqualTo(0.04 * 0.04),
    );
  });

  test('equal levels give exactly what the single level function gives', () {
    final colors = [
      fromRgb(213, 106, 164),
      fromRgb(233, 180, 76),
      fromRgb(79, 179, 193),
    ];
    for (final t in [0.0, 0.3, 0.6, 1.0]) {
      expect(
        paletteFromUserColorLevels(colors, [t, t, t]).map(toHex).toList(),
        paletteFromUserColors(colors, t: t).map(toHex).toList(),
      );
    }
  });

  test('each level moves its own color and keeps the order', () {
    final colors = [fromRgb(213, 106, 164), fromRgb(79, 179, 193)];
    final a = paletteFromUserColorLevels(colors, [0.2, 0.9]);
    final b = paletteFromUserColorLevels(colors, [0.9, 0.9]);
    expect(toHex(a[0]), isNot(toHex(b[0])));
    expectSpaced(a);
    expectSpaced(b);
  });

  test('the levels must match the colors', () {
    final color = fromRgb(213, 106, 164);
    expect(
      () => paletteFromUserColorLevels([color, color], [0.5]),
      throwsArgumentError,
    );
    expect(() => paletteFromUserColorLevels([], []), throwsRangeError);
  });
}
