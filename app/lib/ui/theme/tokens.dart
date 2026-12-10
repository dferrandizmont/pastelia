import 'package:flutter/material.dart';

import '../../catalog/color_family.dart';

/// In the Pase design, the wallpaper fills the screen and the interface is
/// a cream card that stands apart from it. Square-ish
/// corners, thin ink borders, no pills.
@immutable
final class PasteliaTokens extends ThemeExtension<PasteliaTokens> {
  const PasteliaTokens({
    required this.page,
    required this.surface,
    required this.ink,
    required this.inkSecondary,
    required this.line,
    required this.selectedFill,
    required this.primary,
    required this.onPrimary,
    required this.favorite,
    required this.placeholder,
    required this.wallpaperEdge,
    required this.track,
    required this.overlayTag,
    required this.onOverlayTag,
    required this.previewInk,
    required this.previewTile,
    required this.previewTileBorder,
  });

  /// Background of the screens that are not a wallpaper (Ajustes, Favoritos).
  final Color page;

  /// The cream card, and the buttons that sit over a wallpaper.
  final Color surface;
  final Color ink;
  final Color inkSecondary;

  /// Decorative separators and unselected outlines. Never the only cue.
  final Color line;
  final Color selectedFill;
  final Color primary;
  final Color onPrimary;
  final Color favorite;
  final Color placeholder;

  /// A thin edge around thumbnails so pale wallpapers keep a shape.
  final Color wallpaperEdge;
  final Color track;

  /// The small tag over a preview wallpaper («Vista previa · 3 colores»).
  final Color overlayTag;
  final Color onOverlayTag;

  /// Text over the wallpaper in the clock preview, and its icon tiles. The
  /// preview imitates a phone over a pastel wallpaper, so both themes share it.
  final Color previewInk;
  final Color previewTile;
  final Color previewTileBorder;

  static const light = PasteliaTokens(
    page: Color(0xFFF4EBDD),
    surface: Color(0xFFFFFAF3),
    ink: Color(0xFF231B2E),
    inkSecondary: Color(0xFF5B5266),
    line: Color(0xFFD9D0C3),
    selectedFill: Color(0xFFF4EBDD),
    primary: Color(0xFF231B2E),
    onPrimary: Color(0xFFFFFAF3),
    favorite: Color(0xFFB4235F),
    placeholder: Color(0xFFE9DFD0),
    wallpaperEdge: Color(0x1F231B2E),
    track: Color(0xFFD9D0C3),
    overlayTag: Color(0xFF231B2E),
    onOverlayTag: Color(0xFFFFFAF3),
    previewInk: Color(0xFF231B2E),
    previewTile: Color(0xFFFFFAF3),
    previewTileBorder: Color(0x1A000000),
  );

  static const dark = PasteliaTokens(
    page: Color(0xFF1B1522),
    surface: Color(0xFF2A2233),
    ink: Color(0xFFF6EEE2),
    inkSecondary: Color(0xFFC9BED6),
    line: Color(0xFF4C4058),
    selectedFill: Color(0xFF3C3148),
    primary: Color(0xFFF6EEE2),
    onPrimary: Color(0xFF231B2E),
    favorite: Color(0xFFFF8CB6),
    placeholder: Color(0xFF3A3045),
    wallpaperEdge: Color(0x33FFFAF3),
    track: Color(0xFF5A4D68),
    overlayTag: Color(0xFF231B2E),
    onOverlayTag: Color(0xFFFFFAF3),
    previewInk: Color(0xFF231B2E),
    previewTile: Color(0xFFFFFAF3),
    previewTileBorder: Color(0x1A000000),
  );

  static PasteliaTokens of(BuildContext context) =>
      Theme.of(context).extension<PasteliaTokens>()!;

  /// The little swatch on each family row of the filter (from the mockups).
  /// `ink` draws its rim, which keeps the pale ones at 3:1 on the card.
  Color familyDot(ColorFamily family) => switch (family) {
    ColorFamily.lilac => const Color(0xFFC9B3F5),
    ColorFamily.pink => const Color(0xFFF6B3CF),
    ColorFamily.peach => const Color(0xFFF8C4AA),
    ColorFamily.sand => const Color(0xFFF4E39B),
    ColorFamily.mint => const Color(0xFF9FE3C8),
    ColorFamily.aqua => const Color(0xFFA9C8F5),
    ColorFamily.neutral => const Color(0xFFD8D0CA),
    ColorFamily.terrosa => const Color(0xFFD6A88D),
  };

  @override
  PasteliaTokens copyWith() => this;

  @override
  PasteliaTokens lerp(ThemeExtension<PasteliaTokens>? other, double t) =>
      t < 0.5 ? this : (other as PasteliaTokens? ?? this);
}

/// Corner radii: small on purpose. Cards 6, buttons 5, targets and swatches 4,
/// thumbnails 3. Nothing is a pill.
abstract final class PasteliaRadius {
  static const double card = 6;
  static const double button = 5;
  static const double chip = 4;
  static const double thumb = 3;
  static const double tile = 8;
}

/// Spacing scale.
abstract final class PasteliaSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;

  /// Outer margin of the cream card and the top buttons over a wallpaper.
  static const double edge = 12;
}

/// Bricolage Grotesque, a variable font. Weight goes through `wght` and the
/// optical size follows the point size through `opsz`, as a browser does.
abstract final class PasteliaText {
  static const family = 'Bricolage Grotesque';

  static TextStyle style(
    double size,
    double line,
    int weight,
    Color color, {
    double? letterSpacing,
    bool tabularFigures = false,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: line / size,
    fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
    fontVariations: [
      FontVariation('wght', weight.toDouble()),
      FontVariation('opsz', size.clamp(12.0, 96.0).toDouble()),
    ],
    fontFeatures: tabularFigures ? const [FontFeature.tabularFigures()] : null,
    letterSpacing: letterSpacing,
    color: color,
  );

  static TextStyle brand(PasteliaTokens t) =>
      style(20, 24, 800, t.ink, letterSpacing: -0.4);
  static TextStyle display(PasteliaTokens t) =>
      style(28, 34, 800, t.ink, letterSpacing: -0.56);
  static TextStyle welcome(PasteliaTokens t) =>
      style(26, 32, 700, t.ink, letterSpacing: -0.4);
  static TextStyle title(PasteliaTokens t) =>
      style(22, 26, 700, t.ink, letterSpacing: -0.22);
  static TextStyle heading(PasteliaTokens t) => style(18, 26, 700, t.ink);
  static TextStyle row(PasteliaTokens t) => style(16, 22, 500, t.ink);
  static TextStyle rowStrong(PasteliaTokens t) => style(16, 22, 700, t.ink);
  static TextStyle body(PasteliaTokens t) => style(14, 21, 400, t.inkSecondary);
  static TextStyle label(PasteliaTokens t) => style(13, 18, 600, t.ink);
  static TextStyle caption(PasteliaTokens t) =>
      style(13, 20, 400, t.inkSecondary);
  static TextStyle small(PasteliaTokens t) =>
      style(12, 16, 500, t.inkSecondary);
  static TextStyle section(PasteliaTokens t) => style(13, 18, 700, t.ink);
  static TextStyle button(Color color) => style(15, 20, 600, color);

  /// The same style one step heavier, for **bold** spans inside a sentence.
  static TextStyle emphasized(TextStyle base) => base.copyWith(
    fontWeight: FontWeight.w700,
    fontVariations: [
      const FontVariation('wght', 700),
      FontVariation('opsz', (base.fontSize ?? 14).clamp(12.0, 96.0).toDouble()),
    ],
  );
}
