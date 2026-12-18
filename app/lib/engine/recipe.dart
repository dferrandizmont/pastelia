import 'dart:convert';
import 'dart:typed_data';

import 'malla_layout.dart';
import 'oklab.dart';
import 'palette.dart';
import 'rng.dart';
import 'styles/composicion.dart';
import 'styles/style_generator.dart';
import 'styles/styles.dart';

final class Recipe {
  Recipe({
    int? engineVersion,
    this.style = 'malla',
    required this.seed,
    this.softness = _defaultSoftness,
    this.grain = _defaultGrain,
    this.amount = _defaultAmount,
    List<OkLch>? paletteOverride,
    this.organicoAccent,
    this.paletteFamily = PaletteFamily.pastel,
    this.variant = 0,
  }) : engineVersion = engineVersion ?? styleFor(style)?.engineVersion ?? 1,
       paletteOverride = paletteOverride == null
           ? null
           : List.unmodifiable(paletteOverride) {
    if (styleFor(style, engineVersion: this.engineVersion) == null) {
      throw ArgumentError('Estilo o versión de motor no compatible');
    }
    RangeError.checkValueInInterval(seed, 0, uint32Mask, 'seed');
    RangeError.checkValueInInterval(variant, 0, uint32Mask, 'variant');
    _checkUnit(softness, 'softness');
    _checkUnit(grain, 'grain');
    _checkUnit(amount, 'amount');
    if (organicoAccent != null &&
        (paletteOverride == null ||
            (organicoAccent != TerrosaTone.marron &&
                organicoAccent != TerrosaTone.petroleo))) {
      throw ArgumentError('Acento de Orgánico no válido');
    }
    if (this.paletteOverride case final palette?) {
      RangeError.checkValueInInterval(palette.length, 1, 9, 'paletteOverride');
      for (final color in palette) {
        _checkUnit(color.l, 'l');
        if (!color.c.isFinite || color.c < 0 || !color.h.isFinite) {
          throw ArgumentError('Coordenadas OKLCH no válidas');
        }
      }
    }
  }

  static const _defaultSoftness = 0.6;
  static const _defaultGrain = 0.35;
  static const _defaultAmount = 0.5;
  static const _defaults = [_defaultSoftness, _defaultGrain, _defaultAmount];
  static final supportedStyles = List<String>.unmodifiable(styles.keys);
  static final _codePattern = RegExp(
    r'^([a-z]+[0-9]+)-([0-9a-fA-F]{8})-([A-Za-z0-9_-]{1,327})$',
  );
  static const _terrosaBit = 32;
  static const _organicoBrownBit = 64;
  static const _organicoPetrolBit = 128;

  final int engineVersion;
  final String style;
  final int seed;
  final double softness;
  final double grain;
  final double amount;
  final List<OkLch>? paletteOverride;

  /// The pinned accent for Orgánico, separate from the shared base pigments.
  final TerrosaTone? organicoAccent;

  final PaletteFamily paletteFamily;
  final int variant;

  List<OkLch> get fittedPalette => [
    for (final color
        in paletteOverride ?? paletteForSeed(seed, family: paletteFamily))
      color.fitSrgb(),
  ];

  /// The reserved Orgánico pigment to paint or carry across styles.
  TerrosaTone? get effectiveOrganicoAccent {
    if (organicoAccent != null) return organicoAccent;
    if (style != 'organico' || paletteOverride != null) return null;
    return _seededOrganicoAccent;
  }

  TerrosaTone get _seededOrganicoAccent =>
      Rng(seed ^ 0x4F52434F)
          .pick(const [TerrosaTone.marron, TerrosaTone.petroleo]);

  /// The family selected for painting, or null for an explicit palette.
  PaletteFamily? get effectivePaletteFamily =>
      paletteOverride == null ? _seededPaletteFamily : null;

  PaletteFamily get _seededPaletteFamily {
    final styleFamily = styleFor(
      style,
      engineVersion: engineVersion,
    )!.defaultPaletteFamily;
    if (styleFamily != null) return styleFamily;
    if (paletteFamily == PaletteFamily.terrosa) return paletteFamily;
    final slot = (seed - 1) % 12;
    final earthy = switch (style) {
      'dunas' => const [1, 4, 7, 11].contains(slot),
      'composicion' => const [0, 2, 5, 9].contains(slot),
      'capas' => seed % 9 == 0,
      _ => false,
    };
    return earthy ? PaletteFamily.terrosa : paletteFamily;
  }

