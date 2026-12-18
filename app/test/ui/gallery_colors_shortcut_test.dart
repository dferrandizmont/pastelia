import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/colors_screen.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/widgets/colors_shortcut.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/theme/tokens.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Recipe _shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

double _stripOffset(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.offset;

void main() {
  setUpAll(loadBricolage);

  testWidgets('the swatches of the gallery are a button to Your colors', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final semantics = tester.ensureSemantics();
    final shortcut = find.byType(ColorsShortcut);
    expect(shortcut, findsOneWidget);
    expect(tester.getSize(shortcut).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(shortcut).width, greaterThanOrEqualTo(48));
    expect(
      find.descendant(of: shortcut, matching: find.byType(PSwatch)),
      findsNWidgets(3),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Your colors'));
    expect(node.label, 'Your colors');
    expect(node.hint, "Change this wallpaper's colors");
    expect(node.flagsCollection.isButton, isTrue);
    semantics.dispose();
  });

  testWidgets('in Spanish it is named the same as in the detail', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) => s.copyWith(language: AppLanguage.es),
    );
    await pumpApp(tester, harness);
    final semantics = tester.ensureSemantics();
    final node = tester.getSemantics(find.bySemanticsLabel('Tus colores'));
    expect(node.label, 'Tus colores');
    expect(node.hint, 'Cambia los colores de este fondo');
    semantics.dispose();
  });

  testWidgets('closing Your colors leaves the gallery where it was', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    await tester.tap(find.byType(ThumbnailTile).at(2));
    await tester.pumpAndSettle();
    final store = harness.services.settings;
    await settleIo(tester, until: () => store.value.galleryPosition.index == 2);
    final recipe = _shown(tester);
    final position = store.value.galleryPosition;
    final offset = _stripOffset(tester);
    expect(offset, 100);

    await tester.tap(find.byType(ColorsShortcut));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);
    expect(
      tester.widget<ColorsScreen>(find.byType(ColorsScreen)).recipe,
      same(recipe),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(ColorsScreen), findsNothing);
    expect(find.byType(DetailScreen), findsNothing);
    expect(find.byType(GalleryScreen), findsOneWidget);
    expect(_shown(tester), same(recipe));
    expect(_stripOffset(tester), offset);
    await settleIo(tester);
    expect(store.value.galleryPosition, position);
  });

  testWidgets('confirming new colors goes on to the detail with them', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final recipe = _shown(tester);
    await tester.tap(find.byType(ColorsShortcut));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp('^Use ')));
    await tester.pumpAndSettle();

    expect(find.byType(ColorsScreen), findsNothing);
    final detail = tester.widget<DetailScreen>(find.byType(DetailScreen));
    expect(detail.recipe.seed, recipe.seed);
    expect(detail.recipe.style, recipe.style);
    expect(detail.recipe.paletteOverride, isNotNull);
    expect(detail.recipe.paletteOverride, isNot(recipe.paletteOverride));
    // The colors are the ones to keep, and the header counts the chosen ones.
    expect(tester.widget<PCheckMark>(find.byType(PCheckMark)).selected, isTrue);
    expect(detail.colorEdits, isNotNull);
    expect(
      find.descendant(
        of: find.byType(ColorsShortcut),
        matching: find.byType(PSwatch),
      ),
      findsNWidgets(detail.colorEdits!.colors.length),
    );

    // Going back lands on the same place of the gallery.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(GalleryScreen), findsOneWidget);
    expect(find.byType(DetailScreen), findsNothing);
    expect(_shown(tester), same(recipe));
  });

  testWidgets('confirming without changes opens the wallpaper as it is', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final recipe = _shown(tester);
    await tester.tap(find.byType(ColorsShortcut));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp('^Use ')));
    await tester.pumpAndSettle();
    final detail = tester.widget<DetailScreen>(find.byType(DetailScreen));
    expect(detail.recipe.toCode(), recipe.toCode());
    expect(detail.colorEdits, isNull);
  });

  testWidgets('the gallery card keeps its buttons at 200% text', (
    tester,
  ) async {
    usePhone(tester, textScale: 2);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final shortcut = find.byType(ColorsShortcut);
    await tester.ensureVisible(shortcut);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(shortcut).height, greaterThanOrEqualTo(48));
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);
  });

  testWidgets('the 48 dp shortcut does not push or overlap the card', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);
    final card = find.byType(PBottomCard);
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: card, matching: find.byType(Scrollable)).first,
    );
    // The card fits as it is: nothing scrolls inside it.
    expect(scroll.position.maxScrollExtent, 0);

    final title = tester.getRect(
      find.descendant(of: card, matching: find.text('Mesh')),
    );
    final shortcut = tester.getRect(find.byType(ColorsShortcut));
    final open = tester.getRect(find.widgetWithText(PButton, 'Open'));
    final strip = tester.getRect(find.byType(ListView));
    // The row under the title is as tall as its 48 dp target and no more.
    expect(shortcut.height, 48);
    expect(shortcut.top, greaterThanOrEqualTo(title.bottom));
    expect(strip.top, greaterThanOrEqualTo(shortcut.bottom));
    // «Abrir» keeps its place at the right of the title block.
    expect(open.top, greaterThanOrEqualTo(title.top - 1));
    expect(open.bottom, lessThanOrEqualTo(shortcut.bottom + 1));
    expect(open.left, greaterThan(shortcut.right));
    // The card stays anchored at the bottom: the buttons do not move.
    final buttons = tester.getRect(find.widgetWithText(PButton, 'Surprise me'));
    expect(tester.getRect(card).bottom, 844);
    expect(buttons.bottom, 844 - PasteliaSpace.edge - 14);
    // The title block is the only part that grew: title plus the 48 dp row.
    expect(shortcut.bottom - title.top, lessThanOrEqualTo(26 + 48 + 4));
  });
}
