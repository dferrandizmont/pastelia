import 'dart:ui' show Color;

import '../../engine/oklab.dart';

/// The sRGB color of an OKLCH one, pulled into gamut.
Color colorOf(OkLch color) {
  final rgb = color.fitSrgb().toLab().toSrgb();
  int channel(double v) => (v.clamp(0.0, 1.0) * 255).round();
  return Color.fromARGB(255, channel(rgb.r), channel(rgb.g), channel(rgb.b));
}

/// `#RRGGBB` of a Flutter color, for labels.
String hexOf(Color color) {
  String two(double v) =>
      (v * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#${two(color.r)}${two(color.g)}${two(color.b)}';
}

/// Whichever of [light] and [dark] reads better on [fill], by real contrast
/// (WCAG), not by a brightness guess that fails on mid tones. On the few mid
/// tones where neither reaches 4.5:1, pure black or white does.
Color readableOn(Color fill, {required Color light, required Color dark}) {
  double ratio(Color a, Color b) {
    final x = a.computeLuminance();
    final y = b.computeLuminance();
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  final best = ratio(fill, light) >= ratio(fill, dark) ? light : dark;
  if (ratio(fill, best) >= 4.5) return best;
  const white = Color(0xFFFFFFFF);
  const black = Color(0xFF000000);
  return ratio(fill, white) >= ratio(fill, black) ? white : black;
}
