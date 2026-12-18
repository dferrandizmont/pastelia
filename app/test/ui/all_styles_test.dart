import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;
import 'package:pastelia/ui/screens/all_styles_screen.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Future<Harness> _openDetail(
  WidgetTester tester,
  Recipe recipe, {
  double textScale = 1,
  ui.Size? size,
  bool spanish = false,
}) async {
  if (size == null) {
    usePhone(tester, textScale: textScale);
  } else {
    useViewport(tester, size, textScale: textScale);
  }
  final harness = await openHarness(
    tester,
    settings: spanish ? (s) => s.copyWith(language: AppLanguage.es) : null,
  );
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: DetailScreen(recipe: recipe),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Recipe _shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

Finder _gridTiles() => find.descendant(
  of: find.byType(AllStylesScreen),
  matching: find.byType(ThumbnailTile),
);

Finder _tileOf(String style) => find.descendant(
  of: find.byType(AllStylesScreen),
  matching: find.byWidgetPredicate(
    (widget) => widget is ThumbnailTile && widget.recipe.style == style,
  ),
);

Future<void> _openAll(WidgetTester tester, {String label = 'See all'}) async {
  final button = find.text(label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.byType(AllStylesScreen), findsOneWidget);
}

bool _samePalette(List<OkLch> a, List<OkLch> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].l != b[i].l || a[i].c != b[i].c || a[i].h != b[i].h) return false;
  }
  return true;
}

