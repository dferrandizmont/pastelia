import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Registers the Bricolage Grotesque OFL text for the licenses page. Call once
/// at startup.
void registerFontLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString(
      'assets/fonts/BricolageGrotesque-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(['Bricolage Grotesque'], text);
  });
}

bool _registered = false;

ThemeData buildTheme(Brightness brightness) {
  final tokens = brightness == Brightness.dark
      ? PasteliaTokens.dark
      : PasteliaTokens.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: tokens.primary,
    onPrimary: tokens.onPrimary,
    secondary: tokens.primary,
    onSecondary: tokens.onPrimary,
    error: brightness == Brightness.dark
        ? const Color(0xFFFFB4AB)
        : const Color(0xFFB3261E),
    onError: brightness == Brightness.dark
        ? const Color(0xFF3A0905)
        : const Color(0xFFFFFFFF),
    surface: tokens.surface,
    onSurface: tokens.ink,
    onSurfaceVariant: tokens.inkSecondary,
    outline: tokens.ink,
    outlineVariant: tokens.line,
    surfaceContainerHighest: tokens.selectedFill,
  );
  final radius = BorderRadius.circular(PasteliaRadius.button);
  final base = ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: PasteliaText.family,
    scaffoldBackgroundColor: tokens.page,
    canvasColor: tokens.surface,
    splashColor: tokens.ink.withValues(alpha: 0.08),
    highlightColor: Colors.transparent,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    dividerColor: tokens.line,
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PasteliaRadius.card),
        side: BorderSide(color: tokens.line),
      ),
      titleTextStyle: PasteliaText.heading(tokens),
      contentTextStyle: PasteliaText.body(tokens),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      elevation: 0,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.ink,
        minimumSize: const Size(kMinInteractiveDimension, 44),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: PasteliaText.button(tokens.ink),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: tokens.primary,
      contentTextStyle: PasteliaText.style(14, 20, 500, tokens.onPrimary),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 2,
      activeTrackColor: tokens.ink,
      inactiveTrackColor: tokens.track,
      thumbColor: tokens.ink,
      overlayColor: tokens.ink.withValues(alpha: 0.10),
      thumbShape: const SquareSliderThumb(),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
      trackShape: const RectangularSliderTrackShape(),
      tickMarkShape: SliderTickMarkShape.noTickMark,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tokens.ink,
      circularTrackColor: Colors.transparent,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: tokens.ink,
      selectionColor: tokens.ink.withValues(alpha: 0.18),
      selectionHandleColor: tokens.ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: brightness == Brightness.dark
          ? tokens.page
          : const Color(0xFFFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: tokens.ink, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: tokens.ink, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: tokens.ink, width: 2.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.error, width: 2.5),
      ),
    ),
  );
  return base.copyWith(
    extensions: [tokens],
    textTheme: base.textTheme.apply(
      fontFamily: PasteliaText.family,
      bodyColor: tokens.ink,
      displayColor: tokens.ink,
    ),
  );
}

/// A small square thumb, 12 px, as in the mockups. The overlay keeps the touch
/// area generous.
final class SquareSliderThumb extends SliderComponentShape {
  const SquareSliderThumb();

  static const _side = 12.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(_side);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final grow = 1 + 0.25 * activationAnimation.value;
    final rect = Rect.fromCenter(
      center: center,
      width: _side * grow,
      height: _side * grow,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      Paint()..color = sliderTheme.thumbColor!,
    );
  }
}

SystemUiOverlayStyle overlayStyleFor(Brightness brightness) =>
    brightness == Brightness.dark
    ? SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      )
    : SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      );

/// Dark status bar icons, for screens whose top is a pastel wallpaper in both
/// themes.
SystemUiOverlayStyle get wallpaperOverlayStyle =>
    SystemUiOverlayStyle.dark.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    );
