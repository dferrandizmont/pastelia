import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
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
      final cycleLength = catalog.cycleLength(family: family);
      final styles = catalog
          .page(0, cycleLength, family: family)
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
        catalog.page(0, cycleLength + 1, family: family).map(colorFamilyOf),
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

    final mixedIndex = featured.length * filtered.cycleLength(family: family);
    final mixedFallback = filtered.recipeAt(mixedIndex, family: family);
    expect(mixedFallback.seed, reserve.seed);
    expect(mixedFallback.variant, 1);
    expect(filtered.indexOf(mixedFallback, family: family), mixedIndex);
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
    expect(featured.map((recipe) => recipe.toCode()).toSet(), hasLength(80));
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
      'cantos',
      'prisma',
      'terrazo',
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

  test('the sand filter cycles through all 14 pastel styles', () {
    final catalog = Catalog.fromFeaturedJson(
      File('assets/featured.json').readAsStringSync(),
    );
    const family = ColorFamily.sand;
    final recipes = catalog.page(0, 15, family: family);
    // Organic uses the earthy palette by default. Sand starts the next cycle
    // with Mesh at index 14.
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
    for (final recipe in recipes.take(14)) {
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
      (null, null, 15, 1 << 32),
      ('dunas', null, 1, 1 << 32),
      (null, ColorFamily.pink, 14, 1 << 24),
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

  group('indexOf', () {
    final featured = [
      Recipe(seed: 12),
      Recipe(seed: 21, style: 'papel'),
      Recipe(seed: 30, style: 'modulo'),
      Recipe(seed: 12, style: 'seda'),
    ];
    final filters = <(String?, ColorFamily?)>[
      (null, null),
      ('seda', null),
      ('malla', null),
      (null, ColorFamily.pink),
      (null, ColorFamily.terrosa),
      ('malla', ColorFamily.lilac),
      ('organico', ColorFamily.pink),
    ];

    test('finds the place of any wallpaper of every filter', () {
      final catalog = Catalog(featured: featured);
      for (final (style, family) in filters) {
        for (final index in [0, 1, 2, 5, 11, 12, 13, 100, 2400, 12000, 12001]) {
          final recipe = catalog.recipeAt(index, style: style, family: family);
          final found = catalog.indexOf(recipe, style: style, family: family);
          expect(found, isNotNull, reason: '$style $family $index');
          expect(
            catalog.recipeAt(found!, style: style, family: family).toCode(),
            recipe.toCode(),
            reason: '$style $family $index',
          );
        }
      }
    });

    test('does not find a wallpaper that is not in that gallery', () {
      final catalog = Catalog(featured: featured);
      // A variant nobody made, a style outside the filter, and a recipe that
      // belongs to another family.
      expect(
        catalog.indexOf(Recipe(seed: 5, variant: 3), style: 'malla'),
        isNull,
      );
      expect(catalog.indexOf(Recipe(seed: 5), style: 'seda'), isNull);
      expect(
        catalog.indexOf(Recipe(seed: 7), family: ColorFamily.terrosa),
        isNull,
      );
    });

    // R1: more styles make every cycle longer, so a saved index lands far from
    // where its wallpaper is now. findNearby only looks 24 cycles around.
    for (final (family, label) in [
      (null, 'the mixed gallery'),
      (ColorFamily.pink, 'a pastel filter'),
    ]) {
      test(
        'finds a saved position again after styles were added to $label',
        () {
          final catalog = Catalog(featured: featured);
          final now = [
            for (final style in registry.styles.values)
              if (style.available &&
                  (family == null ||
                      style.defaultPaletteFamily != PaletteFamily.terrosa))
                style.id,
          ];
          // Cantos, Prisma and Terrazo were added after these positions.
          final before = now.take(family == null ? 12 : 11).toList();
          for (final rank in [200, 1000]) {
            for (final slot in [0, 3, before.length - 1]) {
              final newIndex = rank * now.length + now.indexOf(before[slot]);
              final recipe = catalog.recipeAt(newIndex, family: family);
              final oldIndex = rank * before.length + slot;
              if (rank == 1000) {
                expect(
                  catalog.findNearby(recipe, oldIndex, family: family),
                  isNull,
                  reason: 'the 24 cycles around are not enough',
                );
              }
              expect(
                catalog.indexOf(recipe, family: family),
                newIndex,
                reason: '$label rank $rank slot $slot',
              );
            }
          }
        },
      );
    }
  });

  test('fixed-style gallery codes and order match 1.3.0', () {
    final catalog = Catalog.fromFeaturedJson(
      File('assets/featured.json').readAsStringSync(),
    );
    // SHA-256 of the newline-separated codes from the v1.3.0 catalog.
    const expected = {
      'malla':
          '4fef4ca5e2d39d15a5e44d95539e6c1ce32322c29cdfad28cb08df93a7680261',
      'papel':
          'db2b77fc869af1f94c02929ceb74aade0ada277d10b6d96f91ca519abfd6d2bf',
      'modulo':
          '48197102438ad91e71cd78fbef0140c63c9cc9417048ef932ddf7e4b0c8cea4c',
      'relieve':
          '9f6cae61861fe541ecd5ea2926a2336680e04faaaac36f01215936e7b7809a4b',
      'vidrio':
          'f4296f0f743320146ac16f7dfa8585824dec6683bd1aa16f80ede5e235e7b94c',
      'tinta':
          '25a3257438e612ef0644dd4bee87fd63ef0c284d411240fa12fd1833a5d72619',
      'seda':
          'e98327f8fec6f13bc3cfdaeac8369f175ddb2d9881bbb3a6006db62d9c5127f5',
      'capas':
          'a1c369d36fa0e6cc9151dc4ec33982e4709fa9fc5863fe35fe8b07ea02210a11',
      'dunas':
          '2a1d1d913468e9dc546f02b45d760e74926f2579810b344e6e878c9c31fb5f20',
      'composicion':
          '65c5545daa552ea5927f2b67e2fe1c424a58a75d96bf233c5c52053b2c48f5d3',
      'bloques':
          'e4edf24133dca5d64711cc9ade5f8081dacd257cc7791047858080dbde414f60',
      'organico':
          'f4ef587eda938b2f20916bf9c56c53179db4b53219ab55cf808c97d83eb2b1c0',
    };
    for (final MapEntry(key: style, value: digest) in expected.entries) {
      final codes = [
        for (final family in [null, ...ColorFamily.values])
          for (final index in [
            ...List.generate(26, (index) => index),
            2400,
            12000,
            987654,
          ])
            catalog.recipeAt(index, style: style, family: family).toCode(),
      ];
      expect(
        sha256.convert(utf8.encode(codes.join('\n'))).toString(),
        digest,
        reason: style,
      );
    }
  });
}
