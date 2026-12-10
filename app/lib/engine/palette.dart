import 'malla_layout.dart';
import 'oklab.dart';
import 'rng.dart';

enum _Harmony { analogous, splitComplementary, softTriad }

enum PaletteFamily { pastel, terrosa }

enum TerrosaTone {
  crema(OkLch(.950, .030, 88)),
  crema2(OkLch(.925, .040, 80)),
  mostaza(OkLch(.910, .095, 92)),
  mostazaOsc(OkLch(.910, .100, 85)),
  terracota(OkLch(.860, .085, 45)),
  terracotaC(OkLch(.860, .060, 50)),
  salvia(OkLch(.820, .045, 140)),
  salviaC(OkLch(.910, .035, 130)),
  rosa(OkLch(.850, .048, 12)),
  rosaC(OkLch(.905, .030, 15)),
  azul(OkLch(.820, .036, 235)),
  azulC(OkLch(.880, .030, 230)),
  salviaOsc(OkLch(.780, .050, 150)),

  // Only for a dedicated accent or isolated patch in a style's composition.
  petroleo(OkLch(.405, .055, 212)),
  marron(OkLch(.450, .055, 50)),
  marino(OkLch(.385, .050, 255));

  const TerrosaTone(this._color);

  final OkLch _color;

  OkLch get color => _color.fitSrgb();
}

// Keep close pairs in separate palettes. Index zero is the light accent.
final _terrosaPalettes =
    [
          [
            TerrosaTone.terracota,
            TerrosaTone.crema,
            TerrosaTone.mostaza,
            TerrosaTone.salvia,
            TerrosaTone.rosa,
            TerrosaTone.azul,
          ],
          [
            TerrosaTone.azul,
            TerrosaTone.crema2,
            TerrosaTone.mostaza,
            TerrosaTone.terracotaC,
            TerrosaTone.salvia,
          ],
          [
            TerrosaTone.terracota,
            TerrosaTone.rosaC,
            TerrosaTone.rosa,
            TerrosaTone.salvia,
            TerrosaTone.mostaza,
            TerrosaTone.azulC,
          ],
          [
            TerrosaTone.terracota,
            TerrosaTone.salviaC,
            TerrosaTone.salvia,
            TerrosaTone.crema,
            TerrosaTone.azul,
            TerrosaTone.mostaza,
          ],
          [
            TerrosaTone.terracotaC,
            TerrosaTone.crema,
            TerrosaTone.mostazaOsc,
            TerrosaTone.salvia,
            TerrosaTone.azulC,
          ],
          [
            TerrosaTone.salviaOsc,
            TerrosaTone.rosaC,
            TerrosaTone.rosa,
            TerrosaTone.salviaC,
            TerrosaTone.azulC,
          ],
        ]
        .map(
          (tones) => List<OkLch>.unmodifiable(tones.map((tone) => tone.color)),
        )
        .toList();

/// Recognizes the built-in terrosa pigments when stored as an override.
bool isTerrosaPalette(List<OkLch> palette) =>
    _terrosaPalettes.any((candidate) => samePalette(candidate, palette));

bool samePalette(List<OkLch> a, List<OkLch> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final first = a[i];
    final second = b[i];
    if (first.l != second.l || first.c != second.c || first.h != second.h) {
      return false;
    }
  }
  return true;
}

// Four in-gamut colors with the same hue, separated by at least 0.04 ΔE.
const _fallback = [
  OkLch(0.80, 0.10, 330),
  OkLch(0.85, 0.056, 330),
  OkLch(0.90, 0.054, 330),
  OkLch(0.94, 0.035, 330),
];

