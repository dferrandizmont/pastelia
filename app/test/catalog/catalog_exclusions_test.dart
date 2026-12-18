import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/engine/recipe.dart';

void main() {
  final all = Catalog.styles;
  // Terrazo, Prisma and Cantos close each cycle of the mixed gallery.
  const skipped = ['terrazo', 'prisma'];
  final kept = all.where((id) => !skipped.contains(id)).toList();
  final catalog = Catalog();

  group('without exclusions nothing changes', () {
    test('the mixed gallery keeps the registry order and its codes', () {
      for (var i = 0; i < all.length * 4; i++) {
        final plain = catalog.recipeAt(i);
        expect(plain.style, all[i % all.length]);
        expect(
          catalog.recipeAt(i, excluded: const []).toCode(),
          plain.toCode(),
        );
        expect(
          catalog.recipeAt(i, excluded: const <String>{}).toCode(),
          plain.toCode(),
        );
      }
      expect(catalog.cycleLength(), all.length);
    });

    test('a fixed style ignores the exclusions', () {
      for (var i = 0; i < 40; i++) {
        expect(
          catalog.recipeAt(i, style: 'terrazo', excluded: skipped).toCode(),
          catalog.recipeAt(i, style: 'terrazo').toCode(),
        );
      }
      expect(catalog.cycleLength(style: 'terrazo', excluded: skipped), 1);
    });

    test('a color family keeps its codes too', () {
      for (final family in ColorFamily.values) {
        for (var i = 0; i < 24; i++) {
          expect(
            catalog.recipeAt(i, family: family, excluded: const []).toCode(),
            catalog.recipeAt(i, family: family).toCode(),
          );
        }
      }
    });
  });

  group('with exclusions', () {
    test('no recipe of an excluded style comes out', () {
      for (final family in [null, ...ColorFamily.values]) {
        for (var i = 0; i < 300; i++) {
          final recipe = catalog.recipeAt(i, family: family, excluded: skipped);
          expect(skipped, isNot(contains(recipe.style)), reason: '$family $i');
        }
      }
    });

    test('the cycle is the rest of the styles, in the registry order', () {
      expect(catalog.cycleLength(excluded: skipped), kept.length);
      for (var i = 0; i < kept.length * 3; i++) {
        expect(
          catalog.recipeAt(i, excluded: skipped).style,
          kept[i % kept.length],
        );
      }
    });

    test('each remaining style goes through its own recipes in order', () {
      for (final style in kept) {
        final slot = kept.indexOf(style);
        for (var rank = 0; rank < 6; rank++) {
          expect(
            catalog
                .recipeAt(rank * kept.length + slot, excluded: skipped)
                .toCode(),
            catalog.recipeAt(rank, style: style).toCode(),
            reason: '$style $rank',
          );
        }
      }
    });

    test('it is deterministic, whatever the order or the container', () {
      final other = Catalog();
      for (var i = 0; i < 120; i++) {
        final expected = catalog.recipeAt(i, excluded: skipped).toCode();
        expect(
          other.recipeAt(i, excluded: skipped.reversed).toCode(),
          expected,
        );
        expect(
          other.recipeAt(i, excluded: {...skipped, 'not-a-style'}).toCode(),
          expected,
        );
        expect(
          catalog.recipeAt(i, excluded: [...skipped, ...skipped]).toCode(),
          expected,
        );
      }
    });

    test('a page is the same recipes as one by one', () {
      final page = catalog.page(7, 20, excluded: skipped);
      expect(page, hasLength(20));
      for (var i = 0; i < page.length; i++) {
        expect(
          page[i].toCode(),
          catalog.recipeAt(7 + i, excluded: skipped).toCode(),
        );
      }
    });

    test('indexOf and findNearby find a recipe at its own place', () {
      for (final family in [null, ColorFamily.mint]) {
        for (final i in [0, 1, 5, 17, 60, 211]) {
          final recipe = catalog.recipeAt(i, family: family, excluded: skipped);
          expect(
            catalog.indexOf(recipe, family: family, excluded: skipped),
            i,
            reason: '$family $i',
          );
          expect(
            catalog.findNearby(
              recipe,
              i + 2 * kept.length,
              family: family,
              excluded: skipped,
            ),
            i,
          );
        }
      }
    });

    test('a recipe of an excluded style has no place in the gallery', () {
      final recipe = Recipe(seed: 4, style: 'terrazo');
      expect(catalog.indexOf(recipe, excluded: skipped), isNull);
      expect(catalog.findNearby(recipe, 10, excluded: skipped), isNull);
      expect(catalog.indexOf(recipe), isNotNull);
    });

    test('Surprise me draws only from the styles left', () {
      final rng = Random(7);
      final seen = <String>{};
      for (var i = 0; i < 400; i++) {
        final index = catalog.randomIndex(rng, excluded: skipped);
        seen.add(catalog.recipeAt(index, excluded: skipped).style);
      }
      expect(seen, kept.toSet());
    });

    test('the pastel colors skip terrosa styles, and one left still works', () {
      final onlyEarthy = all.where((id) => id != 'terrazo').toList();
      for (var i = 0; i < 30; i++) {
        final recipe = catalog.recipeAt(
          i,
          family: ColorFamily.mint,
          excluded: onlyEarthy,
        );
        expect(recipe.style, 'terrazo');
      }
    });
  });

  group('normalizeExcluded', () {
    test('keeps known styles once, sorted', () {
      expect(Catalog.normalizeExcluded(['terrazo', 'x', 'prisma', 'terrazo']), [
        'prisma',
        'terrazo',
      ]);
      expect(Catalog.normalizeExcluded(const []), isEmpty);
    });

    test('never leaves no style at all', () {
      expect(Catalog.normalizeExcluded(all), isEmpty);
      expect(Catalog.normalizeExcluded(all.skip(1)), hasLength(all.length - 1));
    });

    test('the catalog never builds an empty cycle either', () {
      expect(catalog.cycleLength(excluded: all), all.length);
      expect(
        catalog.recipeAt(3, excluded: all).toCode(),
        catalog.recipeAt(3).toCode(),
      );
    });
  });
}
