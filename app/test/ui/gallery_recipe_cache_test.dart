import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';

void main() {
  test('GalleryRecipeCache enforces capacity with LRU eviction', () {
    final cache = GalleryRecipeCache(capacity: 3);
    var calls = 0;
    Recipe create(int index) {
      calls++;
      return Recipe(seed: index + 1);
    }

    final r0 = cache.getOrPut(0, () => create(0));
    final r1 = cache.getOrPut(1, () => create(1));
    final r2 = cache.getOrPut(2, () => create(2));
    expect(cache.length, 3);
    expect(calls, 3);

    // Hit on 0 returns the cached instance and promotes it to most recent.
    expect(cache.getOrPut(0, () => create(0)), same(r0));
    expect(calls, 3);

    // Inserting 3 evicts 1 (the least recently used entry), keeping 2, 0, 3.
    final r3 = cache.getOrPut(3, () => create(3));
    expect(cache.length, 3);
    expect(cache.containsKey(1), isFalse);
    expect(cache.containsKey(0), isTrue);
    expect(cache.containsKey(2), isTrue);
    expect(cache.containsKey(3), isTrue);
    expect(cache.keys.toList(), [2, 0, 3]);
    expect(cache.getOrPut(2, () => create(2)), same(r2));
    expect(cache.getOrPut(3, () => create(3)), same(r3));
    expect(calls, 4);

    // Re-requesting evicted index 1 recomputes an equivalent recipe.
    final r1Again = cache.getOrPut(1, () => create(1));
    expect(r1Again.toCode(), r1.toCode());
    expect(calls, 5);
    expect(cache.length, 3);
    expect(cache.containsKey(0), isFalse);
  });

  test('GalleryRecipeCache preserves catalog order and clears on reset', () {
    final catalog = Catalog();
    final cache = GalleryRecipeCache(capacity: 8);
    final codes = <String>[];
    for (var i = 0; i < 60; i++) {
      final recipe = cache.getOrPut(i, () => catalog.recipeAt(i));
      codes.add(recipe.toCode());
      expect(cache.length, lessThanOrEqualTo(8));
    }

    // Re-reading earlier indices after eviction yields identical recipes.
    for (var i = 0; i < 60; i++) {
      expect(
        cache.getOrPut(i, () => catalog.recipeAt(i)).toCode(),
        codes[i],
      );
      expect(cache.length, lessThanOrEqualTo(8));
    }

    cache.clear();
    expect(cache.length, 0);
  });

  test('GalleryRecipeCache rejects non-positive capacity', () {
    expect(() => GalleryRecipeCache(capacity: 0), throwsRangeError);
    expect(() => GalleryRecipeCache(capacity: -1), throwsRangeError);
  });
}
