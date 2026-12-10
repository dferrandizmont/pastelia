import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;

import '../support/index_random.dart';

void main() {
  test('fixed seeds cover the gallery families', () {
    const fixtures = {
      ColorFamily.lilac: 1,
      ColorFamily.pink: 7,
      ColorFamily.peach: 12,
      ColorFamily.sand: 23,
      ColorFamily.mint: 19,
      ColorFamily.aqua: 4,
      ColorFamily.neutral: 2,
    };
    for (final entry in fixtures.entries) {
      expect(colorFamilyOf(Recipe(seed: entry.value)), entry.key);
    }
    expect(
      colorFamilyOf(
        Recipe(seed: 0, paletteOverride: const [OkLch(.85, 0, 120)]),
      ),
      ColorFamily.neutral,
    );
  });

  test('A3 seeds are classified by the pigments their generators paint', () {
    const size = (width: 270.0, height: 600.0);
    for (final (style, seed, offsets) in [
      ('organico', 1, [7]),
      ('dunas', 2, [89]),
      ('composicion', 1, [10, 13]),
    ]) {
      final recipe = Recipe(style: style, seed: seed);
      final generator = registry.styles[style]!.generator;
      final uniforms = generator.uniformsFor(recipe, size);
      final earthy = paletteForSeed(seed, family: PaletteFamily.terrosa);
      final grounds = [
        for (final i in offsets)
          OkLab(uniforms[i], uniforms[i + 1], uniforms[i + 2]).toLch(),
      ];
      // These grounds retain their hue from the seed's terrosa pigments.
      expect(
        grounds.every(
          (color) => earthy.any((tone) => (tone.h - color.h).abs() < 1e-5),
        ),
        isTrue,
        reason: style,
      );
      expect(colorFamilyOf(recipe), ColorFamily.terrosa, reason: style);

      final overridden = recipe.copyWith(
        paletteFamily: PaletteFamily.terrosa,
        paletteOverride: const [OkLch(.85, 0, 0)],
      );
      final custom = generator.uniformsFor(overridden, size);
      expect(
        offsets.any(
          (i) => custom[i] == .85 && custom[i + 1] == 0 && custom[i + 2] == 0,
        ),
        isTrue,
      );
      expect(colorFamilyOf(overridden), ColorFamily.neutral, reason: style);
    }
  });

  test(
    'pastel filters use a compatible style even after exhausting a block',
    () {
      const family = ColorFamily.lilac;
      final catalog = Catalog();
      final featured = catalog
          .page(0, 512, style: 'papel')
          .where((recipe) => colorFamilyOf(recipe) == family)
          .toList();
      expect(featured, isNotEmpty);
      final filtered = Catalog(featured: featured);
      final styles = catalog
          .page(0, 11, family: family)
          .map((recipe) => recipe.style)
          .toList();
      final papelSlot = styles.indexOf('papel');
      final fallbacks = [
        for (var round = featured.length; round < featured.length + 2; round++)
          filtered.recipeAt(round * styles.length + papelSlot, family: family),
      ];
      expect(fallbacks.map((recipe) => recipe.style), everyElement('papel'));
      expect(fallbacks.map((recipe) => recipe.seed), everyElement(32));
      expect(fallbacks.map(colorFamilyOf), everyElement(family));
      expect(fallbacks.map((recipe) => recipe.toCode()).toSet(), hasLength(2));
      expect(
        catalog.page(0, 12, family: family).map(colorFamilyOf),
        everyElement(family),
      );
      final organic = catalog.recipeAt(0, style: 'organico', family: family);
      expect(organic.style, 'organico');
      expect(colorFamilyOf(organic), family);
    },
  );

  test('a depleted filtered block uses a deterministic matching fallback', () {
    final catalog = Catalog();
    const family = ColorFamily.sand;
    final featured = catalog
        .page(0, 256, style: 'malla')
        .where((recipe) => colorFamilyOf(recipe) == family)
        .toList();
    expect(featured, isNotEmpty);
    final reserve = Recipe(seed: 35);
    expect(colorFamilyOf(reserve), family);
    featured.addAll([reserve, reserve.copyWith(grain: 0)]);
    final filtered = Catalog(featured: featured);
    expect(
      filtered
          .recipeAt(featured.length - 2, style: 'malla', family: family)
          .toCode(),
      'm1-00000023-d',
    );
    final fallback = filtered.recipeAt(
      featured.length,
      style: 'malla',
      family: family,
    );
    expect(fallback.seed, 35);
    expect(colorFamilyOf(fallback), family);
    expect(
      featured.map((recipe) => recipe.toCode()),
      isNot(contains(fallback.toCode())),
    );
  });

  test('measures the cost of each filter over 1000 generated indices', () {
    final catalog = Catalog();
    final period = BigInt.one << 32;
    final inverseStride = BigInt.from(0x1F123).modInverse(period);
    for (final family in ColorFamily.values) {
      var attempts = 0;
      var fallbacks = 0;
      for (var i = 0; i < 1000; i++) {
        final recipe = catalog.recipeAt(i, style: 'malla', family: family);
        final start = catalog.recipeAt(i * 256, style: 'malla').seed;
        final count =
            ((BigInt.from(recipe.seed - start) * inverseStride) % period)
                .toInt() +
            1;
        if (count > 256) fallbacks++;
        attempts += count.clamp(1, 256);
      }
      expect(fallbacks, 0, reason: family.name);
      debugPrint(
        '${family.name}: ${attempts / 1000} seeds per filtered recipe',
      );
    }
  });

  test('a single style keeps its featured first, with random access', () {
    final asset = File('assets/featured.json').readAsStringSync();
    final first = Catalog.fromFeaturedJson(asset);
    final second = Catalog.fromFeaturedJson(asset);
    expect(
      first.page(0, 24, style: 'malla').map((recipe) => recipe.seed),
      List.generate(24, (i) => i + 1),
    );
    for (final family in [null, ...ColorFamily.values]) {
      final page = first.page(12, 24, style: 'malla', family: family);
      expect(page.map((recipe) => recipe.toCode()), [
        for (var i = 12; i < 36; i++)
          second.recipeAt(i, style: 'malla', family: family).toCode(),
      ]);
      expect(page.map((recipe) => recipe.seed).toSet(), hasLength(page.length));
      expect(page.every((recipe) => recipe.style == 'malla'), isTrue);
      if (family != null) {
        expect(page.map(colorFamilyOf).toSet(), {family});
      }
      expect(
        first.recipeAt(987654, style: 'malla', family: family).toCode(),
        second.recipeAt(987654, style: 'malla', family: family).toCode(),
      );
    }
  });

  test('gallery indices reproduce fixed codes with and without a filter', () {
    final catalog = Catalog.fromFeaturedJson(
      File('assets/featured.json').readAsStringSync(),
    );
    const unfiltered = {
      0: 'm1-00000001-d',
      23: 'm1-00000018-d',
      24: 'm1-8ab41d49-d',
      25: 'm1-8ab60e6c-d',
      987654: 'm1-ce929ed3-d',
    };
    const sand = {
      0: 'm1-00000017-d',
      1: 'm1-8ab60e6c-d',
      24: 'm1-b76dcb61-d',
      987654: 'm1-95f719ed-d',
    };
    for (final MapEntry(key: index, value: code) in unfiltered.entries) {
      expect(catalog.recipeAt(index, style: 'malla').toCode(), code);
    }
    for (final MapEntry(key: index, value: code) in sand.entries) {
      expect(
        catalog
            .recipeAt(index, style: 'malla', family: ColorFamily.sand)
            .toCode(),
        code,
      );
    }
  });

  test('each style leads with its featured recipes in both galleries', () {
    final asset = File('assets/featured.json').readAsStringSync();
    final catalog = Catalog.fromFeaturedJson(asset);
    final featured = (jsonDecode(asset) as List)
        .cast<String>()
        .map(Recipe.fromCode)
        .toList();
    expect(featured.map((recipe) => recipe.toCode()).toSet(), hasLength(68));
    expect(Catalog.styles, [
      'malla',
      'papel',
      'modulo',
      'relieve',
      'vidrio',
      'tinta',
      'seda',
      'capas',
      'dunas',
      'composicion',
      'bloques',
      'organico',
    ]);
    final cycleLength = Catalog.styles.length;
    expect(
      catalog.page(0, cycleLength).map((recipe) => recipe.style),
      Catalog.styles,
    );
    for (final (slot, style) in Catalog.styles.indexed) {
      final codes = featured
          .where((recipe) => recipe.style == style)
          .map((recipe) => recipe.toCode())
          .toList();
      final count = style == 'malla' ? 24 : 4;
      expect(codes, hasLength(count), reason: style);
      expect(
        catalog.page(0, count, style: style).map((recipe) => recipe.toCode()),
        codes,
      );
      for (var rank = 0; rank < count; rank++) {
        expect(
          catalog.recipeAt(rank * cycleLength + slot).toCode(),
          codes[rank],
        );
      }
      final firstGenerated = catalog.recipeAt(count, style: style).toCode();
      expect(
        catalog.recipeAt(count * cycleLength + slot).toCode(),
        firstGenerated,
      );
      expect(codes, isNot(contains(firstGenerated)));
    }
  });

  test('the sand filter cycles through all 11 pastel styles', () {
    final catalog = Catalog.fromFeaturedJson(
      File('assets/featured.json').readAsStringSync(),
    );
    const family = ColorFamily.sand;
    final recipes = catalog.page(0, 12, family: family);
    // Organic uses the earthy palette by default. Sand starts the next cycle
    // with Mesh at index 11.
    expect(recipes.map((recipe) => recipe.style), [
      ...Catalog.styles.where((style) => style != 'organico'),
      'malla',
    ]);
    expect(recipes.map(colorFamilyOf), everyElement(family));
    final featured =
        (jsonDecode(File('assets/featured.json').readAsStringSync()) as List)
            .cast<String>()
            .map(Recipe.fromCode)
            .where((recipe) => colorFamilyOf(recipe) == family);
    final generated = Catalog();
    for (final recipe in recipes.take(11)) {
      final matches = featured.where((item) => item.style == recipe.style);
      final expected =
          matches.firstOrNull ??
          generated.recipeAt(0, style: recipe.style, family: family);
      expect(recipe.toCode(), expected.toCode(), reason: recipe.style);
    }
    expect(recipes.last.toCode(), 'm1-8ab60e6c-d');
  });

  test(
    'the first 600 mixed recipes have unique codes with or without sand',
    () {
      final catalog = Catalog.fromFeaturedJson(
        File('assets/featured.json').readAsStringSync(),
      );
      for (final family in [null, ColorFamily.sand]) {
        expect(
          catalog.page(0, 600, family: family).map((r) => r.toCode()).toSet(),
          hasLength(600),
          reason: family?.name ?? 'unfiltered',
        );
      }
    },
  );

  test(
    'the Terrosa filter requests an explicit palette on available styles',
    () {
      final catalog = Catalog(featured: const []);
      expect(Catalog.styles, registry.styles.keys.toList());
      expect(registry.styles.values.every((style) => style.available), isTrue);
      expect(() => catalog.recipeAt(0, style: 'nube'), throwsArgumentError);
      expect(catalog.recipeAt(0).toCode(), 'm1-8ab41d49-d');

      expect(
        catalog.page(0, Catalog.styles.length).map((recipe) => recipe.style),
        Catalog.styles,
      );
      for (final style in Catalog.styles) {
        final initial = catalog.recipeAt(0, style: style);
        final earthy = catalog.recipeAt(
          0,
          style: style,
          family: ColorFamily.terrosa,
        );
        expect(earthy.seed, initial.seed);
        expect(colorFamilyOf(earthy), ColorFamily.terrosa);
        expect(
          colorFamilyOf(Recipe.fromCode(earthy.toCode())),
          ColorFamily.terrosa,
        );
        // Orgánico starts from the earthy family on its own.
        expect(
          colorFamilyOf(initial),
          style == 'organico'
              ? ColorFamily.terrosa
              : isNot(ColorFamily.terrosa),
        );
      }
    },
  );

  test('random indices use the same style and color filters as recipeAt', () {
    final catalog = Catalog.fromFeaturedJson(
      File('assets/featured.json').readAsStringSync(),
    );
    for (final family in [null, ...ColorFamily.values]) {
      for (final style in [null, 'capas', 'organico']) {
        final rng = Random(42);
        final replay = Random(42);
        final picked = <String>{};
        final indices = <int>{};
        for (var i = 0; i < 80; i++) {
          final index = catalog.randomIndex(rng, style: style, family: family);
          expect(index, isNonNegative);
          expect(
            index,
            catalog.randomIndex(replay, style: style, family: family),
          );
          indices.add(index);
          final recipe = catalog.recipeAt(index, style: style, family: family);
          picked.add(recipe.style);
          if (family != null) expect(colorFamilyOf(recipe), family);
        }
        expect(indices.length, greaterThan(1));
        expect(
          picked,
          style != null
              ? {style}
              : {
                  for (final id in Catalog.styles)
                    if (family == null ||
                        family == ColorFamily.terrosa ||
                        id != 'organico')
                      id,
                },
        );
      }
    }
    expect(
      () => catalog.randomIndex(Random(42), style: 'nube'),
      throwsArgumentError,
    );
  });

  test('index draws reach both ends of the filtered and unfiltered ranges', () {
    final catalog = Catalog();
    for (final (style, family, slots, cycles) in [
      (null, null, 12, 1 << 32),
      ('dunas', null, 1, 1 << 32),
      (null, ColorFamily.pink, 11, 1 << 24),
      ('organico', ColorFamily.pink, 1, 1 << 24),
    ]) {
      for (final upper in [false, true]) {
        final bounds = <int>[];
        final rng = IndexRandom((bound) {
          bounds.add(bound);
          return upper ? bound - 1 : 0;
        });
        final index = catalog.randomIndex(rng, style: style, family: family);
        expect(bounds, [if (slots > 1) slots, cycles]);
        expect(index, upper ? slots * cycles - 1 : 0);
        final recipe = catalog.recipeAt(index, style: style, family: family);
        if (style != null) expect(recipe.style, style);
        if (family != null) expect(colorFamilyOf(recipe), family);
      }
    }
  });

  test('surprise produces a valid malla recipe', () {
    expect(Recipe.fromCode(Catalog().surprise().toCode()).style, 'malla');
  });
}
