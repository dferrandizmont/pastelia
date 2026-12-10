import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';

void main() {
  test('sRGB transfer matches the piecewise reference', () {
    for (var i = 0; i <= 4096; i++) {
      final x = i / 4096;
      final linear = x <= 0.04045
          ? x / 12.92
          : math.pow((x + 0.055) / 1.055, 2.4);
      final encoded = x <= 0.0031308
          ? 12.92 * x
          : 1.055 * math.pow(x, 1 / 2.4) - 0.055;
      expect(srgbToLinear(x), closeTo(linear, 1e-12));
      expect(linearToSrgb(x), closeTo(encoded, 1e-12));
    }
  });

  test('sRGB red against published OKLab matrices and round trips', () {
    final red = OkLab.fromSrgb((r: 1, g: 0, b: 0));
    expect(red.l, closeTo(0.62795536, 1e-7));
    expect(red.a, closeTo(0.22486306, 1e-7));
    expect(red.b, closeTo(0.12584630, 1e-7));
    final rgb = red.toLch().toLab().toSrgb();
    expect(rgb.r, closeTo(1, 1e-6));
    expect(rgb.g, closeTo(0, 1e-6));
    expect(rgb.b, closeTo(0, 1e-6));
  });

  test('gamut mapping preserves lightness and hue', () {
    const original = OkLch(0.94, 0.13, 30);
    final fitted = original.fitSrgb();
    expect(fitted.l, original.l);
    expect(fitted.h, original.h);
    expect(fitted.c, lessThan(original.c));
    expect(isInSrgbGamut(fitted.toLab().toLinearSrgb()), isTrue);
    final beyond = OkLch(fitted.l, fitted.c + 1e-7, fitted.h);
    expect(isInSrgbGamut(beyond.toLab().toLinearSrgb()), isFalse);
  });
}
