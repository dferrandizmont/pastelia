import 'oklab.dart';
import 'palette.dart' show conflictingMallaColors;

final _hex = RegExp(r'^#?([0-9a-f]{3}|[0-9a-f]{6})$', caseSensitive: false);
final _rgbFunction = RegExp(r'^rgb\(\s*(.*?)\s*\)$', caseSensitive: false);
final _commaRgb = RegExp(
  r'^([0-9]{1,3})\s*,\s*([0-9]{1,3})\s*,\s*([0-9]{1,3})$',
);
final _spaceRgb = RegExp(r'^([0-9]{1,3})\s+([0-9]{1,3})\s+([0-9]{1,3})$');

/// Reads short or long hex, decimal RGB, or rgb(r, g, b).
OkLch? parseUserColor(String input) {
  final value = input.trim();
  final hex = _hex.firstMatch(value)?[1];
  if (hex != null) {
    final number = int.parse(hex, radix: 16);
    if (hex.length == 3) {
      return fromRgb(
        (number >> 8) * 17,
        ((number >> 4) & 15) * 17,
        (number & 15) * 17,
      );
    }
    return fromRgb(number >> 16, (number >> 8) & 255, number & 255);
  }

  final function = _rgbFunction.firstMatch(value);
  final match =
      _commaRgb.firstMatch(function?[1] ?? value) ??
      (function == null ? _spaceRgb.firstMatch(value) : null);
  if (match == null) return null;
  final r = int.parse(match[1]!);
  final g = int.parse(match[2]!);
  final b = int.parse(match[3]!);
  if (r > 255 || g > 255 || b > 255) return null;
  return fromRgb(r, g, b);
}

/// What a half-typed field means. [unfinished] is for text that is not a
/// color yet but can still become one by typing more: the start of a decimal
/// RGB such as `200`, `200,`, `200, 180` or `rgb(200, 1`.
enum TypedColor { color, unfinished, invalid }

// The three ways to write a decimal RGB, each matched as the start of itself:
// what can still become `r, g, b`, `r g b` or `rgb(r, g, b)` by typing more.
// A start never mixes separators and never goes on after the third channel.
final _commaStart = RegExp(
  r'^([0-9]{1,3})(?:\s*,\s*(?:([0-9]{1,3})(?:\s*,\s*)?)?)?$',
);
final _spaceStart = RegExp(r'^([0-9]{1,3})\s+([0-9]{1,3})$');
final _functionStart = RegExp(
  r'^rgb\(\s*(?:([0-9]{1,3})(?:\s*,\s*(?:([0-9]{1,3})'
  r'(?:\s*,\s*(?:([0-9]{1,3}))?)?)?)?)?$',
  caseSensitive: false,
);
final _shortDigits = RegExp(r'^[0-9]{1,3}$');

/// Reads what the user has typed so far, live. An empty field is unfinished
/// too. Digits only, one to three figures and no `#`, are ambiguous: `200` is
/// a valid hex (#220000) and also the first channel of an RGB, so it is
/// [TypedColor.unfinished] and no color is read from it (unless it cannot be
/// a channel, like `300`). The same goes for any other start of an RGB whose
/// channels are all 0-255 and that is not complete yet. A complete color is
/// read as [parseUserColor] does. The decision depends only on the text.
/// Submitting the field reads it with [parseUserColor], where `200` is hex.
({TypedColor kind, OkLch? color}) readTypedColor(String input) {
  final value = input.trim();
  if (value.isEmpty ||
      (_shortDigits.hasMatch(value) && int.parse(value) <= 255)) {
    return (kind: TypedColor.unfinished, color: null);
  }
  final color = parseUserColor(value);
  if (color != null) return (kind: TypedColor.color, color: color);
  for (final start in [
    _commaStart.firstMatch(value),
    _spaceStart.firstMatch(value),
    _functionStart.firstMatch(value),
  ]) {
    if (start != null &&
        [for (var i = 1; i <= start.groupCount; i++) start[i]]
            .every((channel) => channel == null || int.parse(channel) <= 255)) {
      return (kind: TypedColor.unfinished, color: null);
    }
  }
  // The word that opens the function, letter by letter: `r`, `rg`, `rgb`.
  if ('rgb('.startsWith(value.toLowerCase())) {
    return (kind: TypedColor.unfinished, color: null);
  }
  return (kind: TypedColor.invalid, color: null);
}

