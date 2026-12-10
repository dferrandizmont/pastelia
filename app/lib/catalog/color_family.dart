import '../engine/detmath.dart';
import '../engine/palette.dart';
import '../engine/recipe.dart';

enum ColorFamily { lilac, pink, peach, sand, mint, aqua, neutral, terrosa }

ColorFamily colorFamilyOf(Recipe recipe) {
  final override = recipe.paletteOverride;
  if (recipe.effectivePaletteFamily == PaletteFamily.terrosa ||
      (override != null && isTerrosaPalette(override))) {
    return ColorFamily.terrosa;
  }
  final palette = recipe.effectivePalette;
  var a = 0.0;
  var b = 0.0;
  var totalWeight = 0.0;
  for (var i = 0; i < palette.length; i++) {
    final color = palette[i];
    // Chroma weights the circular hue mean. The accent has less influence
    // than a base color, since it is present in fewer cells.
    final weight = i == 0 && palette.length > 1 ? 0.5 : 1.0;
    final angle = (color.h % 360) * (detPi / 180);
    a += weight * color.c * detCos(angle);
    b += weight * color.c * detSin(angle);
    totalWeight += weight;
  }
  final dominantChroma = detSqrt(a * a + b * b) / totalWeight;
  // Weak chroma and palettes with no dominant hue share the neutral chip.
  if (dominantChroma < 0.022) return ColorFamily.neutral;
  final hue = (detAtan2(b, a) * 180 / detPi) % 360;
  return switch (hue) {
    >= 40 && < 78 => ColorFamily.peach,
    >= 78 && < 135 => ColorFamily.sand,
    >= 135 && < 185 => ColorFamily.mint,
    >= 185 && < 250 => ColorFamily.aqua,
    >= 250 && < 320 => ColorFamily.lilac,
    _ => ColorFamily.pink,
  };
}