void main() {
  setUpAll(loadBricolage);

  final styles = [
    for (final style in registry.styles.values)
      if (style.available) style.id,
  ];
  // A saved favorite that was another version, with its own palette.
  final favorite = Recipe.fromCode(
    Recipe(
      seed: 12,
      style: 'seda',
    ).nextVersion(changePalette: true)!.copyWith(amount: .8).toCode(),
  );

  testWidgets('See all sits next to the strip title and names what it does', (
    tester,
  ) async {
    await _openDetail(tester, Recipe(seed: 12));
    final semantics = tester.ensureSemantics();
    final button = find.bySemanticsLabel('See all styles with these colors');
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(button),
      matchesSemantics(
        label: 'See all styles with these colors',
        isButton: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    // It shares the row of the strip title.
    final title = tester.getCenter(find.textContaining('changes as you tap'));
    expect(tester.getRect(button).top, lessThan(title.dy));
    expect(tester.getRect(button).bottom, greaterThan(title.dy));
    semantics.dispose();
  });

  testWidgets('the grid draws every available style with the same colors', (
    tester,
  ) async {
    await _openDetail(tester, favorite);
    await _openAll(tester);
    expect(find.text('All styles'), findsOneWidget);
    expect(find.text('With these colors'), findsOneWidget);
    // The detail below keeps its strip, so only the grid's tiles count.
    final visible = tester
        .widgetList<ThumbnailTile>(_gridTiles())
        .map((tile) => tile.recipe)
        .toList();
    expect(visible, isNotEmpty);
    for (final tile in visible) {
      expect(tile.seed, favorite.seed);
      expect(
        _samePalette(tile.effectivePalette, favorite.effectivePalette),
        isTrue,
        reason: tile.style,
      );
    }
    // In the order of the strip, the current style among them.
    expect(visible.first.style, styles.first);
    expect(visible.map((r) => r.style).toSet(), hasLength(visible.length));

    // Scrolling it brings every one of them in, each with the same colors.
    final seen = <String>{...visible.map((recipe) => recipe.style)};
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -240));
      await tester.pumpAndSettle();
      for (final tile in tester.widgetList<ThumbnailTile>(_gridTiles())) {
        seen.add(tile.recipe.style);
        expect(
          _samePalette(tile.recipe.effectivePalette, favorite.effectivePalette),
          isTrue,
          reason: tile.recipe.style,
        );
      }
    }
    expect(seen, containsAll(styles));
    expect(
      find.text(
        'Tap one to go back to the wallpaper in that style. '
        'The colors and the seed stay the same.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('three columns on a phone, two with large text', (tester) async {
    await _openDetail(tester, Recipe(seed: 12));
    await _openAll(tester);
    final first = tester.getRect(_gridTiles().first);
    final second = tester.getRect(_gridTiles().at(1));
    final third = tester.getRect(_gridTiles().at(2));
    final fourth = tester.getRect(_gridTiles().at(3));
    // 390 wide, 20 of margin on each side and 8 between tiles.
    expect(first.width, closeTo((350 - 16) / 3, .01));
    expect(second.top, first.top);
    expect(third.top, first.top);
    expect(fourth.top, greaterThan(first.bottom));
    expect(first.height / first.width, closeTo(226 / 111, .01));
    expect(first.width, greaterThanOrEqualTo(96));
  });

  for (final (spanish, label) in [(false, 'English'), (true, 'Spanish')]) {
    testWidgets('two columns at 200% text in $label, labels whole', (
      tester,
    ) async {
      await _openDetail(
        tester,
        Recipe(seed: 12),
        textScale: 2,
        spanish: spanish,
      );
      await _openAll(tester, label: spanish ? 'Ver todos' : 'See all');
      final first = tester.getRect(_gridTiles().first);
      final second = tester.getRect(_gridTiles().at(1));
      final third = tester.getRect(_gridTiles().at(2));
      expect(first.width, closeTo((350 - 8) / 2, .01));
      expect(second.top, first.top);
      expect(third.top, greaterThan(first.bottom));
      // Nothing overflowed while building the grid and scrolling it.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final tile in tester.widgetList<ThumbnailTile>(_gridTiles())) {
        final box = tester.getRect(find.byWidget(tile));
        expect(box.width, greaterThanOrEqualTo(48));
        expect(box.height, greaterThanOrEqualTo(48));
      }
    });
  }

  testWidgets('tapping a style goes back to the detail with that style', (
    tester,
  ) async {
    await _openDetail(tester, favorite);
    await _openAll(tester);
    await tester.tap(_tileOf('papel'));
    await tester.pumpAndSettle();
    expect(find.byType(AllStylesScreen), findsNothing);
    expect(find.byType(DetailScreen), findsOneWidget);
    final chosen = _shown(tester);
    expect(chosen.style, 'papel');
    // The same wallpaper as the strip makes: its colors and seed intact.
    expect(chosen.toCode(), favorite.withStylePinned('papel').toCode());
    expect(chosen.seed, favorite.seed);
    expect(
      _samePalette(chosen.effectivePalette, favorite.effectivePalette),
      isTrue,
    );
    expect(find.text('Cutout'), findsWidgets);
  });

  testWidgets('a style far down the grid can be chosen too', (tester) async {
    await _openDetail(tester, favorite);
    await _openAll(tester);
    final last = styles.last;
    await tester.scrollUntilVisible(
      _tileOf(last),
      300,
      scrollable: find.descendant(
        of: find.byType(AllStylesScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(_tileOf(last));
    await tester.pumpAndSettle();
    expect(_shown(tester).style, last);
    expect(_shown(tester).seed, favorite.seed);
  });

  testWidgets('closing without choosing keeps the exact recipe', (
    tester,
  ) async {
    await _openDetail(tester, favorite);
    final before = _shown(tester);
    expect(before, same(favorite));
    await _openAll(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AllStylesScreen), findsNothing);
    // The very same recipe, not an equal one: nothing was rebuilt.
    expect(_shown(tester), same(favorite));
    expect(_shown(tester).toCode(), favorite.toCode());

    // The back button of the screen does the same.
    await _openAll(tester);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await tester.pumpAndSettle();
    expect(find.byType(AllStylesScreen), findsNothing);
    expect(_shown(tester), same(favorite));
  });

  testWidgets('choosing the style already in use changes nothing', (
    tester,
  ) async {
    await _openDetail(tester, favorite);
    await _openAll(tester);
    final current = tester.widget<ThumbnailTile>(_tileOf(favorite.style));
    expect(current.selected, isTrue);
    for (final style in styles.where((s) => s != favorite.style)) {
      final finder = _tileOf(style);
      if (finder.evaluate().isEmpty) continue;
      expect(tester.widget<ThumbnailTile>(finder).selected, isFalse);
    }
    await tester.tap(_tileOf(favorite.style));
    await tester.pumpAndSettle();
    expect(find.byType(AllStylesScreen), findsNothing);
    // Its variant and palette are still there: it was not pinned again.
    expect(_shown(tester), same(favorite));
  });

  testWidgets('the tiles are named for screen readers and say which is on', (
    tester,
  ) async {
    await _openDetail(tester, favorite);
    final semantics = tester.ensureSemantics();
    await _openAll(tester);
    final silk = find.descendant(
      of: find.byType(AllStylesScreen),
      matching: find.bySemanticsLabel('Silk'),
    );
    expect(silk, findsOneWidget);
    final node = tester.getSemantics(silk);
    expect(node.label, 'Silk');
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isSelected.name, 'isTrue');
    final mesh = find.descendant(
      of: find.byType(AllStylesScreen),
      matching: find.bySemanticsLabel('Mesh'),
    );
    expect(
      tester.getSemantics(mesh).flagsCollection.isSelected.name,
      'isFalse',
    );
    semantics.dispose();
  });

  testWidgets('thumbnails are asked for lazily and in small numbers', (
    tester,
  ) async {
    final harness = await _openDetail(
      tester,
      Recipe(seed: 12),
      size: const ui.Size(390, 560),
    );
    // 192 px is the strip of the detail; the grid asks for wider ones.
    List<RenderCall> gridRequests() =>
        harness.renders.where((call) => call.width > 250).toList();
    expect(gridRequests(), isEmpty);
    await _openAll(tester);
    final first = gridRequests();
    expect(first, isNotEmpty);
    // The tiles in view and a little beyond, not all of them at once.
    expect(
      first.map((call) => call.recipe.style).toSet().length,
      lessThan(styles.length),
    );
    // And at the size of a tile times the pixel ratio, no larger.
    for (final call in first) {
      expect(call.width, lessThanOrEqualTo(120 * 3));
    }
    final asked = first.map((call) => call.recipe.style).toSet();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final all = gridRequests().map((call) => call.recipe.style).toSet();
    expect(all.length, greaterThan(asked.length));
    expect(all, containsAll(styles));
  });
}
