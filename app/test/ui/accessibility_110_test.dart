import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Future<Harness> _openFavorites(
  WidgetTester tester,
  Iterable<Recipe> favorites, {
  double textScale = 1,
  AppSettings Function(AppSettings)? settings,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(
    tester,
    favorites: favorites,
    settings: settings,
  );
  await tester.pumpWidget(
    TestApp(harness: harness, home: const SizedBox.shrink()),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(MaterialPageRoute<void>(builder: (_) => const FavoritesScreen()));
  await tester.pumpAndSettle();
  return harness;
}

Future<Harness> _openDetail(
  WidgetTester tester,
  Recipe recipe, {
  double textScale = 1,
  AppSettings Function(AppSettings)? settings,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(tester, settings: settings);
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: DetailScreen(recipe: recipe),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

/// The label of every wallpaper tile of the grid, in reading order.
List<String> _tileLabels(WidgetTester tester) {
  final labels = <String>[];
  void visit(SemanticsNode node) {
    if (node.label.startsWith('Open wallpaper') ||
        node.label.startsWith('Abrir fondo')) {
      labels.add(node.label);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return labels;
}

String? _focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

bool _onStrip() => _focusLabel()?.startsWith('style ') ?? false;

Future<void> _tabTo(WidgetTester tester, String label) async {
  for (var i = 0; i < 40 && _focusLabel() != label; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(_focusLabel(), label);
}

Recipe _shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

int _underlined(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .where((t) => t.style?.decoration == TextDecoration.underline)
    .length;

void main() {
  setUpAll(loadBricolage);

  group('Favorites that share style and seed', () {
    final plain = Recipe(seed: 12);
    final another = Recipe(seed: 12).anotherVersion(1)!;
    final retouched = Recipe(seed: 12, grain: .7);
    final colored = Recipe(
      seed: 12,
      paletteOverride: const [OkLch(.82, .08, 20), OkLch(.86, .07, 200)],
    );
    final alone = Recipe(seed: 17);

    testWidgets('each one has its own label, with its place in the list', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openFavorites(tester, [plain, another, alone, retouched, colored]);
      final labels = _tileLabels(tester);
      expect(labels.toSet(), hasLength(labels.length));
      expect(labels, [
        'Open wallpaper Mesh, seed 12, 1 of 5',
        'Open wallpaper Mesh, seed 12, version 1, 2 of 5',
        'Open wallpaper Mesh, seed 17',
        'Open wallpaper Mesh, seed 12, adjusted, 4 of 5',
        'Open wallpaper Mesh, seed 12, own colors, 5 of 5',
      ]);
      semantics.dispose();
    });

    testWidgets('the label of a favorite that is alone does not change', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _openFavorites(tester, [plain, alone]);
      expect(_tileLabels(tester), [
        'Open wallpaper Mesh, seed 12',
        'Open wallpaper Mesh, seed 17',
      ]);
      semantics.dispose();
    });

    testWidgets('the remove buttons say which one they remove', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openFavorites(tester, [plain, another]);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          'Remove wallpaper Mesh, seed 12, 1 of 2, from favorites',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Remove wallpaper Mesh, seed 12, version 1, 2 of 2, from favorites',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('removing one leaves the other with an unchanged label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final harness = await _openFavorites(tester, [plain, another]);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel(
          'Remove wallpaper Mesh, seed 12, version 1, 2 of 2, from favorites',
        ),
      );
      await settleIo(
        tester,
        until: () => harness.services.favorites.value.length == 1,
      );
      await tester.pumpAndSettle();
      expect(harness.services.favorites.value.single.code, plain.toCode());
      // Alone now, so the plain label is enough again.
      expect(_tileLabels(tester), ['Open wallpaper Mesh, seed 12']);
      semantics.dispose();
    });

    testWidgets('the tiles can be reached and opened with the keyboard', (
      tester,
    ) async {
      await _openFavorites(tester, [plain, another]);
      // Two tiles are two stops of the Tab key, and Enter opens the one in focus.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        if (FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<ThumbnailTile>() !=
            null) {
          break;
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<ThumbnailTile>(),
        isNotNull,
      );
      // The tile in focus shows a thick ink edge.
      final decorated = find.descendant(
        of: find.byType(ThumbnailTile).first,
        matching: find.byType(DecoratedBox),
      );
      expect(decorated, findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
    });

    for (final (name, language) in [
      ('English', AppLanguage.en),
      ('Spanish', AppLanguage.es),
    ]) {
      testWidgets('200 % text in $name keeps the screen whole', (tester) async {
        final semantics = tester.ensureSemantics();
        await _openFavorites(
          tester,
          [plain, another, retouched, colored, alone],
          textScale: 2,
          settings: (s) => s.copyWith(language: language),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(
          find.text(language == AppLanguage.es ? 'Editar' : 'Edit'),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final labels = _tileLabels(tester);
        expect(labels.toSet(), hasLength(labels.length));
        if (language == AppLanguage.es) {
          expect(labels.first, 'Abrir fondo Malla, semilla 12, 1 de 5');
          expect(labels[1], contains('versión 1'));
          expect(labels[2], contains('retocado'));
          expect(labels[3], contains('colores propios'));
        }
        semantics.dispose();
      });
    }
  });

  group('The style strip with a keyboard', () {
    testWidgets('is one stop of the Tab key, on the style in use', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      await _tabTo(tester, 'style malla');
      // The next stop is outside the strip, not the second style.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_onStrip(), isFalse);
      // And back with Shift+Tab, on the style in use again.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_focusLabel(), 'style malla');
    });

    testWidgets(
      'Tab enters the strip after scrolling the selected style away',
      (tester) async {
        await _openDetail(tester, Recipe(seed: 12));
        final list = find.descendant(
          of: find.byType(StyleStrip),
          matching: find.byType(ListView),
        );
        await tester.ensureVisible(list);
        await tester.pumpAndSettle();
        await tester.fling(list, const Offset(-1100, 0), 2500);
        await tester.pumpAndSettle();
        final selected = find.descendant(of: list, matching: find.text('Mesh'));
        expect(selected, findsNothing);

        await _tabTo(tester, 'style malla');
        await tester.pumpAndSettle();
        expect(selected.hitTestable(), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(_onStrip(), isFalse);
      },
    );

    testWidgets('the arrows move the focus and Enter chooses', (tester) async {
      await _openDetail(tester, Recipe(seed: 12));
      await _tabTo(tester, 'style malla');
      final order = registry.styles.keys.toList();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order[1]}');
      // Moving only moves: nothing was chosen yet.
      expect(_shown(tester).style, 'malla');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order[1]}');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_shown(tester).style, order[1]);
      expect(_shown(tester).seed, 12);
      expect(_focusLabel(), 'style ${order[1]}');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_shown(tester).style, order[2]);
    });

    testWidgets('Home and End reach the ends, even a style not built yet', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      await _tabTo(tester, 'style malla');
      final order = registry.styles.keys.toList();

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order.last}');
      // The last style is on screen, not left out of view.
      final node = FocusManager.instance.primaryFocus!;
      final box = node.context!.findRenderObject()! as RenderBox;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      expect(
        tester.view.physicalSize.width / tester.view.devicePixelRatio,
        greaterThan(center.dx),
      );
      expect(center.dx, greaterThan(0));

      // Past the end it stays.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order.last}');

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order.first}');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(_focusLabel(), 'style ${order.first}');
    });

    testWidgets('the focus is visible: a thick ring and an underlined name', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      expect(_underlined(tester), 0);
      await _tabTo(tester, 'style malla');
      expect(_underlined(tester), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(_underlined(tester), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_onStrip(), isFalse);
      expect(_underlined(tester), 0);
    });

    testWidgets('the focus is told to a screen reader too', (tester) async {
      final semantics = tester.ensureSemantics();
      await _openDetail(tester, Recipe(seed: 12));
      await _tabTo(tester, 'style malla');
      await tester.pump();
      final node = tester.getSemantics(find.bySemanticsLabel('Mesh').last);
      expect(node.flagsCollection.isFocused.name, 'isTrue');
      expect(node.flagsCollection.isSelected.name, 'isTrue');
      semantics.dispose();
    });

    for (final (name, language) in [
      ('English', AppLanguage.en),
      ('Spanish', AppLanguage.es),
    ]) {
      testWidgets('200 % text in $name keeps the strip whole', (tester) async {
        await _openDetail(
          tester,
          Recipe(seed: 12),
          textScale: 2,
          settings: (s) => s.copyWith(language: language),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(StyleStrip), findsOneWidget);
        await _tabTo(tester, 'style malla');
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pumpAndSettle();
        expect(_focusLabel(), 'style ${registry.styles.keys.last}');
        expect(tester.takeException(), isNull);
      });
    }
  });
}
