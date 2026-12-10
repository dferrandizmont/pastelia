import '../engine/oklab.dart';
import '../l10n/app_localizations.dart';

/// The rough name of a color, for whoever cannot see it: «rosa claro»,
/// «azul oscuro». Not a catalogue: thirteen words that tell a person what the
/// color looks like, decided only by lightness, chroma and hue.
enum ColorName {
  white,
  black,
  gray,
  pink,
  red,
  orange,
  brown,
  yellow,
  green,
  turquoise,
  blue,
  violet,
  magenta,
}

enum ColorShade { light, normal, dark }

({ColorName name, ColorShade shade}) describeColor(OkLch color) {
  final l = color.l;
  if (color.c < 0.03) {
    if (l > 0.93) return (name: ColorName.white, shade: ColorShade.normal);
    if (l < 0.25) return (name: ColorName.black, shade: ColorShade.normal);
    return (
      name: ColorName.gray,
      shade: l >= 0.75
          ? ColorShade.light
          : l < 0.45
          ? ColorShade.dark
          : ColorShade.normal,
    );
  }
  final h = color.h % 360;
  final name = switch (h) {
    >= 350 || < 20 => l >= 0.7 ? ColorName.pink : ColorName.red,
    >= 20 && < 45 => l >= 0.78 ? ColorName.pink : ColorName.red,
    >= 45 && < 112 => switch (l < 0.58) {
      true => ColorName.brown,
      false => h < 80 ? ColorName.orange : ColorName.yellow,
    },
    >= 112 && < 170 => ColorName.green,
    >= 170 && < 215 => ColorName.turquoise,
    >= 215 && < 265 => ColorName.blue,
    >= 265 && < 310 => ColorName.violet,
    _ => l >= 0.78 ? ColorName.pink : ColorName.magenta,
  };
  return (
    name: name,
    shade: l >= 0.85
        ? ColorShade.light
        : l < 0.45
        ? ColorShade.dark
        : ColorShade.normal,
  );
}

/// «Rosa claro», «azul oscuro», «gris»: [describeColor] in words.
String colorNameLabel(AppL10n l10n, OkLch color) {
  final (:name, :shade) = describeColor(color);
  final word = switch (name) {
    ColorName.white => l10n.colorNameWhite,
    ColorName.black => l10n.colorNameBlack,
    ColorName.gray => l10n.colorNameGray,
    ColorName.pink => l10n.colorNamePink,
    ColorName.red => l10n.colorNameRed,
    ColorName.orange => l10n.colorNameOrange,
    ColorName.brown => l10n.colorNameBrown,
    ColorName.yellow => l10n.colorNameYellow,
    ColorName.green => l10n.colorNameGreen,
    ColorName.turquoise => l10n.colorNameTurquoise,
    ColorName.blue => l10n.colorNameBlue,
    ColorName.violet => l10n.colorNameViolet,
    ColorName.magenta => l10n.colorNameMagenta,
  };
  return switch (shade) {
    ColorShade.light => l10n.colorNameLight(word),
    ColorShade.dark => l10n.colorNameDark(word),
    ColorShade.normal => word,
  };
}