  /// Base pigments used by the style before assigning them to figures and
  /// deriving role-specific colors such as shadows, paper and accents.
  List<OkLch> get effectivePalette {
    final family = effectivePaletteFamily;
    if (family == null) return fittedPalette;
    final palette = family == paletteFamily
        ? fittedPalette
        : paletteForSeed(seed, family: family);
    return switch (style) {
      'dunas' => [for (final color in palette) _softenVividPastel(color, .83)],
      'composicion' => [
        for (final color in palette) _softenVividPastel(color, .80),
      ],
      // These styles can use the accent across a wide, nearly solid area.
      'papel' || 'modulo' || 'relieve' || 'capas' => [
        for (final color in palette)
          OkLch(
            color.l.clamp(.82, 1),
            color.c.clamp(0, .088),
            color.h,
          ).fitSrgb(),
      ],
      'tinta' => [
        for (final color in palette)
          OkLch(color.l.clamp(0, .922), color.c, color.h).fitSrgb(),
      ],
      _ => palette,
    };
  }

  static OkLch _softenVividPastel(OkLch color, double minLightness) {
    final hue = color.h % 360;
    final limit = hue >= 148 && hue < 275 ? .074 : .096;
    return OkLch(
      color.l < minLightness ? minLightness : color.l,
      color.c > limit ? limit : color.c,
      hue,
    ).fitSrgb();
  }

  /// Switches to the current engine of [id]. Variants are local to a style.
  Recipe withStyle(String id) => id == style
      ? this
      : Recipe(
          style: id,
          seed: seed,
          softness: softness,
          grain: grain,
          amount: amount,
          paletteOverride: paletteOverride,
          organicoAccent: organicoAccent,
          paletteFamily: paletteFamily,
        );

  /// Switches styles with the same seed and settings, pinning this recipe's
  /// effective base pigments as an explicit palette in the destination style.
  /// Orgánico's reserved accent travels separately and only paints in Orgánico.
  /// The destination uses its current engine and starts at variant zero.
  /// Selecting the current style returns this recipe as-is.
  Recipe withStylePinned(String id) => id == style
      ? this
      : withStyle(id).copyWith(
          paletteOverride: effectivePalette,
          organicoAccent: effectiveOrganicoAccent,
        );

  /// Variant [n] of the same base recipe. Zero selects the original layout.
  /// Returns null if the style has no valid variant.
  Recipe? anotherVersion(int n) {
    final generator = styleFor(style, engineVersion: engineVersion)?.generator;
    if (generator is StyleWithVariants) return copyWith(variant: n);
    if (style != 'malla') {
      return styleFor(style, engineVersion: engineVersion)!.available
          ? copyWith(variant: n)
          : null;
    }
    final candidate = copyWith(variant: n);
    if (n == 0) return candidate;
    return mallaComposition(seed, n, effectivePalette).legacyConflict
        ? null
        : candidate;
  }

  /// Advances the composition and optionally picks fresh seeded pigments.
  /// The resulting override can be replayed independently of this selection.
  /// [generatedFamily] can carry a catalog filter's explicit family.
  Recipe? nextVersion({
    required bool changePalette,
    PaletteFamily? generatedFamily,
  }) {
    if (variant == uint32Mask) return null;
    final next = variant + 1;
    if (!changePalette) return anotherVersion(next);
    final definition = styleFor(style, engineVersion: engineVersion)!;
    if (!definition.available && definition.generator is! StyleWithVariants) {
      return null;
    }

    final family = generatedFamily ?? _seededPaletteFamily;
    final current = effectivePalette;
    // Keep candidate selection independent of the display or export size.
    const canvas = (width: 9.0, height: 20.0);
    final generator = definition.generator;
    (double, double, double) coordinates(OkLab lab) => (lab.l, lab.a, lab.b);
    final painted = generator
        .paintedPigmentsFor(this, canvas)
        .map(coordinates)
        .toSet();
    final paintedInNextLayout = generator
        .paintedPigmentsFor(copyWith(variant: next), canvas)
        .map(coordinates)
        .toSet();
    final rng = Rng(seed ^ Rng(next ^ 0x50414C45).nextUint32());
    final accent = style == 'organico' && family == PaletteFamily.terrosa
        ? _seededOrganicoAccent
        : null;
    for (var attempt = 0; attempt < 64; attempt++) {
      final palette = paletteForSeed(rng.nextUint32(), family: family);
      if (samePalette(palette, current)) continue;
      // Comparing styles pins these pigments onto the original seed's mesh.
      final baseLayout = MallaLayout(mallaCompositionRng(seed), palette.length);
      if (!fitsMallaLayout(baseLayout, palette)) continue;
      final candidate = copyWith(
        paletteOverride: palette,
        organicoAccent: accent,
      ).anotherVersion(next);
      if (candidate == null) continue;
      if (!const ComposicionGenerator().hasLightBackground(
        candidate.withStylePinned('composicion'),
      )) {
        continue;
      }
      final pigments = generator
          .paintedPigmentsFor(candidate, canvas)
          .map(coordinates);
      if (pigments.any((color) => !painted.contains(color)) &&
          pigments.any((color) => !paintedInNextLayout.contains(color))) {
        return candidate;
      }
    }
    return null;
  }

