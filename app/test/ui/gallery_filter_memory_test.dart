import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Recipe _shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

double _stripOffset(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.offset;

Future<void> _openFilter(WidgetTester tester, String current) async {
  await tester.tap(find.widgetWithText(PButton, current));
  await tester.pumpAndSettle();
}

/// Chooses a style in the filter sheet, which stays open.
Future<void> _chooseStyle(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
}

/// A restart of the app on the same stores.
Future<void> _restart(WidgetTester tester, Harness harness) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(tester, harness);
}

void main() {
  setUpAll(loadBricolage);

  testWidgets('each filter comes back to the place it was left', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    await pumpApp(tester, harness);

    // «Todos» at the third wallpaper.
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    expect(_shown(tester).toCode(), catalog.recipeAt(2).toCode());
    expect(_stripOffset(tester), 100);

    // Mesh starts at its first one, and is left at the fourth.
    await _openFilter(tester, 'All');
    await _chooseStyle(tester, 'Mesh');
    await _done(tester);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(0, style: 'malla').toCode(),
    );
    expect(_stripOffset(tester), 0);
    await tester.tap(find.byType(ThumbnailTile).at(3));
    await tester.pumpAndSettle();
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(3, style: 'malla').toCode(),
    );

    // Back to all of them: the third one again, not the first.
    await _openFilter(tester, 'Mesh');
    await _chooseStyle(tester, 'All styles');
    await _done(tester);
    expect(_shown(tester).toCode(), catalog.recipeAt(2).toCode());
    expect(_stripOffset(tester), 100);

    // And Mesh at the fourth.
    await _openFilter(tester, 'All');
    await _chooseStyle(tester, 'Mesh');
    await _done(tester);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(3, style: 'malla').toCode(),
    );
    expect(_stripOffset(tester), 150);
  });

  testWidgets('the style and the color are one filter together', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    await pumpApp(tester, harness);

    await _openFilter(tester, 'All');
    await _chooseStyle(tester, 'Mesh');
    await tester.tap(find.text('Pink'));
    await tester.pumpAndSettle();
    await _done(tester);
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    final place = catalog.recipeAt(2, style: 'malla', family: ColorFamily.pink);
    expect(_shown(tester).toCode(), place.toCode());

    // Mesh in every color has its own place: the start.
    await _openFilter(tester, 'Mesh · Pink');
    await tester.tap(find.text('All colors'));
    await tester.pumpAndSettle();
    await _done(tester);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(0, style: 'malla').toCode(),
    );
    await _openFilter(tester, 'Mesh');
    await tester.tap(find.text('Pink'));
    await tester.pumpAndSettle();
    await _done(tester);
    expect(_shown(tester).toCode(), place.toCode());
    expect(_stripOffset(tester), 100);
  });

  testWidgets('the places survive closing the app', (tester) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    final store = harness.services.settings;
    await pumpApp(tester, harness);
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    await _openFilter(tester, 'All');
    await _chooseStyle(tester, 'Mesh');
    await _done(tester);
    await tester.tap(find.byType(ThumbnailTile).at(3));
    await tester.pumpAndSettle();
    await settleIo(
      tester,
      until: () => store.value.galleryFilterPositions.length == 2,
    );
    expect(store.value.galleryPosition.index, 3);
    expect(store.value.galleryPosition.style, 'malla');
    expect(store.value.galleryFilterPositions.map((p) => (p.style, p.index)), [
      (null, 2),
      ('malla', 3),
    ]);

    await _restart(tester, harness);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(3, style: 'malla').toCode(),
    );
    expect(_stripOffset(tester), 150);
    await _openFilter(tester, 'Mesh');
    await _chooseStyle(tester, 'All styles');
    await _done(tester);
    expect(_shown(tester).toCode(), catalog.recipeAt(2).toCode());
    expect(_stripOffset(tester), 100);
  });

  testWidgets('a place saved by 1.3.0 is not lost when changing filter', (
    tester,
  ) async {
    usePhone(tester);
    // What 1.3.0 left: one position, and no list of the others.
    final seda = Catalog().recipeAt(5, style: 'seda');
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 5,
          style: 'seda',
          family: null,
          code: seda.toCode(),
          excluded: '',
        ),
      ),
    );
    final catalog = harness.services.catalog;
    final store = harness.services.settings;
    expect(store.value.galleryFilterPositions, isEmpty);
    await pumpApp(tester, harness);
    expect(_shown(tester).toCode(), seda.toCode());
    expect(_stripOffset(tester), 250);

    await _openFilter(tester, 'Silk');
    await _chooseStyle(tester, 'All styles');
    await _done(tester);
    expect(_shown(tester).toCode(), catalog.recipeAt(0).toCode());
    await settleIo(
      tester,
      until: () => store.value.galleryFilterPositions.isNotEmpty,
    );
    // The place of Silk went into the list before the last place changed.
    expect(store.value.galleryPosition.style, isNull);
    expect(store.value.positionFor('seda', null)?.index, 5);
    expect(store.value.positionFor('seda', null)?.code, seda.toCode());

    // After closing the app too.
    await _restart(tester, harness);
    expect(_shown(tester).toCode(), catalog.recipeAt(0).toCode());
    await _openFilter(tester, 'All');
    await _chooseStyle(tester, 'Silk');
    await _done(tester);
    expect(_shown(tester).toCode(), seda.toCode());
    expect(_stripOffset(tester), 250);
  });

  testWidgets('a 1.3.0 file reads and writes once, as before', (tester) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 4,
          style: null,
          family: ColorFamily.mint,
          code: null,
          excluded: '',
        ),
      ),
    );
    final store = harness.services.settings;
    await pumpApp(tester, harness);
    final restored = harness.services.catalog.recipeAt(
      4,
      family: ColorFamily.mint,
    );
    expect(_shown(tester).toCode(), restored.toCode());
    await settleIo(
      tester,
      until: () => store.value.galleryPosition.code != null,
    );
    expect(store.value.galleryPosition.code, restored.toCode());
    expect(store.value.positionFor(null, ColorFamily.mint)?.index, 4);
  });

  testWidgets('Back to the start goes to the first wallpaper of the filter', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    final store = harness.services.settings;
    await pumpApp(tester, harness);
    await _openFilter(tester, 'All');
    // At the start it has nothing to do, and keeps its place.
    final start = find.widgetWithText(PButton, 'Back to the start');
    expect(start, findsOneWidget);
    expect(tester.widget<PButton>(start).onPressed, isNull);
    await _chooseStyle(tester, 'Mesh');
    await _done(tester);

    await tester.tap(find.byType(ThumbnailTile).at(3));
    await tester.pumpAndSettle();
    await settleIo(tester, until: () => store.value.galleryPosition.index == 3);
    await _openFilter(tester, 'Mesh');
    expect(tester.widget<PButton>(start).onPressed, isNotNull);
    expect(tester.getSize(start).height, greaterThanOrEqualTo(48));
    // The sheet keeps its size whichever filter is chosen.
    final before = tester.getTopLeft(find.text('Done'));
    await _chooseStyle(tester, 'All styles');
    expect(tester.getTopLeft(find.text('Done')), before);
    await _chooseStyle(tester, 'Mesh');

    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsNothing);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(0, style: 'malla').toCode(),
    );
    expect(_stripOffset(tester), 0);
    // The writes of the filters chosen before it land first, in order.
    await settleIo(
      tester,
      until: () =>
          store.value.galleryPosition.style == 'malla' &&
          store.value.galleryPosition.index == 0,
    );
    expect(store.value.galleryPosition.style, 'malla');
    expect(store.value.galleryPosition.index, 0);
    // A filter at its start is not remembered: it opens there.
    expect(
      store.value.galleryFilterPositions.where((p) => p.style == 'malla'),
      isEmpty,
    );
    await _openFilter(tester, 'Mesh');
    expect(tester.widget<PButton>(start).onPressed, isNull);
  });

  testWidgets('Back to the start fits and is named at 200% in Spanish', (
    tester,
  ) async {
    usePhone(tester, textScale: 2);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(language: AppLanguage.es),
    );
    await pumpApp(tester, harness);
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Filtro')).first);
    await tester.pumpAndSettle();
    final start = find.widgetWithText(PButton, 'Volver al principio');
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    expect(tester.getSize(start).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(_stripOffset(tester), 0);
  });

  // R1: the catalog grows, every cycle gets longer, and what was saved at
  // index 2400 is somewhere else. The code of the wallpaper says where.
  for (final (family, rank) in [
    (null, 200),
    (null, 1000),
    (ColorFamily.pink, 200),
    (ColorFamily.pink, 1000),
  ]) {
    testWidgets('a position saved with fewer styles still opens its wallpaper '
        '(${family?.name ?? 'all colors'}, rank $rank)', (tester) async {
      usePhone(tester);
      final catalog = Catalog();
      final now = [
        for (final style in registry.styles.values)
          if (style.available &&
              (family == null ||
                  style.defaultPaletteFamily != PaletteFamily.terrosa))
            style.id,
      ];
      // As if the last two styles came after the position was saved.
      final before = now.length - 2;
      const slot = 3;
      final recipe = catalog.recipeAt(
        rank * now.length + now.indexOf(now[slot]),
        family: family,
      );
      final oldIndex = rank * before + slot;
      expect(
        catalog.findNearby(recipe, oldIndex, family: family),
        rank == 1000 ? isNull : anything,
      );
      final harness = await openHarness(
        tester,
        settings: (s) => s.copyWith(
          galleryPosition: (
            index: oldIndex,
            style: null,
            family: family,
            code: recipe.toCode(),
            excluded: '',
          ),
        ),
      );
      await pumpApp(tester, harness);
      expect(find.byType(GalleryScreen), findsOneWidget);
      expect(_shown(tester).toCode(), recipe.toCode());
      final index = catalog.indexOf(recipe, family: family)!;
      expect(_stripOffset(tester), index * 50);
      expect(index, isNot(oldIndex));
    });
  }

  testWidgets('a position that no longer exists starts at the beginning', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 9000,
          style: null,
          family: null,
          code: Recipe(seed: 5, variant: 3).toCode(),
          excluded: '',
        ),
      ),
    );
    await pumpApp(tester, harness);
    expect(
      _shown(tester).toCode(),
      harness.services.catalog.recipeAt(0).toCode(),
    );
    expect(_stripOffset(tester), 0);
  });
}