String toHex(OkLch color) {
  final (r: r, g: g, b: b) = toRgb(color);
  String hex(int channel) => channel.toRadixString(16).padLeft(2, '0');
  return '#${hex(r)}${hex(g)}${hex(b)}'.toUpperCase();
}

({int r, int g, int b}) toRgb(OkLch color) {
  final (r: r, g: g, b: b) = color.fitSrgb().toLab().toSrgb();
  int byte(double channel) => (channel.clamp(0.0, 1.0) * 255).round();
  return (r: byte(r), g: byte(g), b: byte(b));
}

OkLch fromRgb(int r, int g, int b) {
  RangeError.checkValueInInterval(r, 0, 255, 'r');
  RangeError.checkValueInInterval(g, 0, 255, 'g');
  RangeError.checkValueInInterval(b, 0, 255, 'b');
  final lab = OkLab.fromSrgb((r: r / 255, g: g / 255, b: b / 255));
  // An achromatic input has no measured hue. Use a single hue for every grey.
  return r == g && g == b ? OkLch(lab.l, 0, 0) : lab.toLch();
}

const _minChroma = 0.03;
const _maxChroma = 0.10;
const _separationSquared = 0.04001 * 0.04001;

OkLch _fitPastel(OkLch color) {
  final fitted = color.fitSrgb();
  // The chosen lightness already admits the minimum chroma. Avoid losing
  // the last few bits of it to the gamut search's finite precision.
  return fitted.c < _minChroma ? OkLch(color.l, _minChroma, color.h) : fitted;
}