  /// Replacing the explicit palette also replaces its pinned Orgánico accent.
  Recipe copyWith({
    int? seed,
    double? softness,
    double? grain,
    double? amount,
    List<OkLch>? paletteOverride,
    TerrosaTone? organicoAccent,
    PaletteFamily? paletteFamily,
    int? variant,
  }) => Recipe(
    engineVersion: engineVersion,
    style: style,
    seed: seed ?? this.seed,
    softness: softness ?? this.softness,
    grain: grain ?? this.grain,
    amount: amount ?? this.amount,
    paletteOverride: paletteOverride ?? this.paletteOverride,
    organicoAccent:
        organicoAccent ??
        (paletteOverride == null ? this.organicoAccent : null),
    paletteFamily: paletteFamily ?? this.paletteFamily,
    variant: variant ?? this.variant,
  );

  Map<String, Object?> toJson() => {
    'engineVersion': engineVersion,
    'style': style,
    'seed': seed,
    'softness': softness,
    'grain': grain,
    'amount': amount,
    if (paletteFamily != PaletteFamily.pastel)
      'paletteFamily': paletteFamily.name,
    if (variant != 0) 'variant': variant,
    if (organicoAccent case final accent?) 'organicoAccent': accent.name,
    if (paletteOverride case final palette?)
      'paletteOverride': [
        for (final color in palette) {'l': color.l, 'c': color.c, 'h': color.h},
      ],
  };

  factory Recipe.fromJson(Map<String, Object?> json) {
    final palette = json['paletteOverride'] as List<Object?>?;
    final accent = json['organicoAccent'] as String?;
    return Recipe(
      engineVersion: json['engineVersion'] as int? ?? 1,
      style: json['style'] as String? ?? 'malla',
      seed: json['seed'] as int,
      softness: (json['softness'] as num?)?.toDouble() ?? _defaultSoftness,
      grain: (json['grain'] as num?)?.toDouble() ?? _defaultGrain,
      amount: (json['amount'] as num?)?.toDouble() ?? _defaultAmount,
      variant: json['variant'] as int? ?? 0,
      paletteFamily: PaletteFamily.values.byName(
        json['paletteFamily'] as String? ?? 'pastel',
      ),
      organicoAccent: accent == null ? null : TerrosaTone.values.byName(accent),
      paletteOverride: palette?.map((value) {
        final color = value as Map<String, Object?>;
        return OkLch(
          (color['l'] as num).toDouble(),
          (color['c'] as num).toDouble(),
          (color['h'] as num).toDouble(),
        );
      }).toList(),
    );
  }

  /// The payload encodes a mask, optional uint32 variant, non-default settings
  /// and optional palette triples as IEEE 754 doubles, all big-endian.
  String toCode() {
    final stylePrefix = styleFor(
      style,
      engineVersion: engineVersion,
    )!.codePrefix;
    final prefix = '$stylePrefix$engineVersion';
    final settings = [softness, grain, amount];
    final seedHex = seed.toRadixString(16).padLeft(8, '0');
    var mask = 0;
    final values = <double>[];
    for (var i = 0; i < settings.length; i++) {
      if (settings[i] != _defaults[i]) {
        mask |= 1 << i;
        values.add(settings[i]);
      }
    }
    if (paletteOverride case final palette?) {
      mask |= 8;
      for (final color in palette) {
        values.addAll([color.l, color.c, color.h]);
      }
    }
    if (variant != 0) mask |= 16;
    if (paletteFamily == PaletteFamily.terrosa) mask |= _terrosaBit;
    mask |= switch (organicoAccent) {
      TerrosaTone.marron => _organicoBrownBit,
      TerrosaTone.petroleo => _organicoPetrolBit,
      _ => 0,
    };
    if (mask == 0) return '$prefix-$seedHex-d';

    final offset = variant == 0 ? 1 : 5;
    final bytes = ByteData(offset + 8 * values.length)..setUint8(0, mask);
    if (variant != 0) bytes.setUint32(1, variant);
    for (var i = 0; i < values.length; i++) {
      bytes.setFloat64(offset + 8 * i, values[i]);
    }
    final payload = base64UrlEncode(bytes.buffer.asUint8List())
        .split('=')
        .first;
    return '$prefix-$seedHex-$payload';
  }

