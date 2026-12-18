import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import '../support/index_random.dart';
import 'harness.dart';

Recipe _shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

double _stripOffset(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.offset;

Future<void> _openFilter(WidgetTester tester, String current) async {
  await tester.tap(find.widgetWithText(PButton, current));
  await tester.pumpAndSettle();
}

Future<void> _openStyles(WidgetTester tester, {String? label}) async {
  await tester.tap(
    find.widgetWithText(PButton, label ?? "Styles I don't want to see"),
  );
  await tester.pumpAndSettle();
}

Finder _row(String label) => find.widgetWithText(PCheckChip, label);

Future<void> _toggle(WidgetTester tester, String label) async {
  final row = _row(label);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(PButton, 'Done').last);
  await tester.pumpAndSettle();
}

bool _checked(WidgetTester tester, String label) =>
    tester.getSemantics(_row(label)).flagsCollection.isChecked.name == 'isTrue';

void main() {
  setUpAll(loadBricolage);

  testWidgets('unchecking a style leaves it out of the gallery', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    final store = harness.services.settings;
    await pumpApp(tester, harness);
    expect(find.widgetWithText(PButton, 'All'), findsOneWidget);

    await _openFilter(tester, 'All');
    await _openStyles(tester);
    await _toggle(tester, 'Terrazzo');
    expect(_checked(tester, 'Terrazzo'), isFalse);
    expect(_checked(tester, 'Mesh'), isTrue);
    await _done(tester); // the styles sheet
    // The filter sheet below says how many, and the gallery says it too.
    expect(
      find.widgetWithText(PButton, "Styles I don't want to see: Terrazzo"),
      findsOneWidget,
    );
    await _done(tester);
    expect(find.widgetWithText(PButton, 'All but Terrazzo'), findsOneWidget);

    // The strip walks the cycle without Terrazzo.
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(0, excluded: ['terrazo']).toCode(),
    );
    for (final i in [1, 2, 3]) {
      await tester.tap(find.byType(ThumbnailTile).at(i));
      await tester.pumpAndSettle();
      expect(
        _shown(tester).toCode(),
        catalog.recipeAt(i, excluded: ['terrazo']).toCode(),
      );
      expect(_shown(tester).style, isNot('terrazo'));
    }
    await settleIo(tester, until: () => store.value.excludedStyles.isNotEmpty);
    expect(store.value.excludedStyles, ['terrazo']);
  });

  testWidgets('the exclusions persist and the place of «All but» is its own', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    final catalog = harness.services.catalog;
    final store = harness.services.settings;
    await pumpApp(tester, harness);

    // «All» at its third wallpaper.
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    final inAll = _shown(tester).toCode();
    expect(inAll, catalog.recipeAt(2).toCode());

    // All but Terrazzo starts at its own start, not at the third.
    await _openFilter(tester, 'All');
    await _openStyles(tester);
    await _toggle(tester, 'Terrazzo');
    await _done(tester);
    await _done(tester);
    expect(
      _shown(tester).toCode(),
      catalog.recipeAt(0, excluded: ['terrazo']).toCode(),
    );
    expect(_stripOffset(tester), 0);
    await tester.tap(find.byType(ThumbnailTile).at(3));
    await tester.pumpAndSettle();
    final inBut = catalog.recipeAt(3, excluded: ['terrazo']);
    expect(_shown(tester).toCode(), inBut.toCode());

    // Back to all of them: the third one, and then the fourth of «all but».
    await _openFilter(tester, 'All but Terrazzo');
    await _openStyles(tester, label: "Styles I don't want to see: Terrazzo");
    await tester.tap(find.text('Show all styles'));
    await tester.pumpAndSettle();
    await _done(tester);
    await _done(tester);
    expect(_shown(tester).toCode(), inAll);
    expect(find.widgetWithText(PButton, 'All'), findsOneWidget);
    await settleIo(
      tester,
      until: () => store.value.galleryPosition.code == inAll,
    );
    expect(store.value.excludedStyles, isEmpty);

    await _openFilter(tester, 'All');
    await _openStyles(tester);
    await _toggle(tester, 'Terrazzo');
    await _done(tester);
    await _done(tester);
    expect(_shown(tester).toCode(), inBut.toCode());
    expect(_stripOffset(tester), 150);

    // Closing the app keeps both.
    await settleIo(
      tester,
      until: () => store.value.galleryPosition.code == inBut.toCode(),
    );
    expect(store.value.excludedStyles, ['terrazo']);
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, harness);
    expect(find.widgetWithText(PButton, 'All but Terrazzo'), findsOneWidget);
    expect(_shown(tester).toCode(), inBut.toCode());
    expect(_stripOffset(tester), 150);
  });

  testWidgets('the last style on cannot be unchecked', (tester) async {
    usePhone(tester);
    // Two styles on: Mesh and Silk. The rest were left out earlier.
    final skipped = Catalog.styles
        .where((id) => id != 'malla' && id != 'seda')
        .toList();
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(excludedStyles: skipped),
    );
    final store = harness.services.settings;
    await pumpApp(tester, harness);
    expect(store.value.excludedStyles, hasLength(Catalog.styles.length - 2));
    await _openFilter(tester, 'All but ${skipped.length}');
    await _openStyles(
      tester,
      label: "Styles I don't want to see: ${skipped.length}",
    );
    final mesh = _row('Mesh');
    final silk = _row('Silk');
    for (final row in [mesh, silk]) {
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(tester.widget<PCheckChip>(row).onTap, isNotNull);
    }

    // Silk goes: Mesh is the one left, and it no longer answers.
    await tester.tap(silk);
    await tester.pumpAndSettle();
    await settleIo(
      tester,
      until: () =>
          store.value.excludedStyles.length == Catalog.styles.length - 1,
    );
    expect(store.value.excludedStyles, hasLength(Catalog.styles.length - 1));
    expect(_checked(tester, 'Silk'), isFalse);
    expect(_checked(tester, 'Mesh'), isTrue);
    expect(tester.widget<PCheckChip>(mesh).onTap, isNull);
    expect(tester.getSemantics(mesh).flagsCollection.isEnabled.name, 'isFalse');
    expect(
      tester.getSemantics(mesh).hint,
      'This one stays on: at least one style must be shown.',
    );
    await tester.ensureVisible(mesh);
    await tester.pumpAndSettle();
    await tester.tap(mesh);
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(store.value.excludedStyles, hasLength(Catalog.styles.length - 1));
    expect(_checked(tester, 'Mesh'), isTrue);

    // Silk back on, and Mesh answers again.
    await tester.tap(silk);
    await tester.pumpAndSettle();
    expect(_checked(tester, 'Silk'), isTrue);
    expect(tester.widget<PCheckChip>(mesh).onTap, isNotNull);
    await settleIo(
      tester,
      until: () =>
          store.value.excludedStyles.length == Catalog.styles.length - 2,
    );
    expect(store.value.excludedStyles, hasLength(Catalog.styles.length - 2));
  });

  testWidgets('with one style chosen there is nothing to leave out', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(excludedStyles: ['terrazo']),
    );
    await pumpApp(tester, harness);
    expect(find.widgetWithText(PButton, 'All but Terrazzo'), findsOneWidget);
    await _openFilter(tester, 'All but Terrazzo');
    await tester.tap(find.text('Silk').last);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(
      PButton,
      "Styles I don't want to see: Terrazzo",
    );
    expect(tester.widget<PButton>(button).onPressed, isNull);
    await _done(tester);
    // A fixed style is shown by itself, whatever is left out for the rest.
    expect(find.widgetWithText(PButton, 'Silk'), findsOneWidget);
    expect(_shown(tester).style, 'seda');
    expect(harness.services.settings.value.excludedStyles, [
      'terrazo',
    ], reason: 'the choice is kept for when «All styles» comes back');
    await _openFilter(tester, 'Silk');
    await tester.tap(find.text('All styles').last);
    await tester.pumpAndSettle();
    await _done(tester);
    expect(find.widgetWithText(PButton, 'All but Terrazzo'), findsOneWidget);
  });

  testWidgets('Surprise me never draws a style left out', (tester) async {
    usePhone(tester);
    const skipped = ['terrazo', 'prisma', 'cantos'];
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(excludedStyles: skipped),
    );
    final kept = Catalog.styles.where((id) => !skipped.contains(id)).toList();
    final random = IndexRandom((bound) => bound == kept.length ? 3 : 0);
    await tester.pumpWidget(
      TestApp(
        harness: harness,
        home: GalleryScreen(random: random),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PButton, 'All but 3'), findsOneWidget);
    await tester.tap(find.text('Surprise me'));
    await tester.pumpAndSettle();
    final recipe = tester
        .widget<DetailScreen>(find.byType(DetailScreen))
        .recipe;
    expect(recipe.style, kept[3]);
    expect(
      recipe.toCode(),
      harness.services.catalog.recipeAt(3, excluded: skipped).toCode(),
    );
  });

  testWidgets('a 1.3.0 gallery opens as it did, with none left out', (
    tester,
  ) async {
    usePhone(tester);
    final catalog = Catalog();
    final recipe = catalog.recipeAt(7);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 7,
          style: null,
          family: null,
          code: recipe.toCode(),
          excluded: '',
        ),
      ),
    );
    await pumpApp(tester, harness);
    expect(_shown(tester).toCode(), recipe.toCode());
    expect(find.widgetWithText(PButton, 'All'), findsOneWidget);
    expect(harness.services.settings.value.excludedStyles, isEmpty);
  });

  for (final (label, language, hide) in [
    ('English', AppLanguage.en, "Styles I don't want to see"),
    ('Spanish', AppLanguage.es, 'Estilos que no quiero ver'),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('the styles list fits at 200% text in $label, '
          '${dark ? 'dark' : 'light'}, with 48 dp chips', (tester) async {
        if (dark) {
          tester.platformDispatcher.platformBrightnessTestValue =
              Brightness.dark;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
        }
        usePhone(tester, textScale: 2);
        final harness = await openHarness(
          tester,
          settings: (s) => s.copyWith(
            language: language,
            excludedStyles: ['terrazo', 'prisma'],
          ),
        );
        await pumpApp(tester, harness);
        final filterLabel = language == AppLanguage.es
            ? 'Todos menos 2'
            : 'All but 2';
        expect(find.widgetWithText(PButton, filterLabel), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.widgetWithText(PButton, filterLabel));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(PButton, '$hide: 2');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final rows = find.byType(PCheckChip);
        expect(rows, findsNWidgets(Catalog.styles.length));
        for (var i = 0; i < Catalog.styles.length; i++) {
          await tester.ensureVisible(rows.at(i));
          await tester.pump();
          final size = tester.getSize(rows.at(i));
          expect(size.height, greaterThanOrEqualTo(48), reason: 'chip $i');
          expect(tester.takeException(), isNull, reason: 'chip $i');
        }
        final showAll = find.widgetWithText(
          PButton,
          language == AppLanguage.es
              ? 'Ver todos los estilos'
              : 'Show all styles',
        );
        await tester.ensureVisible(showAll);
        await tester.pumpAndSettle();
        expect(tester.getSize(showAll).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (language, _, filter, hide) in [
    (
      AppLanguage.en,
      'Composition',
      'All but Composition',
      "Styles I don't want to see: Composition",
    ),
    (
      AppLanguage.es,
      'Composición',
      'Todos menos Composición',
      'Estilos que no quiero ver: Composición',
    ),
  ]) {
    testWidgets(
      'one style left out is named, also at 200% in ${language.name}',
      (tester) async {
        usePhone(tester, textScale: 2);
        final harness = await openHarness(
          tester,
          settings: (s) =>
              s.copyWith(language: language, excludedStyles: ['composicion']),
        );
        await pumpApp(tester, harness);
        final button = find.widgetWithText(PButton, filter);
        expect(button, findsOneWidget);
        // Two lines at most: a long name ends in an ellipsis, the row holds.
        final text = tester.widget<Text>(
          find.descendant(of: button, matching: find.text(filter)),
        );
        expect(text.maxLines, 2);
        expect(text.overflow, TextOverflow.ellipsis);
        expect(tester.takeException(), isNull);
        await tester.tap(button);
        await tester.pumpAndSettle();
        final hideButton = find.widgetWithText(PButton, hide);
        await tester.ensureVisible(hideButton);
        await tester.pumpAndSettle();
        expect(tester.getSize(hideButton).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('every row has a name and a checked state for screen readers', (
    tester,
  ) async {
    usePhone(tester);
    final semantics = tester.ensureSemantics();
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(excludedStyles: ['terrazo']),
    );
    await pumpApp(tester, harness);
    expect(find.bySemanticsLabel('Filter: All but Terrazzo'), findsOneWidget);
    await _openFilter(tester, 'All but Terrazzo');
    await _openStyles(tester, label: "Styles I don't want to see: Terrazzo");
    expect(_checked(tester, 'Mesh'), isTrue);
    expect(_checked(tester, 'Terrazzo'), isFalse);
    expect(
      tester.getSemantics(_row('Terrazzo')).flagsCollection.isChecked.name,
      'isFalse',
    );
    semantics.dispose();
  });
}