({double darkest, double lightest}) _pastelLightness(double hue) {
  final (min, max) = switch (hue) {
    >= 70 && <= 135 => (0.91, 0.95),
    >= 40 && < 70 => (0.86, 0.94),
    _ => (0.82, 0.94),
  };
  bool fits(double lightness) =>
      isInSrgbGamut(OkLch(lightness, _minChroma, hue).toLab().toLinearSrgb());
  if (fits(max)) return (darkest: min, lightest: max);

  // For some blue hues, the lightest in-gamut pastel is below the SPEC ceiling.
  var low = min;
  var high = max;
  for (var i = 0; i < 24; i++) {
    final mid = (low + high) / 2;
    if (fits(mid)) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return (darkest: min, lightest: low);
}

/// Keeps the hue and interpolates from the vivid to the light, soft end of
/// the pastel range.
OkLch pastelize(OkLch color, [double t = 0.5]) {
  final hue = color.h % 360;
  final (darkest: darkest, lightest: lightest) = _pastelLightness(hue);
  final level = t.clamp(0.0, 1.0);
  // The original lightness and chroma influence the middle of the slider.
  final influence = level * (1 - level);
  final lightness = level + influence * (color.l.clamp(0.0, 1.0) - 0.5);
  final softness = level + influence * (0.5 - (color.c / 0.25).clamp(0.0, 1.0));
  return _fitPastel(
    OkLch(
      darkest + (lightest - darkest) * lightness,
      _maxChroma - (_maxChroma - _minChroma) * softness,
      hue,
    ),
  );
}

/// Adjusts an already pastel swatch from its original value at [initialLevel].
OkLch _pastelizeSuggestion(OkLch color, double level, double initialLevel) {
  if (level == initialLevel) return color;
  final lighter = level > initialLevel;
  final end = pastelize(color, lighter ? 1 : 0);
  final weight = lighter
      ? (level - initialLevel) / (1 - initialLevel)
      : (initialLevel - level) / initialLevel;
  return OkLch(
    color.l + (end.l - color.l) * weight,
    color.c + (end.c - color.c) * weight,
    color.h,
  ).fitSrgb();
}

/// Repairs edited swatches around the untouched suggestion colors.
List<OkLch> paletteFromSuggestionLevels(
  List<OkLch> colors,
  List<double> levels, {
  required List<OkLch> suggestedColors,
  required double initialLevel,
}) {
  final fromSuggestion = colors.map(suggestedColors.contains).toList();
  final palette = _PaletteBuilder([
    for (final (i, color) in colors.indexed)
      fromSuggestion[i] && levels[i] == initialLevel ? color : null,
  ]);
  for (final (i, color) in colors.indexed) {
    palette.add(
      fromSuggestion[i]
          ? _pastelizeSuggestion(color, levels[i], initialLevel)
          : pastelize(color, levels[i]),
    );
  }
  return List.unmodifiable(palette.colors);
}

enum Harmony { mono, vecinos, contrarioSuave, trio, cuarteto }

final class PaletteSuggestion {
  PaletteSuggestion({
    required this.harmony,
    required List<OkLch> colors,
    required this.pastelness,
  }) : colors = List.unmodifiable(colors);

  final Harmony harmony;
  final List<OkLch> colors;
  final double pastelness;
}

/// Returns one suggestion per harmony, in descending order of pastelness.
List<PaletteSuggestion> suggestFrom(OkLch color) {
  final hue = pastelize(color).h;
  return List.unmodifiable([
    for (final (index, harmony) in Harmony.values.indexed)
      PaletteSuggestion(
        harmony: harmony,
        colors: _harmonyColors(color, hue, harmony, 1 - index / 4),
        pastelness: 1 - index / 4,
      ),
  ]);
}

List<OkLch> _harmonyColors(
  OkLch color,
  double hue,
  Harmony harmony,
  double pastelness,
) {
  if (harmony == Harmony.mono) {
    // At the start of the yellow interval, the available chroma is too narrow
    // to separate three swatches of exactly the input hue.
    final monoHue = hue >= 70 && hue < 73 ? 73.0 : hue;
    final (darkest: darkest, lightest: lightest) = _pastelLightness(monoHue);
    return [
      _fitPastel(OkLch(lightest, 0.035, monoHue)),
      OkLch(darkest, _minChroma, monoHue),
      _fitPastel(OkLch(darkest, 0.071, monoHue)),
    ];
  }

  final offsets = switch (harmony) {
    Harmony.vecinos => const [0, -30, 30],
    Harmony.contrarioSuave => const [0, 180, 180, 0],
    Harmony.trio => const [0, 120, 240],
    Harmony.cuarteto => const [0, 90, 180, 270],
    Harmony.mono => throw StateError('Handled above'),
  };
  final palette = _PaletteBuilder();
  for (final (index, offset) in offsets.indexed) {
    final level = pastelness + (index.isEven ? 0.0 : 0.18);
    palette.add(pastelize(OkLch(color.l, 0.04, hue + offset), level));
  }
  return palette.colors;
}

/// Keeps the user's order and completes the six swatches used by the styles.
List<OkLch> paletteFromUserColors(List<OkLch> colors, {double t = 0.5}) =>
    paletteFromUserColorLevels(colors, [for (final _ in colors) t]);

/// Like [paletteFromUserColors], with a pastel level for each color. Every
/// color goes through the same repair and the same palette builder, so the
/// six swatches keep their spacing whatever the levels.
List<OkLch> paletteFromUserColorLevels(
  List<OkLch> colors,
  List<double> levels,
) {
  RangeError.checkValueInInterval(colors.length, 1, 4, 'colors.length');
  if (levels.length != colors.length) {
    throw ArgumentError.value(
      levels.length,
      'levels.length',
      'must match colors.length (${colors.length})',
    );
  }
  final input = _softenOpposites([
    for (var i = 0; i < colors.length; i++) pastelize(colors[i], levels[i]),
  ]);
  final palette = _PaletteBuilder();
  for (final color in input) {
    palette.add(color);
  }

  const hueOffsets = [24, -24, 48, -48, 72];
  const levelOffsets = [0.25, -0.25, 0.4, -0.4, 0.0];
  for (var i = 0; palette.colors.length < 6; i++) {
    final from = i % input.length;
    final source = input[from];
    final derived = OkLch(source.l, source.c, source.h + hueOffsets[i]);
    palette.add(pastelize(derived, levels[from] + levelOffsets[i]));
  }
  return List.unmodifiable(palette.colors);
}

// Test desaturation and the angular boundaries against the original pastels.
List<OkLch> _softenOpposites(List<OkLch> colors) {
  final options = [
    for (final color in colors) [color],
  ];
  for (var i = 1; i < colors.length; i++) {
    final color = colors[i];
    for (var j = 1; j < colors.length; j++) {
      if (!conflictingMallaColors(colors, i, j)) continue;
      for (final direction in const [1, -1]) {
        var hue = (colors[j].h + direction * 150) % 360;
        final difference = (hue - colors[j].h).abs();
        if (difference > 150 && difference < 210) {
          // Keep the boundary feasible when rounding puts it just inside.
          hue = (hue - direction * 1e-12) % 360;
        }
        final (darkest: darkest, lightest: lightest) = _pastelLightness(hue);
        options[i].add(
          _fitPastel(OkLch(color.l.clamp(darkest, lightest), color.c, hue)),
        );
      }
    }
    if (options[i].length > 1) options[i].add(OkLch(color.l, 0.06, color.h));
  }
  if (options.every((choices) => choices.length == 1)) return colors;

  final originals = colors.map((color) => color.toLab()).toList();
  final candidate = [...colors];
  var best = colors;
  var bestCost = double.infinity;
  var bestSeparated = false;

  void search(int index, double cost, bool separated) {
    if (index == colors.length) {
      // The palette builder can repair collisions if none of these candidates
      // separates the input swatches on its own.
      if (bestSeparated && !separated) return;
      if (bestSeparated == separated && cost >= bestCost) return;
      best = [...candidate];
      bestCost = cost;
      bestSeparated = separated;
      return;
    }

    choices:
    for (final color in options[index]) {
      candidate[index] = color;
      final lab = color.toLab();
      var separates = separated;
      for (var other = 0; other < index; other++) {
        if (conflictingMallaColors(candidate, index, other)) continue choices;
        separates =
            separates &&
            lab.distanceSquared(candidate[other].toLab()) >= _separationSquared;
      }
      search(
        index + 1,
        cost + lab.distanceSquared(originals[index]),
        separates,
      );
    }
  }

  search(1, 0, true);
  return best;
}

final class _PaletteBuilder {
  _PaletteBuilder([this._fixed = const []]);

  final List<OkLch?> _fixed;
  final colors = <OkLch>[];
  late final _labs = [for (final color in _fixed.nonNulls) color.toLab()];

  void add(OkLch target) {
    final index = colors.length;
    final fixed = index < _fixed.length ? _fixed[index] : null;
    if (fixed != null) {
      colors.add(fixed);
      return;
    }
    final lab = target.toLab();
    final color =
        _closestAtHue(target, lab, target.h) ??
        _closestNearby(target, lab) ??
        // These six soft swatches are more than twice the minimum ΔE apart.
        // Each accepted color can rule out at most one.
        _spacedPastels.firstWhere((color) => _hasSeparation(color.toLab()));
    colors.add(color);
    _labs.add(color.toLab());
  }

  bool _hasSeparation(OkLab lab) =>
      _labs.every((other) => lab.distanceSquared(other) >= _separationSquared);

  double _maxChromaAtHue(double hue) {
    final index = colors.length;
    final trial = [
      ...colors,
      OkLch(0, _maxChroma, hue),
      ..._fixed.skip(index + 1).nonNulls,
    ];
    for (var i = 1; i < trial.length; i++) {
      if (i != index && conflictingMallaColors(trial, i, index)) return 0.06;
    }
    return _maxChroma;
  }

  OkLch? _closestAtHue(OkLch target, OkLab lab, double hue) {
    final maxChroma = _maxChromaAtHue(hue);
    if (hue == target.h && target.c <= maxChroma && _hasSeparation(lab)) {
      return target;
    }

    final (darkest: darkest, lightest: lightest) = _pastelLightness(hue);
    final unit = OkLch(0, 1, hue).toLab();
    var bestDistance = double.infinity;
    OkLch? best;
    for (final lightness in [
      target.l.clamp(darkest, lightest),
      for (var i = 0; i < 12; i++) darkest + (lightest - darkest) * i / 12,
      lightest,
    ]) {
      final ceiling = OkLch(lightness, maxChroma, hue).fitSrgb().c;
      if (ceiling < _minChroma) continue;
      for (final chroma in [
        target.c.clamp(_minChroma, ceiling),
        for (var i = 3; i / 100 < ceiling; i++) i / 100,
        ceiling,
      ]) {
        final candidate = OkLab(lightness, chroma * unit.a, chroma * unit.b);
        final distance = candidate.distanceSquared(lab);
        if (distance < bestDistance && _hasSeparation(candidate)) {
          best = OkLch(lightness, chroma, hue);
          bestDistance = distance;
        }
      }
    }
    return best;
  }

  OkLch? _closestNearby(OkLch target, OkLab lab) {
    for (final offset in const [12, -12, 24, -24, 48, -48]) {
      final candidate = _closestAtHue(target, lab, (target.h + offset) % 360);
      if (candidate != null) return candidate;
    }
    return null;
  }
}

const _spacedPastels = [
  OkLch(0.82, 0.06, 0),
  OkLch(0.82, 0.06, 150),
  OkLch(0.82, 0.06, 240),
  OkLch(0.91, 0.06, 90),
  OkLch(0.91, 0.06, 180),
  OkLch(0.91, 0.06, 330),
];