  /// Checks the code envelope and leaves an unsupported engine's payload opaque.
  static bool hasUnsupportedCodePrefix(String code) {
    final match = _codePattern.firstMatch(code);
    return match != null &&
        match.end == code.length &&
        styleForCodePrefix(match[1]!)?.available != true;
  }

  /// Unpublished codes can be replayed by explicitly opting into preview.
  factory Recipe.fromCode(String code, {bool allowUnavailable = false}) {
    final match = _codePattern.firstMatch(code);
    if (match == null || match.end != code.length) {
      throw const FormatException('Código de receta no válido');
    }
    final prefix = match[1]!;
    final style = styleForCodePrefix(prefix);
    if (style == null || (!style.available && !allowUnavailable)) {
      throw FormatException('Prefijo de estilo o versión desconocido: $prefix');
    }
    final seed = int.parse(match[2]!, radix: 16);
    final payload = match[3]!;
    if (payload == 'd') {
      return Recipe(
        seed: seed,
        style: style.id,
        engineVersion: style.engineVersion,
      );
    }

    final bytes = ByteData.sublistView(
      base64Url.decode(base64Url.normalize(payload)),
    );
    final mask = bytes.getUint8(0);
    if (mask == 0) {
      throw const FormatException('Ajustes de receta no válidos');
    }
    final organicoAccent = switch (mask &
        (_organicoBrownBit | _organicoPetrolBit)) {
      0 => null,
      _organicoBrownBit => TerrosaTone.marron,
      _organicoPetrolBit => TerrosaTone.petroleo,
      _ => throw const FormatException('Acento de Orgánico no válido'),
    };
    var variant = 0;
    var offset = 1;
    if (mask & 16 != 0) {
      if (bytes.lengthInBytes < 5 || bytes.getUint32(1) == 0) {
        throw const FormatException('Variante de receta no válida');
      }
      variant = bytes.getUint32(1);
      offset += 4;
    }
    final settings = [..._defaults];
    for (var i = 0; i < settings.length; i++) {
      if (mask & (1 << i) == 0) continue;
      if (offset + 8 > bytes.lengthInBytes) {
        throw const FormatException('Ajustes de receta incompletos');
      }
      settings[i] = bytes.getFloat64(offset);
      offset += 8;
    }
    final paletteSize = bytes.lengthInBytes - offset;
    final hasPalette = mask & 8 != 0;
    if (organicoAccent != null && !hasPalette) {
      throw const FormatException('El acento de Orgánico requiere una paleta');
    }
    if (hasPalette
        ? paletteSize < 24 || paletteSize > 216 || paletteSize % 24 != 0
        : paletteSize != 0) {
      throw const FormatException('Paleta de receta no válida');
    }
    return Recipe(
      style: style.id,
      engineVersion: style.engineVersion,
      seed: seed,
      softness: settings[0],
      grain: settings[1],
      amount: settings[2],
      variant: variant,
      organicoAccent: organicoAccent,
      paletteFamily: mask & _terrosaBit == 0
          ? PaletteFamily.pastel
          : PaletteFamily.terrosa,
      paletteOverride: hasPalette
          ? [
              for (var i = offset; i < bytes.lengthInBytes; i += 24)
                OkLch(
                  bytes.getFloat64(i),
                  bytes.getFloat64(i + 8),
                  bytes.getFloat64(i + 16),
                ),
            ]
          : null,
    );
  }

  static void _checkUnit(double value, String name) {
    if (!value.isFinite || value < 0 || value > 1) {
      throw RangeError.range(value, 0, 1, name);
    }
  }
}
