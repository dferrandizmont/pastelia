import 'dart:convert';
import 'dart:math' show Random;

import '../engine/palette.dart';
import '../engine/recipe.dart';
import '../engine/rng.dart';
import '../engine/styles/styles.dart' as registry;
import 'color_family.dart';

/// The endless gallery of wallpapers.
///
/// Each cycle has one slot per selected style. A style's slots start with its
/// matching featured recipes in source order and continue with generated ones.
final class Catalog {
  Catalog({Iterable<Recipe> featured = const []}) {
    for (final recipe in featured) {
      if (!registry
          .styleFor(recipe.style, engineVersion: recipe.engineVersion)!
          .available) {
        continue;
      }
      final code = recipe.toCode();
      if (_featuredCodes.add(code)) {
        (_featuredByStyle[recipe.style] ??= []).add((
          recipe: recipe,
          family: colorFamilyOf(recipe),
        ));
        if (code == Recipe(seed: recipe.seed, style: recipe.style).toCode()) {
          (_reservedPositions[recipe.style] ??= []).add(
            _positionOf(recipe.seed),
          );
        }
      }
    }
    for (final positions in _reservedPositions.values) {
      positions.sort();
    }
  }

  factory Catalog.fromFeaturedJson(String source) {
    final json = jsonDecode(source);
    if (json is! List || json.any((code) => code is! String)) {
      throw const FormatException('Invalid featured recipe list');
    }
    return Catalog(featured: json.cast<String>().map(Recipe.fromCode));
  }

  static final styles = List<String>.unmodifiable(
    registry.styles.values
        .where((style) => style.available)
        .map((style) => style.id),
  );
  static final _pastelStyles = styles
      .where(
        (id) =>
            registry.styles[id]!.defaultPaletteFamily != PaletteFamily.terrosa,
      )
      .toList(growable: false);
  static const _scanLimit = 256;
  static const _offset = 0x8AB41D49;
  static const _stride = 0x1F123;
  static final _period = BigInt.one << 32;
  static final _inverseStride = BigInt.from(_stride).modInverse(_period);
  final _featuredByStyle =
      <String, List<({Recipe recipe, ColorFamily family})>>{};
  final _featuredCodes = <String>{};
  final _reservedPositions = <String, List<int>>{};

  static int _positionOf(int seed) =>
      ((BigInt.from(seed - _offset) * _inverseStride) % _period).toInt();

  // An odd stride permutes uint32 seeds. Its product fits in 53 bits.
  static int _seedAt(int position) =>
      (_offset + position * _stride) & uint32Mask;