/// The first color is the accent. Distances are checked after gamut mapping.
List<OkLch> paletteForSeed(
  int seed, {
  PaletteFamily family = PaletteFamily.pastel,
  int maxCandidates = 64,
}) {
  RangeError.checkValueInInterval(maxCandidates, 0, 64, 'maxCandidates');
  final rng = Rng(seed);
  if (family == PaletteFamily.terrosa) return rng.pick(_terrosaPalettes);
  for (var iteration = 0; iteration < maxCandidates; iteration++) {
    final harmony = rng.pick(_Harmony.values);
    final count = rng.pick(const [4, 5, 6]);
    final anchor = rng.range(0, 360);
    final spread = rng.range(20, 40);
    final hues = switch (harmony) {
      _Harmony.analogous => [-spread, 0.0, spread],
      _Harmony.splitComplementary => [0.0, 180 - spread, 180 + spread],
      _Harmony.softTriad => [0.0, 120 - spread / 2, 240 + spread / 2],
    };
    final colors = <OkLch>[];
    final labs = <OkLab>[];
    for (var attempt = 0; attempt < 160 && colors.length < count; attempt++) {
      final accent = colors.isEmpty;
      final lightnessRoll = rng.nextDouble();
      final chromaRoll = rng.nextDouble();
      final hue =
          (anchor + hues[colors.length % hues.length] + rng.range(-10, 10)) %
          360;
      final (minL, maxL) = switch (hue) {
        >= 70 && <= 135 => (0.91, 0.95),
        >= 40 && < 70 => (0.86, 0.94),
        _ => accent ? (0.78, 0.85) : (0.82, 0.94),
      };
      final minC = accent ? 0.09 : 0.035;
      final maxC = accent ? (hue >= 70 && hue <= 135 ? 0.11 : 0.13) : 0.10;
      final candidate = OkLch(
        minL + (maxL - minL) * lightnessRoll,
        minC + (maxC - minC) * chromaRoll,
        hue,
      ).fitSrgb();
      if (candidate.c < 0.03) continue;
      final lab = candidate.toLab();
      // Small margin above 0.04 keeps accepted pairs clear of the cutoff.
      if (labs.any((other) => lab.distanceSquared(other) < 0.04001 * 0.04001)) {
        continue;
      }
      colors.add(candidate);
      labs.add(lab);
    }
    if (colors.length == count &&
        fitsMallaLayout(
          MallaLayout(mallaCompositionRng(seed), count),
          colors,
        )) {
      return List.unmodifiable(colors);
    }
  }
  return _fallback;
}

bool fitsMallaLayout(MallaLayout layout, List<OkLch> colors) {
  // Checking all nine cells covers every amount. Smaller layouts only drop
  // sites or replace the last color with the exempt accent.
  for (var i = 0; i < layout.cells.length; i++) {
    final first = layout.colorAt(i);
    for (var j = 0; j < i; j++) {
      if (layout.areAdjacent(i, j) &&
          conflictingMallaColors(colors, first, layout.colorAt(j))) {
        return false;
      }
    }
  }
  return true;
}

bool conflictingMallaColors(List<OkLch> colors, int first, int second) {
  if (first == 0 || second == 0) return false;
  if (colors[first].c <= 0.06 || colors[second].c <= 0.06) return false;
  final difference = ((colors[first].h % 360) - (colors[second].h % 360)).abs();
  return difference > 150 && difference < 210;
}

/// Resolves the layout using the same attempts for new variants and replay.
({MallaLayout layout, Rng rng, bool legacyConflict}) mallaComposition(
  int baseSeed,
  int variant,
  List<OkLch> palette,
) {
  final baseRng = mallaCompositionRng(baseSeed);
  if (variant == 0) {
    return (
      layout: MallaLayout(baseRng, palette.length),
      rng: baseRng,
      legacyConflict: false,
    );
  }

  final variation = Rng(baseSeed ^ Rng(variant).nextUint32());
  for (var attempt = 0; attempt < 12; attempt++) {
    final seed = variation.nextUint32();
    if (seed == baseSeed) continue;
    final rng = mallaCompositionRng(seed);
    final layout = MallaLayout(rng, palette.length);
    if (fitsMallaLayout(layout, palette)) {
      return (layout: layout, rng: rng, legacyConflict: false);
    }
  }

  // Hold site order and color assignment while varying offsets, weights and
  // warp from a separate seed. Generated palettes are valid in this layout.
  final base = MallaLayout(baseRng, palette.length);
  return (
    layout: base,
    rng: mallaCompositionRng(variation.nextUint32()),
    legacyConflict: !fitsMallaLayout(base, palette),
  );
}
