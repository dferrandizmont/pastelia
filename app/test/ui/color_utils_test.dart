import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/ui/theme/color_utils.dart';
import 'package:pastelia/ui/theme/tokens.dart';

void main() {
  double ratio(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  test('text on any color keeps at least 4.5:1 where the pair allows it', () {
    final light = PasteliaTokens.light.surface;
    final dark = PasteliaTokens.light.ink;
    for (var r = 0; r < 256; r += 15) {
      for (var g = 0; g < 256; g += 15) {
        for (var b = 0; b < 256; b += 15) {
          final fill = Color.fromARGB(255, r, g, b);
          final ink = readableOn(fill, light: light, dark: dark);
          expect(ratio(fill, ink), greaterThanOrEqualTo(4.5), reason: '$fill');
        }
      }
    }
  });
}