  Recipe recipeAt(
    int index, {
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) {
    RangeError.checkNotNegative(index, 'index');
    final selectedStyles = _selectedStyles(style, family, excluded);
    final selectedStyle = selectedStyles[index % selectedStyles.length];
    var rank = index ~/ selectedStyles.length;
    for (final item in _featuredByStyle[selectedStyle] ?? const []) {
      if (family != null && item.family != family) continue;
      if (rank == 0) return item.recipe;
      rank--;
    }
    return _generated(selectedStyle, rank, family, mixed: style == null);
  }

  /// Finds a saved wallpaper within 24 catalog cycles of its previous index.
  int? findNearby(
    Recipe recipe,
    int index, {
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) {
    RangeError.checkNotNegative(index, 'index');
    final selectedStyles = _selectedStyles(style, family, excluded);
    final slot = selectedStyles.indexOf(recipe.style);
    if (slot < 0) return null;
    final cycleLength = selectedStyles.length;
    final center = index ~/ cycleLength * cycleLength + slot;
    final code = recipe.toCode();
    bool matches(int candidate) =>
        recipeAt(
          candidate,
          style: style,
          family: family,
          excluded: excluded,
        ).toCode() ==
        code;
    if (matches(center)) return center;
    for (var cycle = 1; cycle <= 24; cycle++) {
      final before = center - cycle * cycleLength;
      if (before >= 0 && matches(before)) return before;
      final after = center + cycle * cycleLength;
      if (matches(after)) return after;
    }
    return null;
  }

  /// The index of [recipe] in the gallery of [style] and [family], worked out
  /// from the recipe itself, or null when it is not one of the gallery's.
  ///
  /// [findNearby] only looks 24 cycles around a past index, so it loses a
  /// position once the catalog gains styles and the cycles get longer. This
  /// goes straight to the recipe's own slot and rank, and then checks the
  /// whole code, so it never answers with a different wallpaper.
  int? indexOf(
    Recipe recipe, {
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) {
    final selectedStyles = _selectedStyles(style, family, excluded);
    final slot = selectedStyles.indexOf(recipe.style);
    if (slot < 0) return null;
    final code = recipe.toCode();
    var rank = 0;
    var found = false;
    for (final item in _featuredByStyle[recipe.style] ?? const []) {
      if (family != null && item.family != family) continue;
      if (item.recipe.toCode() == code) {
        found = true;
        break;
      }
      rank++;
    }
    if (!found) {
      final position = _positionOf(recipe.seed);
      if (family == null) {
        // The generated rank skips the positions held by featured recipes.
        final held = (_reservedPositions[recipe.style] ?? const <int>[])
            .where((reserved) => reserved < position)
            .length;
        rank += position - held;
      } else {
        // Mixed fallbacks store their block in the variant, since their
        // seed comes from the fixed reserves rather than the block itself.
        rank += style == null && recipe.variant > 0
            ? recipe.variant - 1
            : position ~/ _scanLimit;
      }
    }
    final index = rank * selectedStyles.length + slot;
    return recipeAt(
              index,
              style: style,
              family: family,
              excluded: excluded,
            ).toCode() ==
            code
        ? index
        : null;
  }

  int cycleLength({
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) => _selectedStyles(style, family, excluded).length;

  /// The styles the user does not want to see, as they are kept: the ones of
  /// [ids] that are styles of the catalog, without repeats, in alphabetical
  /// order. An exclusion that would leave no style at all is none, so there
  /// is always one active.
  static List<String> normalizeExcluded(Iterable<String> ids) {
    final known = ids.where(styles.contains).toSet().toList()..sort();
    return known.length >= styles.length
        ? const []
        : List<String>.unmodifiable(known);
  }

  /// The slots of one cycle, in the registry's order. A fixed [style] ignores
  /// [excluded] (and is the whole cycle). With none excluded this is the
  /// whole catalog, so its order and its codes are the ones of every
  /// release before the exclusions existed.
  List<String> _selectedStyles(
    String? style,
    ColorFamily? family,
    Iterable<String> excluded,
  ) {
    if (style != null) {
      if (!styles.contains(style)) throw ArgumentError.value(style, 'style');
      return [style];
    }
    final all = family == null || family == ColorFamily.terrosa
        ? styles
        : _pastelStyles;
    if (excluded.isEmpty) return all;
    final skipped = excluded is Set<String> ? excluded : excluded.toSet();
    List<String> keep(List<String> from) =>
        from.where((id) => !skipped.contains(id)).toList();
    final kept = keep(all);
    if (kept.isNotEmpty) return kept;
    // Only styles that pastel colors skip are left: they take part anyway,
    // as in a fixed style. Never an empty cycle.
    final rest = keep(styles);
    return rest.isEmpty ? all : rest;
  }

  Recipe _generated(
    String style,
    int rank,
    ColorFamily? family, {
    required bool mixed,
  }) {
    final paletteFamily = family == ColorFamily.terrosa
        ? PaletteFamily.terrosa
        : PaletteFamily.pastel;
    if (family == null) {
      final reserved = _reservedPositions[style] ?? const [];
      var position = rank % (uint32Mask + 1 - reserved.length);
      for (final held in reserved) {
        if (held > position) break;
        position++;
      }
      return Recipe(seed: _seedAt(position), style: style);
    }

    // Each filtered index owns a disjoint block, so random access needs no
    // earlier pages. The uint32 seed space repeats after 2^24 blocks.
    final block = rank & (uint32Mask ~/ _scanLimit);
    final start = block * _scanLimit;
    final needsPastelOverride =
        paletteFamily == PaletteFamily.pastel &&
        registry.styles[style]!.defaultPaletteFamily == PaletteFamily.terrosa;
    for (var attempt = 0; attempt < _scanLimit; attempt++) {
      final seed = _seedAt(start + attempt);
      final recipe = Recipe(
        seed: seed,
        style: style,
        paletteFamily: paletteFamily,
        paletteOverride: needsPastelOverride ? paletteForSeed(seed) : null,
      );
      if (_featuredCodes.contains(recipe.toCode())) continue;
      if (colorFamilyOf(recipe) == family) return recipe;
    }
    final seed = _fallbackSeeds[family]!;
    var reserve = Recipe(
      seed: seed,
      style: style,
      paletteFamily: paletteFamily,
    );
    if (colorFamilyOf(reserve) != family) {
      // These seeds match their chips with the unmodified pastel palette.
      // Pin it when the style would select or soften different pigments.
      reserve = reserve.copyWith(paletteOverride: paletteForSeed(seed));
    }
    // A block-specific variant keeps mixed fallbacks distinct from one another
    // and from the scan results, which use variant zero.
    if (mixed) reserve = reserve.copyWith(variant: block + 1);
    if (!_featuredCodes.contains(reserve.toCode())) return reserve;

    // Grain leaves the composition and family intact. There are more distinct
    // settings to try here than there are featured codes.
    for (var attempt = 0; ; attempt++) {
      final recipe = reserve.copyWith(
        grain: attempt / (_featuredCodes.length + 1),
      );
      if (!_featuredCodes.contains(recipe.toCode())) return recipe;
    }
  }

  List<Recipe> page(
    int start,
    int length, {
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) {
    RangeError.checkNotNegative(start, 'start');
    return List.generate(
      length,
      (offset) => recipeAt(
        start + offset,
        style: style,
        family: family,
        excluded: excluded,
      ),
      growable: false,
    );
  }

  Recipe surprise({String style = 'malla'}) {
    if (!styles.contains(style)) throw ArgumentError.value(style, 'style');
    return Recipe(seed: Random.secure().nextInt(uint32Mask + 1), style: style);
  }

  /// Draws an index to pass to [recipeAt] with the same [style] and [family].
  /// Each eligible style has the same chance in the mixed gallery.
  int randomIndex(
    Random rng, {
    String? style,
    ColorFamily? family,
    Iterable<String> excluded = const [],
  }) {
    final selectedStyles = _selectedStyles(style, family, excluded);
    final cycles = (uint32Mask + 1) ~/ (family == null ? 1 : _scanLimit);
    final slot = selectedStyles.length == 1
        ? 0
        : rng.nextInt(selectedStyles.length);
    return rng.nextInt(cycles) * selectedStyles.length + slot;
  }
}

// Known seeds used only if a filtered block has no matching recipe.
const _fallbackSeeds = {
  ColorFamily.lilac: 32,
  ColorFamily.neutral: 27,
  ColorFamily.aqua: 38,
  ColorFamily.pink: 39,
  ColorFamily.peach: 25,
  ColorFamily.mint: 31,
  ColorFamily.sand: 35,
  ColorFamily.terrosa: 0,
};
