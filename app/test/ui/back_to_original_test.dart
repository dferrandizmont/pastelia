import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/colors_screen.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Future<Harness> _openDetail(
  WidgetTester tester,
  Recipe recipe, {
  double textScale = 1,
  bool spanish = false,
}) async {
  usePhone(tester, textScale: textScale);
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

Future<void> _tapStyle(WidgetTester tester, String name) async {
  await tester.tap(
    find.descendant(of: find.byType(StyleStrip), matching: find.text(name)),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(PButton, label);

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<PButton>(_button(label)).onPressed != null;

Future<void> _adjust(WidgetTester tester) async {
  await tester.tap(find.text('Adjust'));
  await tester.pumpAndSettle();
}

Future<void> _style(WidgetTester tester) async {
  await tester.tap(find.text('Style').first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBricolage);

  // A favorite that was another version with its own palette and adjustments.
  final original = Recipe.fromCode(
    Recipe(seed: 12)
        .nextVersion(changePalette: true)!
        .copyWith(grain: .8, amount: .3)
        .toCode(),
  );

  testWidgets('it starts dimmed, and Adjust says what it will do', (
    tester,
  ) async {
    await _openDetail(tester, original);
    final semantics = tester.ensureSemantics();
    await _adjust(tester);
    expect(_button('Back to the original'), findsOneWidget);
    expect(_enabled(tester, 'Back to the original'), isFalse);
    // «Restablecer» and «Volver al anterior» are other buttons, with theirs.
    expect(_button('Reset'), findsOneWidget);
    expect(iconButton('Back to the previous one'), findsOneWidget);
    expect(find.text('Back to the original'), findsOneWidget);
    expect(
      tester.getSize(_button('Back to the original')).height,
      greaterThanOrEqualTo(48),
    );
    semantics.dispose();
  });

  testWidgets('it brings back the exact recipe after style, palette and '
      'adjustments changed', (tester) async {
    await _openDetail(tester, original);
    final semantics = tester.ensureSemantics();
    expect(original.variant, isNonZero);

    // Five style changes through the strip, between neighbors in view.
    for (final name in ['Cutout', 'Module', 'Cutout', 'Module', 'Cutout']) {
      await _tapStyle(tester, name);
    }
    expect(_shown(tester).style, 'papel');

    // Own colors, through Your colors in the header.
    await tester.tap(find.bySemanticsLabel('Your colors'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp('^Use ')));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsNothing);
    final edited = _shown(tester);
    expect(edited.paletteOverride, isNot(original.paletteOverride));

    // Another version, and the sliders.
    await tester.tap(find.bySemanticsLabel('Another version'));
    await tester.pumpAndSettle();
    await _adjust(tester);
    await tester.drag(find.byType(Slider).first, const Offset(120, 0));
    await tester.pump();
    expect(_shown(tester).toCode(), isNot(original.toCode()));
    expect(_enabled(tester, 'Back to the original'), isTrue);

    await tester.tap(find.text('Back to the original'));
    await tester.pumpAndSettle();
    // The recipe it was opened with, the very same one.
    expect(_shown(tester), same(original));
    expect(_shown(tester).toCode(), original.toCode());
    expect(_shown(tester).variant, original.variant);
    expect(_enabled(tester, 'Back to the original'), isFalse);
    // Nothing is left to go back to either: it was not an «Otra versión».
    expect(
      tester
          .widget<PIconButton>(iconButton('Back to the previous one'))
          .onPressed,
      isNull,
    );
    // The sliders are the ones of the original, not the defaults.
    expect(tester.widgetList<Slider>(find.byType(Slider)).map((s) => s.value), [
      original.softness,
      original.grain,
      original.amount,
    ]);
    // «Another version» works again from the original.
    await tester.tap(find.bySemanticsLabel('Another version'));
    await tester.pumpAndSettle();
    expect(_shown(tester).variant, original.variant + 1);
    semantics.dispose();
  });

  testWidgets('choosing the style again by the strip does not do the same', (
    tester,
  ) async {
    // Why the button exists: the strip starts a style at variant zero.
    await _openDetail(tester, original);
    await _tapStyle(tester, 'Cutout');
    await _tapStyle(tester, 'Mesh');
    expect(_shown(tester).style, original.style);
    expect(_shown(tester).toCode(), isNot(original.toCode()));
    expect(_shown(tester).variant, isZero);
    await _adjust(tester);
    await tester.tap(find.text('Back to the original'));
    await tester.pumpAndSettle();
    expect(_shown(tester), same(original));
  });

  testWidgets('it is not Back to the previous one, nor Reset', (tester) async {
    final plain = Recipe(seed: 12);
    await _openDetail(tester, plain);
    final semantics = tester.ensureSemantics();
    final another = find.bySemanticsLabel('Another version');
    await tester.tap(another);
    await tester.pumpAndSettle();
    final first = _shown(tester);
    await tester.tap(another);
    await tester.pumpAndSettle();
    expect(_shown(tester).variant, 2);

    // The previous one is one step, the original is the start.
    await tester.tap(iconButton('Back to the previous one'));
    await tester.pumpAndSettle();
    expect(_shown(tester).toCode(), first.toCode());
    expect(
      tester
          .widget<PIconButton>(iconButton('Back to the previous one'))
          .onPressed,
      isNull,
    );
    await _adjust(tester);
    expect(_enabled(tester, 'Back to the original'), isTrue);

    // Reset only puts the three adjustments back.
    await tester.drag(find.byType(Slider).first, const Offset(120, 0));
    await tester.pump();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(_shown(tester).variant, 1);
    expect(_enabled(tester, 'Back to the original'), isTrue);

    await tester.tap(find.text('Back to the original'));
    await tester.pumpAndSettle();
    expect(_shown(tester), same(plain));
    semantics.dispose();
  });

  testWidgets('it also puts back «Keep these colors» and the palette edits', (
    tester,
  ) async {
    await _openDetail(tester, Recipe(seed: 12));
    bool keeping() =>
        tester.widget<PCheckMark>(find.byType(PCheckMark)).selected;
    expect(keeping(), isFalse);
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Your colors'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#73AAE7');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp('^Use ')));
    await tester.pumpAndSettle();
    // Colors the person just chose are colors to keep.
    expect(keeping(), isTrue);
    await _adjust(tester);
    await tester.tap(find.text('Back to the original'));
    await tester.pumpAndSettle();
    expect(keeping(), isFalse);
    expect(_shown(tester).paletteOverride, isNull);
    semantics.dispose();
  });

  testWidgets('the controls below it do not move when it comes on', (
    tester,
  ) async {
    await _openDetail(tester, original);
    await _adjust(tester);
    final copy = find.text('Copy recipe');
    final apply = find.text('Apply to both');
    final before = (tester.getTopLeft(copy), tester.getTopLeft(apply));
    await tester.drag(find.byType(Slider).first, const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Back to the original'), isTrue);
    expect((tester.getTopLeft(copy), tester.getTopLeft(apply)), before);
  });

  for (final (spanish, label, textScale) in [
    (false, 'English', 1.0),
    (true, 'Spanish', 1.0),
    (false, 'English', 2.0),
    (true, 'Spanish', 2.0),
  ]) {
    testWidgets(
      'fits and has a 48 dp target in $label at ${(textScale * 100).round()}%',
      (tester) async {
        await _openDetail(
          tester,
          original,
          textScale: textScale,
          spanish: spanish,
        );
        await tester.tap(find.text(spanish ? 'Retocar' : 'Adjust'));
        await tester.pumpAndSettle();
        final text = spanish ? 'Volver al original' : 'Back to the original';
        final button = find.widgetWithText(PButton, text);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button, findsOneWidget);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        // A word of it never breaks: it fits on its lines whole.
        final render = tester.renderObject<RenderBox>(find.text(text));
        expect(
          render.size.width,
          lessThanOrEqualTo(tester.getSize(button).width),
        );
        final slider = find.byType(Slider).first;
        await tester.ensureVisible(slider);
        await tester.pumpAndSettle();
        await tester.drag(slider, const Offset(60, 0));
        await tester.pumpAndSettle();
        expect(_shown(tester).toCode(), isNot(original.toCode()));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(_shown(tester), same(original));
      },
    );
  }

  testWidgets('the Style tab keeps its place after going back and forth', (
    tester,
  ) async {
    await _openDetail(tester, original);
    await _adjust(tester);
    await _style(tester);
    expect(find.byType(StyleStrip), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
  });
}
