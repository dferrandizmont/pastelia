import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/screens/settings_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import '../support/index_random.dart';
import 'harness.dart';

Recipe shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

void main() {
  setUpAll(loadBricolage);
  final mixedFeatured = [
    Recipe(seed: 12),
    Recipe(seed: 21, style: 'papel'),
    Recipe(seed: 30, style: 'modulo'),
  ];

  testWidgets('the gallery is the wallpaper full screen with a strip below', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);

    expect(find.text('Pastelia'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Surprise me'), findsOneWidget);
    expect(find.text('All'), findsOneWidget); // The filter, closed.
    expect(shown(tester).seed, 12);
    expect(find.text('Mesh'), findsOneWidget);

    // The strip holds real thumbnails, 42 px wide and taller when chosen.
    final tiles = find.byType(ThumbnailTile);
    expect(tiles, findsWidgets);
    expect(tester.widget<ThumbnailTile>(tiles.first).recipe.seed, 12);
    expect(tester.widget<ThumbnailTile>(tiles.at(1)).recipe.seed, 21);
    // The mixed gallery shows one wallpaper of every style from the start.
    expect(tester.widget<ThumbnailTile>(tiles.at(0)).recipe.style, 'malla');
    expect(tester.widget<ThumbnailTile>(tiles.at(1)).recipe.style, 'papel');
    expect(tester.widget<ThumbnailTile>(tiles.at(2)).recipe.style, 'modulo');
    expect(tester.getSize(tiles.first).width, 42);
    expect(tester.getSize(tiles.first).height, 88);
    expect(tester.getSize(tiles.at(1)).height, 88);
    expect(find.byType(RawImage), findsWidgets);

    // Every thumbnail is asked at 88 px high, times the pixel ratio.
    expect(harness.renders, isNotEmpty);
    expect(harness.renders.first.height, 88 * 3);
    // And only the ones near the screen, not the whole catalog.
    expect(harness.renders.length, lessThan(20));
  });

  testWidgets('tapping a thumbnail changes the wallpaper behind', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    await tester.tap(find.byType(ThumbnailTile).at(1));
    await tester.pumpAndSettle();
    expect(shown(tester).seed, 21);
    expect(find.textContaining('Seed 21'), findsOneWidget);
  });

  testWidgets('a horizontal swipe on the wallpaper moves to the next one', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    await tester.fling(find.byType(WallpaperView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(shown(tester).seed, 21);
    await tester.fling(find.byType(WallpaperView), const Offset(300, 0), 1500);
    await tester.pumpAndSettle();
    expect(shown(tester).seed, 12);
  });

  testWidgets('Open leads to the detail of the wallpaper shown', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, featured: [Recipe(seed: 12)]);
    await pumpApp(tester, harness);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(DetailScreen), findsOneWidget);
    expect(find.text('Seed 12'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').first);
    await tester.pumpAndSettle();
    expect(find.byType(DetailScreen), findsNothing);
  });

  testWidgets('the filter sheet filters by color family', (tester) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Filter'), findsOneWidget);
    for (final family in ['All colors', 'Lilac', 'Pink', 'Mint', 'Peach']) {
      expect(find.text(family), findsOneWidget);
    }
    await tester.tap(find.text('Lilac'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Lilac'), findsOneWidget); // The button's label now.
    var tiles = tester.widgetList<ThumbnailTile>(find.byType(ThumbnailTile));
    expect(tiles, isNotEmpty);
    for (final tile in tiles) {
      expect(colorFamilyOf(tile.recipe), ColorFamily.lilac);
    }
    expect(colorFamilyOf(shown(tester)), ColorFamily.lilac);

    // The new family, Earthy, is there too.
    await tester.tap(find.text('Lilac'));
    await tester.pumpAndSettle();
    final earthy = find.text('Earthy');
    await tester.ensureVisible(earthy);
    await tester.pumpAndSettle();
    await tester.tap(earthy);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    tiles = tester.widgetList<ThumbnailTile>(find.byType(ThumbnailTile));
    expect(tiles, isNotEmpty);
    for (final tile in tiles) {
      expect(colorFamilyOf(tile.recipe), ColorFamily.terrosa);
    }
  });

  testWidgets('the filter lists the 15 styles and none is marked as soon', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Mesh'), findsWidgets);
    for (final style in [
      'Cutout',
      'Module',
      'Relief',
      'Frosted',
      'Ink',
      'Silk',
      'Layers',
      'Dunes',
      'Composition',
      'Blocks',
      'Organic',
      'Pebbles',
      'Prism',
      'Terrazzo',
    ]) {
      expect(find.text(style), findsOneWidget, reason: style);
    }
    expect(find.text('Soon'), findsNothing);
  });

  testWidgets('names follow the language', (tester) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(language: AppLanguage.es),
    );
    await pumpApp(tester, harness);
    expect(find.text('Malla'), findsOneWidget);
    expect(find.text('Mesh'), findsNothing);
    expect(find.text('Abrir'), findsOneWidget);
    expect(find.text('Sorpréndeme'), findsOneWidget);
    await tester.tap(find.text('Todos'));
    await tester.pumpAndSettle();
    for (final style in [
      'Recorte',
      'Módulo',
      'Esmerilado',
      'Orgánico',
      'Cantos',
      'Prisma',
      'Terrazo',
    ]) {
      expect(find.text(style), findsOneWidget);
    }
  });

  testWidgets('at 1.3x text the controls stay inside 390 px', (tester) async {
    usePhone(tester, textScale: 1.3);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    for (final label in ['Open', 'Surprise me', 'Pastelia']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.left, greaterThanOrEqualTo(0), reason: label);
      expect(rect.right, lessThanOrEqualTo(390), reason: label);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('buttons are at least 44 px tall', (tester) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final semantics = tester.ensureSemantics();
    for (final label in ['Favorites', 'Settings']) {
      final size = tester.getSize(find.bySemanticsLabel(label));
      expect(size.width, greaterThanOrEqualTo(44), reason: label);
      expect(size.height, greaterThanOrEqualTo(44), reason: label);
    }
    for (final label in ['Open', 'Surprise me']) {
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text(label),
                    matching: find.byType(ConstrainedBox),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(44),
        reason: label,
      );
    }
    semantics.dispose();
  });

  testWidgets(
    'unfiltered surprise chooses the style independently of the seed',
    (tester) async {
      usePhone(tester);
      final harness = await openHarness(tester);
      final slot = Catalog.styles.indexOf('dunas');
      final random = IndexRandom(
        (bound) => bound == Catalog.styles.length ? slot : 0,
      );
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: GalleryScreen(random: random),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Surprise me'));
      await tester.pumpAndSettle();
      final recipe = tester
          .widget<DetailScreen>(find.byType(DetailScreen))
          .recipe;
      expect(recipe.toCode(), harness.services.catalog.recipeAt(slot).toCode());
      expect(recipe.style, 'dunas');
      expect(recipe.seed % Catalog.styles.length, isNot(slot));
      expect(colorFamilyOf(recipe), isNot(ColorFamily.terrosa));
    },
  );

  testWidgets('surprise uses both the style and the color filter', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 0,
          style: 'organico',
          family: ColorFamily.pink,
          code: null,
          excluded: '',
        ),
      ),
    );
    await pumpApp(tester, harness);
    expect(find.text('Organic · Pink'), findsOneWidget);
    await tester.tap(find.text('Surprise me'));
    await tester.pumpAndSettle();
    final recipe = tester
        .widget<DetailScreen>(find.byType(DetailScreen))
        .recipe;
    expect(recipe.style, 'organico');
    expect(colorFamilyOf(recipe), ColorFamily.pink);
    expect(recipe.paletteOverride, isNotNull);

    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Another version'));
    await tester.pumpAndSettle();
    final next = shown(tester);
    expect(next.variant, recipe.variant + 1);
    expect(next.toCode(), isNot(recipe.anotherVersion(next.variant)!.toCode()));
    expect(colorFamilyOf(next), isNot(ColorFamily.terrosa));
    semantics.dispose();
  });

  testWidgets('gallery reopens at the saved index and filters', (tester) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mesh').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pink'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(WallpaperView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    final recipe = shown(tester);
    final position = (
      index: 1,
      style: 'malla',
      family: ColorFamily.pink,
      code: recipe.toCode(),
      excluded: '',
    );
    final store = harness.services.settings;
    await settleIo(
      tester,
      until: () => store.value.galleryPosition == position,
    );
    expect(store.value.galleryPosition, position);
    expect(
      recipe.toCode(),
      harness.services.catalog
          .recipeAt(
            position.index,
            style: position.style,
            family: position.family,
          )
          .toCode(),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, harness);
    expect(find.byType(GalleryScreen), findsOneWidget);
    expect(find.text('Mesh · Pink'), findsOneWidget);
    expect(shown(tester).toCode(), recipe.toCode());
    expect(
      tester.widget<ListView>(find.byType(ListView)).controller!.offset,
      50,
    );
  });

  testWidgets('gallery finds a saved recipe after the catalog is reordered', (
    tester,
  ) async {
    usePhone(tester);
    final saved = Recipe(seed: 41);
    final first = Recipe(seed: 42);
    final harness = await openHarness(
      tester,
      featured: [first, saved],
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 0,
          style: 'malla',
          family: null,
          code: saved.toCode(),
          excluded: '',
        ),
      ),
    );
    await pumpApp(tester, harness);
    expect(shown(tester).toCode(), saved.toCode());
    expect(
      tester.widget<ListView>(find.byType(ListView)).controller!.offset,
      50,
    );
  });

  testWidgets('gallery saves the restored index-only position once', (
    tester,
  ) async {
    usePhone(tester);
    const legacy = (
      index: 1,
      style: 'malla',
      family: ColorFamily.pink,
      code: null,
      excluded: '',
    );
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(galleryPosition: legacy),
    );
    final store = harness.services.settings;
    var writes = 0;
    store.addListener(() => writes++);

    await pumpApp(tester, harness);
    final restored = harness.services.catalog.recipeAt(
      legacy.index,
      style: legacy.style,
      family: legacy.family,
    );
    expect(shown(tester).toCode(), restored.toCode());
    final migrated = (
      index: legacy.index,
      style: legacy.style,
      family: legacy.family,
      code: restored.toCode(),
      excluded: '',
    );
    await settleIo(
      tester,
      until: () => store.value.galleryPosition == migrated,
    );
    expect(store.value.galleryPosition, migrated);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, harness);
    await settleIo(tester);
    expect(shown(tester).toCode(), restored.toCode());
    expect(writes, 1);
  });

  testWidgets('restores a 1.3.0 settings file after catalog expansion', (
    tester,
  ) async {
    usePhone(tester);
    final codes = jsonDecode(
      File('assets/featured.json').readAsStringSync(),
    ) as List<dynamic>;
    final harness = await openHarness(
      tester,
      featured: codes.cast<String>().map(Recipe.fromCode),
      initialSettingsJson: File('test/fixtures/settings_v1_3_0.json')
          .readAsStringSync(),
    );
    final store = harness.services.settings;
    final saved = store.value.galleryPosition;
    expect(saved.index, 2400);
    expect(saved.family, ColorFamily.pink);
    expect(saved.code, 'mo1-30247df8-d');
    await pumpApp(tester, harness);
    expect(shown(tester).toCode(), saved.code);
    const migratedIndex = 3054; // Round 218, slot 2 of 14 pastel styles.
    expect(
      tester.widget<ListView>(find.byType(ListView)).controller!.offset,
      50 * migratedIndex,
    );
  });

  for (final (label, index) in [
    ('missing recipe', 1),
    ('extreme index', 1 << 60),
  ]) {
    testWidgets('gallery starts at zero for a saved $label', (tester) async {
      usePhone(tester);
      final harness = await openHarness(
        tester,
        featured: mixedFeatured,
        settings: (s) => s.copyWith(
          galleryPosition: (
            index: index,
            style: 'malla',
            family: null,
            code: index == 1 ? Recipe(seed: 741, variant: 12).toCode() : null,
            excluded: '',
          ),
        ),
      );
      await pumpApp(tester, harness);
      expect(shown(tester).toCode(), mixedFeatured.first.toCode());
      expect(
        tester.widget<ListView>(find.byType(ListView)).controller!.offset,
        0,
      );
    });
  }

  testWidgets('favorites and settings are one tap away', (tester) async {
    usePhone(tester);
    final handle = tester.ensureSemantics();
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);

    await tester.tap(find.bySemanticsLabel('Favorites'));
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the wallpaper can be moved with screen reader actions', (
    tester,
  ) async {
    usePhone(tester);
    final handle = tester.ensureSemantics();
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    final node = tester.getSemantics(find.text('Mesh'));
    final actions = <String>[];
    var current = node;
    // The custom actions sit on the header container, a few nodes up.
    for (var i = 0; i < 4; i++) {
      final data = current.getSemanticsData();
      if (data.customSemanticsActionIds != null) {
        actions.addAll(
          data.customSemanticsActionIds!.map(
            (id) => CustomSemanticsAction.getAction(id)!.label ?? "",
          ),
        );
      }
      final parent = current.parent;
      if (parent == null) break;
      current = parent;
    }
    expect(actions, contains('Next wallpaper'));
    handle.dispose();
  });

  testWidgets('on a tablet the card keeps a phone width, centered', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final card = tester.getRect(find.byType(PCard).first);
    expect(card.width, lessThanOrEqualTo(520));
    expect(card.center.dx, closeTo(600, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the screen reader reaches every control of the gallery', (
    tester,
  ) async {
    usePhone(tester);
    final handle = tester.ensureSemantics();
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    tester.semantics.tap(find.semantics.byLabel('Favorites'));
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesScreen), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Back'));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Back'));
    await tester.pumpAndSettle();
    tester.semantics.tap(
      find.semantics.byLabel('Show wallpaper Cutout, seed 21'),
    );
    await tester.pumpAndSettle();
    expect(shown(tester).seed, 21);
    tester.semantics.tap(find.semantics.byLabel('Filter: All'));
    await tester.pumpAndSettle();
    expect(find.text('Filter'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a strip thumbnail answers on its whole 50 px cell', (
    tester,
  ) async {
    usePhone(tester);
    final handle = tester.ensureSemantics();
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    final cells = find.bySemanticsLabel(RegExp('^Show wallpaper'));
    final size = tester.getSize(cells.at(1));
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    // The picture is 42 px wide: 23 px from its center is outside it, inside
    // the cell.
    final image = tester.getCenter(find.byType(ThumbnailTile).at(1));
    await tester.tapAt(image + const Offset(23, 0));
    await tester.pumpAndSettle();
    expect(shown(tester).seed, 21);
    handle.dispose();
  });

  testWidgets('choosing a wallpaper with reduced motion jumps, no error', (
    tester,
  ) async {
    usePhone(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final harness = await openHarness(tester, featured: mixedFeatured);
    await pumpApp(tester, harness);
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(shown(tester).seed, 30);
    // And the strip moved so that it is centered.
    final strip = tester.getCenter(find.byType(ThumbnailTile).at(2));
    expect(strip.dx, closeTo(195, 2));
  });

  testWidgets(
    'a strip thumbnail can be reached with Tab and chosen with Enter',
    (tester) async {
      usePhone(tester);
      final harness = await openHarness(tester, featured: mixedFeatured);
      await pumpApp(tester, harness);
      final target = tester.widget<InkWell>(
        find
            .ancestor(
              of: find.byType(ThumbnailTile).at(1),
              matching: find.byType(InkWell),
            )
            .first,
      );
      var reached = false;
      for (var i = 0; i < 30 && !reached; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focused = FocusManager.instance.primaryFocus?.context;
        reached = identical(
          focused?.findAncestorWidgetOfExactType<InkWell>(),
          target,
        );
      }
      expect(reached, isTrue, reason: 'Tab never reached the thumbnail');
      expect(shown(tester).seed, 12);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(shown(tester).seed, 21);
    },
  );

  testWidgets(
    'scrolling far keeps the gallery recipe cache bounded without changing order',
    (tester) async {
      usePhone(tester);
      final harness = await openHarness(tester, featured: mixedFeatured);
      final cache = GalleryRecipeCache(capacity: 16);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: GalleryScreen(recipeCache: cache),
        ),
      );
      await tester.pumpAndSettle();

      final list = tester.widget<ListView>(find.byType(ListView));
      final controller = list.controller!;
      for (final targetIndex in [20, 50, 100, 160]) {
        controller.jumpTo(targetIndex * 50.0);
        await tester.pump();
        expect(cache.length, lessThanOrEqualTo(16));
      }

      // Every visible thumbnail matches the deterministic catalog recipe.
      final tiles = tester
          .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
          .toList();
      expect(tiles, isNotEmpty);
      final firstVisibleCode = tiles.first.recipe.toCode();
      final matchIndex = List.generate(200, (i) => i).firstWhere(
        (i) => harness.services.catalog.recipeAt(i).toCode() == firstVisibleCode,
      );
      for (var offset = 0; offset < tiles.length; offset++) {
        expect(
          tiles[offset].recipe.toCode(),
          harness.services.catalog.recipeAt(matchIndex + offset).toCode(),
        );
      }

      // Returning to the start still shows the exact same initial gallery.
      controller.jumpTo(0);
      await tester.pumpAndSettle();
      expect(cache.length, lessThanOrEqualTo(16));
      expect(shown(tester).toCode(), mixedFeatured.first.toCode());
      expect(
        tester.widget<ThumbnailTile>(find.byType(ThumbnailTile).first).recipe.toCode(),
        mixedFeatured.first.toCode(),
      );
    },
  );
}
