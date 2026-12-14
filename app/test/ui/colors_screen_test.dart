import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/ui/screens/colors_screen.dart';
import 'package:pastelia/ui/screens/photo_pick_screen.dart';
import 'package:pastelia/ui/screens/suggestions_screen.dart';
import 'package:pastelia/ui/widgets/color_wheel.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import '../support/scripted_photo_colors.dart';
import 'harness.dart';

/// Opens the colors screen from a plain page and keeps what it returns.
final class _Result {
  Recipe? recipe;
  ColorEdits? edits;
  var closed = false;
}

class _Host extends StatelessWidget {
  const _Host({required this.recipe, required this.result});

  final Recipe recipe;
  final _Result result;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          final value = await Navigator.of(context).push<Recipe>(
            MaterialPageRoute(
              builder: (_) => ColorsScreen(
                recipe: result.recipe ?? recipe,
                edits: result.edits,
                onConfirm: (edits) => result.edits = edits,
              ),
            ),
          );
          if (value != null) result.recipe = value;
          result.closed = true;
        },
        child: const Text('host-open'),
      ),
    ),
  );
}

Future<(Harness, _Result)> openColors(
  WidgetTester tester, {
  Recipe? recipe,
  double textScale = 1,
  ScriptedPhotoColors? photos,
  AppSettings Function(AppSettings)? settings,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(tester, photos: photos, settings: settings);
  final result = _Result();
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: _Host(recipe: recipe ?? Recipe(seed: 12), result: result),
    ),
  );
  await tester.tap(find.text('host-open'));
  await tester.pumpAndSettle();
  return (harness, result);
}

Recipe shown(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

TextField field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  setUpAll(loadBricolage);

  testWidgets('starts from the colors of the wallpaper, with a live preview', (
    tester,
  ) async {
    final recipe = Recipe(seed: 12, style: 'organico');
    final (_, result) = await openColors(tester, recipe: recipe);
    expect(find.text('From 1 to 4 colors'), findsOneWidget);
    expect(find.text('3 of 4'), findsOneWidget);
    expect(find.textContaining('Preview'), findsOneWidget);
    expect(find.text('Use these 3 colors'), findsOneWidget);
    expect(shown(tester), same(recipe));
    expect(
      field(tester).controller!.text,
      toHex(recipe.effectivePalette.first),
    );
    expect(find.text('Your color'), findsOneWidget);
    expect(find.text('Its pastel'), findsOneWidget);
    expect(find.text('Less pastel'), findsOneWidget);
    expect(find.text('More pastel'), findsOneWidget);
    await tester.tap(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(result.recipe, same(recipe));
  });

  testWidgets('confirming an old favorite without edits returns it verbatim', (
    tester,
  ) async {
    final recipe = Recipe.fromCode(
      Recipe(
        seed: 39,
        paletteOverride: [parseUserColor('#F4C4D8')!],
        variant: 2,
      ).toCode(),
    );
    final (_, result) = await openColors(tester, recipe: recipe);
    await tester.tap(find.text('Use this color'));
    await tester.pumpAndSettle();
    expect(result.recipe, same(recipe));
  });

  testWidgets('a valid HEX changes the preview', (tester) async {
    await openColors(tester);
    final before = shown(tester).effectivePalette.first;
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't a color"), findsNothing);
    final after = shown(tester).paletteOverride!;
    expect(after, hasLength(6));
    expect(toHex(after.first), isNot(toHex(before)));
  });

  testWidgets('an RGB code works too', (tester) async {
    await openColors(tester);
    await tester.enterText(find.byType(TextField), '213, 106, 164');
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't a color"), findsNothing);
  });

  testWidgets('the RGB hint shows the color in the field', (tester) async {
    await openColors(tester);
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    expect(find.text('Also works in RGB: 213, 106, 164'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '79, 179, 193');
    await tester.pumpAndSettle();
    expect(find.text('Also works in RGB: 79, 179, 193'), findsOneWidget);
  });

  testWidgets('an invalid code says so and blocks the button', (tester) async {
    final (_, result) = await openColors(tester);
    final before = shown(tester);
    await tester.enterText(find.byType(TextField), '#ZZZ');
    await tester.pumpAndSettle();
    expect(
      find.text("That isn't a color. Try #D56AA4 or 213, 106, 164."),
      findsOneWidget,
    );
    // The preview keeps the last valid colors.
    expect(shown(tester), same(before));
    await tester.tap(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);
    expect(result.closed, isFalse);
    // Fixing it brings the button back.
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't a color"), findsNothing);
    await tester.tap(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(result.closed, isTrue);
  });

  testWidgets('Use these colors returns the recipe with the palette', (
    tester,
  ) async {
    final original = Recipe(seed: 12, softness: 0.3, amount: 0.8);
    final (_, result) = await openColors(tester, recipe: original);
    await tester.enterText(find.byType(TextField), '#D56AA4');
    await tester.pumpAndSettle();
    final previewed = shown(tester).paletteOverride!;
    await tester.tap(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsNothing);
    final recipe = result.recipe!;
    expect(recipe.paletteOverride!.map(toHex), previewed.map(toHex));
    expect(recipe.seed, 12);
    expect(recipe.softness, 0.3);
    expect(recipe.amount, 0.8);
    expect(recipe.style, original.style);
  });

  testWidgets('the system back button returns nothing', (tester) async {
    final (_, result) = await openColors(tester);
    final handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(result.closed, isTrue);
    expect(result.recipe, isNull);
    handle.dispose();
  });

  testWidgets('colors can be added up to four and removed down to one', (
    tester,
  ) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    expect(find.text('3 of 4'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Add a color'));
    await tester.pumpAndSettle();
    expect(find.text('4 of 4'), findsOneWidget);
    expect(find.bySemanticsLabel('Add a color'), findsNothing);
    expect(shown(tester).paletteOverride, hasLength(6));
    expect(find.text('Use these 4 colors'), findsOneWidget);

    for (var left = 3; left >= 1; left--) {
      await tester.tap(find.bySemanticsLabel(RegExp('^Remove color')));
      await tester.pumpAndSettle();
      expect(find.text('$left of 4'), findsOneWidget);
    }
    expect(find.text('Use this color'), findsOneWidget);
    // One color is the least: nothing left to remove.
    expect(find.bySemanticsLabel(RegExp('^Remove color')), findsNothing);
    handle.dispose();
  });

  testWidgets('each color keeps its own HEX when selected', (tester) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    final first = field(tester).controller!.text;
    await tester.tap(find.bySemanticsLabel(RegExp('^Color 2:')));
    await tester.pumpAndSettle();
    final second = field(tester).controller!.text;
    expect(second, isNot(first));
    await tester.tap(find.bySemanticsLabel(RegExp('^Color 1:')));
    await tester.pumpAndSettle();
    expect(field(tester).controller!.text, first);
    handle.dispose();
  });

  testWidgets('the pastel slider changes the preview', (tester) async {
    await openColors(tester);
    final before = shown(tester).effectivePalette.first;
    await tester.drag(find.byType(Slider), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(toHex(shown(tester).paletteOverride!.first), isNot(toHex(before)));
  });

  testWidgets('two blacks at different levels keep six spaced swatches', (
    tester,
  ) async {
    final (_, result) = await openColors(tester);
    final handle = tester.ensureSemantics();
    // Colors 1 and 2 are both black; color 2 goes all the way to pastel.
    await tester.enterText(find.byType(TextField), '#000000');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Color 2:')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#000000');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider), const Offset(400, 0));
    await tester.pumpAndSettle();

    final previewed = shown(tester).paletteOverride!;
    expect(previewed, hasLength(6));
    for (var i = 0; i < previewed.length; i++) {
      for (var j = i + 1; j < previewed.length; j++) {
        expect(
          previewed[i].toLab().distanceSquared(previewed[j].toLab()),
          greaterThanOrEqualTo(0.04 * 0.04),
          reason: 'swatches $i and $j',
        );
      }
    }
    // The slot of color 2 shows the very swatch the wallpaper uses.
    expect(
      find.bySemanticsLabel(
        RegExp('^Color 2: #000000, pastel ${toHex(previewed[1])}'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(result.recipe!.paletteOverride!.map(toHex), previewed.map(toHex));
    handle.dispose();
  });

  testWidgets('the color wheel picks a color and writes its HEX', (
    tester,
  ) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    final before = field(tester).controller!.text;
    await tester.tap(find.bySemanticsLabel('Pick on the color wheel'));
    await tester.pumpAndSettle();
    expect(find.text('Color wheel'), findsOneWidget);
    final wheel = find.byType(ColorWheel);
    expect(wheel, findsOneWidget);
    expect(tester.getSize(wheel).shortestSide, greaterThanOrEqualTo(200));
    await tester.tapAt(tester.getCenter(wheel) + const Offset(70, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this color'));
    await tester.pumpAndSettle();
    expect(find.text('Color wheel'), findsNothing);
    final after = field(tester).controller!.text;
    expect(after, matches(RegExp(r'^#[0-9A-F]{6}$')));
    expect(after, isNot(before));
    handle.dispose();
  });

  testWidgets('the wheel moves with the screen reader too', (tester) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Pick on the color wheel'));
    await tester.pumpAndSettle();
    final hex = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('#'),
    );
    final before = tester.widgetList<Text>(hex).map((t) => t.data).toList();
    tester.semantics.increase(
      find.semantics.byLabel('Color wheel. Drag to choose hue and intensity.'),
    );
    await tester.pumpAndSettle();
    final after = tester.widgetList<Text>(hex).map((t) => t.data).toList();
    expect(after, isNot(before));
    handle.dispose();
  });

  testWidgets('the wheel says the color after each step, not the same one', (
    tester,
  ) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Pick on the color wheel'));
    await tester.pumpAndSettle();
    final data = tester
        .getSemantics(
          find.bySemanticsLabel(
            'Color wheel. Drag to choose hue and intensity.',
          ),
        )
        .getSemanticsData();
    expect(data.value, matches(RegExp(r'^#[0-9A-F]{6}$')));
    expect(data.increasedValue, matches(RegExp(r'^#[0-9A-F]{6}$')));
    expect(data.decreasedValue, matches(RegExp(r'^#[0-9A-F]{6}$')));
    expect(data.increasedValue, isNot(data.value));
    expect(data.decreasedValue, isNot(data.value));
    expect(data.increasedValue, isNot(data.decreasedValue));
    handle.dispose();
  });

  for (final language in [AppLanguage.en, AppLanguage.es]) {
    testWidgets('every percentage is in the format of ${language.name}', (
      tester,
    ) async {
      await openColors(tester, settings: (s) => s.copyWith(language: language));
      final handle = tester.ensureSemantics();
      // The pastel slider, then the lightness one in the wheel sheet: each
      // says its value now, after one step up and after one step down.
      void check() {
        final nodes = find.semantics.byValue(RegExp('%')).evaluate().toList();
        expect(nodes, hasLength(1));
        final data = nodes.single.getSemanticsData();
        for (final text in [
          data.value,
          data.increasedValue,
          data.decreasedValue,
        ]) {
          expect(text, contains('%'));
          expect(text.contains(' %'), language == AppLanguage.es, reason: text);
        }
        expect(data.increasedValue, isNot(data.value));
        expect(data.decreasedValue, isNot(data.value));
      }

      check();
      await tester.tap(
        find.bySemanticsLabel(
          language == AppLanguage.en
              ? 'Pick on the color wheel'
              : 'Elegir en la rueda de color',
        ),
      );
      await tester.pumpAndSettle();
      check();
      handle.dispose();
    });
  }

  group('from a photo', () {
    testWidgets('a tap on the photo picks that color', (tester) async {
      final photos = ScriptedPhotoColors(color: fromRgb(79, 179, 193));
      final (_, _) = await openColors(tester, photos: photos);
      photos.image = await makePhoto(tester);
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      expect(photos.picks, 1);
      expect(find.byType(PhotoPickScreen), findsOneWidget);
      expect(find.text('Pick your colors'), findsOneWidget);
      // Nothing is picked until the finger touches the photo.
      await tester.tapAt(tester.getCenter(find.byType(PhotoPickScreen)));
      await tester.pumpAndSettle();
      expect(photos.samples, isNotEmpty);
      // The photo is 40 x 30 and sits in the middle of the screen.
      // Positions are across the picture, from 0 to 1.
      expect(photos.samples.last.x, inInclusiveRange(0, 1));
      expect(photos.samples.last.y, inInclusiveRange(0, 1));
      // The color on the finger is not in the palette until it is added.
      expect(
        tester.widget<PButton>(
          find.widgetWithText(PButton, 'Use this palette'),
        ),
        isA<PButton>().having((b) => b.onPressed, 'onPressed', isNull),
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this palette'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(field(tester).controller!.text, toHex(fromRgb(79, 179, 193)));
    });

    testWidgets('cancelling the photo changes nothing', (tester) async {
      final photos = ScriptedPhotoColors(color: fromRgb(79, 179, 193));
      await openColors(tester, photos: photos);
      photos.image = await makePhoto(tester);
      final before = field(tester).controller!.text;
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(find.byType(ColorsScreen), findsOneWidget);
      expect(field(tester).controller!.text, before);
    });

    testWidgets('closing the gallery without a photo does nothing', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors();
      await openColors(tester, photos: photos);
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      expect(photos.picks, 1);
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(
        find.textContaining("That photo couldn't be opened"),
        findsNothing,
      );
    });

    testWidgets('a photo that cannot be opened says so', (tester) async {
      final photos = ScriptedPhotoColors(error: StateError('bad photo'));
      await openColors(tester, photos: photos);
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("That photo couldn't be opened"),
        findsOneWidget,
      );
      expect(find.byType(ColorsScreen), findsOneWidget);
    });
  });

  group('suggestions', () {
    testWidgets('five palettes from the color, each with a real thumbnail', (
      tester,
    ) async {
      final (harness, _) = await openColors(tester);
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionsScreen), findsOneWidget);
      expect(find.text('Suggestions'), findsOneWidget);
      expect(find.text('From your color'), findsOneWidget);
      expect(find.text('From more to less pastel'), findsOneWidget);
      expect(find.text('Use'), findsNWidgets(5));
      expect(find.byType(ThumbnailTile), findsNWidgets(5));
      final recipes = tester
          .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
          .map((t) => t.recipe)
          .toList();
      for (final recipe in recipes) {
        expect(recipe.seed, 12);
        expect(recipe.paletteOverride, isNotEmpty);
      }
      // Five different palettes.
      expect({for (final r in recipes) r.toCode()}.length, 5);
      // Thumbnails are asked for through the thumbnail service.
      expect(
        harness.renders.where((r) => r.recipe.paletteOverride != null),
        isNotEmpty,
      );
      // The background previews one of them.
      expect(shown(tester).paletteOverride, isNotEmpty);
    });

    testWidgets('choosing a row previews it behind the card', (tester) async {
      await openColors(tester);
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      final tiles = tester
          .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
          .toList();
      await tester.tap(find.byType(ThumbnailTile).at(2));
      await tester.pumpAndSettle();
      expect(
        shown(tester).paletteOverride!.map(toHex),
        tiles[2].recipe.paletteOverride!.map(toHex),
      );
    });

    testWidgets('Use takes the palette all the way back with the recipe', (
      tester,
    ) async {
      final (_, result) = await openColors(tester);
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      final tiles = tester
          .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
          .toList();
      await tester.tap(find.text('Use').at(1));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionsScreen), findsNothing);
      expect(find.byType(ColorsScreen), findsNothing);
      expect(result.recipe, isNotNull);
      expect(
        result.recipe!.paletteOverride!.map(toHex),
        tiles[1].recipe.paletteOverride!.map(toHex),
      );
      expect(result.recipe!.seed, 12);
    });

    testWidgets('reopening a suggestion adjusts only the chosen swatch', (
      tester,
    ) async {
      final (_, result) = await openColors(tester);
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      final suggestion = tester
          .widget<ThumbnailTile>(find.byType(ThumbnailTile).at(2))
          .recipe;
      final accepted = suggestion.paletteOverride!;
      final use = find.text('Use').at(2);
      await tester.ensureVisible(use);
      await tester.tap(use);
      await tester.pumpAndSettle();
      expect(result.recipe!.toCode(), suggestion.toCode());

      await tester.tap(find.text('host-open'));
      await tester.pumpAndSettle();
      expect(shown(tester).toCode(), suggestion.toCode());
      expect(field(tester).controller!.text, toHex(accepted.first));
      expect(find.text('4 of 4'), findsOneWidget);

      tester.widget<Slider>(find.byType(Slider)).onChanged!(0.1);
      await tester.pumpAndSettle();
      final adjusted = shown(tester).paletteOverride!;
      expect(adjusted.first.h, accepted.first.h);
      expect(adjusted.first.l, lessThan(accepted.first.l));
      expect(adjusted.skip(1).map(toHex), accepted.skip(1).map(toHex));
    });

    testWidgets('One hue keeps its swatches apart at maximum pastel', (
      tester,
    ) async {
      final (_, result) = await openColors(tester);
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Use the One hue palette'));
      await tester.pumpAndSettle();
      final accepted = result.recipe!.paletteOverride!;

      await tester.tap(find.text('host-open'));
      await tester.pumpAndSettle();
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^Color 2:')));
      await tester.pumpAndSettle();
      tester.widget<Slider>(find.byType(Slider)).onChanged!(1);
      await tester.pumpAndSettle();

      final adjusted = shown(tester).paletteOverride!;
      expect(adjusted, hasLength(3));
      expect(adjusted.last, same(accepted.last));
      for (var i = 0; i < adjusted.length; i++) {
        for (var j = i + 1; j < adjusted.length; j++) {
          expect(
            adjusted[i].toLab().distanceSquared(adjusted[j].toLab()),
            greaterThanOrEqualTo(0.04 * 0.04),
            reason: 'swatches $i and $j',
          );
        }
      }
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      expect(result.recipe!.paletteOverride, adjusted);
    });

    testWidgets('Change goes back to pick another color', (tester) async {
      await openColors(tester);
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionsScreen), findsNothing);
      expect(find.byType(ColorsScreen), findsOneWidget);
    });

    testWidgets('Use buttons have a name of their own for screen readers', (
      tester,
    ) async {
      await openColors(tester);
      final handle = tester.ensureSemantics();
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Use the One hue palette'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a palette idea is blocked while the code is invalid', (
      tester,
    ) async {
      await openColors(tester);
      await tester.enterText(find.byType(TextField), 'nope');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Palette ideas'));
      await tester.pumpAndSettle();
      expect(find.byType(SuggestionsScreen), findsNothing);
    });
  });

  testWidgets('everything is in Spanish when the app is', (tester) async {
    await openColors(
      tester,
      settings: (s) => s.copyWith(language: AppLanguage.es),
    );
    expect(find.text('De 1 a 4 colores'), findsOneWidget);
    expect(find.text('Desde una foto'), findsOneWidget);
    expect(find.text('Ideas de paleta'), findsOneWidget);
    expect(find.text('Usar estos 3 colores'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(
      find.text('Eso no es un color. Prueba #D56AA4 o 213, 106, 164.'),
      findsOneWidget,
    );
  });

  testWidgets('large text fits without cutting anything', (tester) async {
    await openColors(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    final use = tester.getRect(find.text('Use these 3 colors'));
    expect(use.left, greaterThanOrEqualTo(0));
    expect(use.right, lessThanOrEqualTo(390));
    // The long error also fits at 1.3x.
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // And the whole card scrolls: the button can always be reached.
    await tester.ensureVisible(find.text('Use these 3 colors'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('touch targets are at least 44 px', (tester) async {
    await openColors(tester);
    final handle = tester.ensureSemantics();
    for (final label in ['Pick on the color wheel', 'Back']) {
      final size = tester.getSize(find.bySemanticsLabel(label));
      expect(size.width, greaterThanOrEqualTo(44), reason: label);
      expect(size.height, greaterThanOrEqualTo(44), reason: label);
    }
    for (final label in ['From a photo', 'Palette ideas']) {
      final size = tester.getSize(find.text(label).first);
      expect(size.height, lessThan(44)); // The text; the button is larger.
    }
    final button = tester.getSize(
      find
          .ancestor(
            of: find.text('From a photo'),
            matching: find.byType(ConstrainedBox),
          )
          .first,
    );
    expect(button.height, greaterThanOrEqualTo(44));
    handle.dispose();
  });

  group('review fixes', () {
    testWidgets('the screen reader can remove a color and open the wheel', (
      tester,
    ) async {
      await openColors(tester);
      final handle = tester.ensureSemantics();
      tester.semantics.tap(find.semantics.byLabel('Pick on the color wheel'));
      await tester.pumpAndSettle();
      expect(find.text('Color wheel'), findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('Use this color'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 4'), findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Remove color')));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      tester.semantics.tap(find.semantics.byLabel('Add a color'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 4'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('both halves of a slot are painted across its whole width', (
      tester,
    ) async {
      await openColors(tester);
      final handle = tester.ensureSemantics();
      final halves = find.descendant(
        of: find.bySemanticsLabel(RegExp('^Color 1:')),
        matching: find.byType(ColoredBox),
      );
      expect(halves, findsNWidgets(2));
      for (final half in halves.evaluate()) {
        final size = tester.getSize(find.byElementPredicate((e) => e == half));
        expect(size.width, greaterThan(40));
        expect(size.height, greaterThan(15));
      }
      handle.dispose();
    });

    testWidgets('with the keyboard up the card shrinks and nothing overflows', (
      tester,
    ) async {
      await openColors(tester, textScale: 1.3);
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byType(PBottomCard));
      // 844 logical px high, 300 of them taken by the keyboard.
      expect(card.bottom, lessThanOrEqualTo(844 - 300 + 0.5));
      expect(card.top, greaterThanOrEqualTo(0));
    });

    testWidgets(
      'a photo that arrives after another color was chosen is dropped',
      (tester) async {
        final photos = ScriptedPhotoColors(color: fromRgb(79, 179, 193));
        photos.gate = Completer<void>();
        await openColors(tester, photos: photos);
        final handle = tester.ensureSemantics();
        final image = await makePhoto(tester);
        photos.image = image;
        final first = field(tester).controller!.text;
        await tester.tap(find.text('From a photo'));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel(RegExp('^Color 2:')));
        await tester.pumpAndSettle();
        final second = field(tester).controller!.text;
        photos.gate!.complete();
        await tester.pumpAndSettle();
        // No picker opened, nothing changed, and the photo was let go.
        expect(find.byType(PhotoPickScreen), findsNothing);
        expect(field(tester).controller!.text, second);
        expect(second, isNot(first));
        expect(image.debugDisposed, isTrue);
        handle.dispose();
      },
    );

    testWidgets('a photo that arrives after the screen closed is let go', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors();
      photos.gate = Completer<void>();
      await openColors(tester, photos: photos);
      final handle = tester.ensureSemantics();
      final image = await makePhoto(tester);
      photos.image = image;
      await tester.tap(find.text('From a photo'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ColorsScreen), findsNothing);
      photos.gate!.complete();
      await tester.pumpAndSettle();
      expect(image.debugDisposed, isTrue);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('a photo that arrives while the screen is leaving is let go', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors();
      photos.gate = Completer<void>();
      await openColors(tester, photos: photos);
      final handle = tester.ensureSemantics();
      final image = await makePhoto(tester);
      photos.image = image;
      await tester.tap(find.text('From a photo'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Back'));
      // Half way through the exit transition: still mounted.
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.byType(ColorsScreen), findsOneWidget);
      photos.gate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.byType(PhotoPickScreen), findsNothing);
      await tester.pumpAndSettle();
      expect(image.debugDisposed, isTrue);
      expect(find.byType(PhotoPickScreen), findsNothing);
      handle.dispose();
    });

    testWidgets('a photo that arrives under the color wheel is let go', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors();
      photos.gate = Completer<void>();
      await openColors(tester, photos: photos);
      final handle = tester.ensureSemantics();
      final image = await makePhoto(tester);
      photos.image = image;
      await tester.tap(find.text('From a photo'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Pick on the color wheel'));
      await tester.pumpAndSettle();
      photos.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(find.text('Color wheel'), findsOneWidget);
      expect(image.debugDisposed, isTrue);
      handle.dispose();
    });

    testWidgets('a failed photo does not blame another color', (tester) async {
      final photos = ScriptedPhotoColors(error: StateError('bad photo'));
      photos.gate = Completer<void>();
      await openColors(tester, photos: photos);
      final handle = tester.ensureSemantics();
      await tester.tap(find.text('From a photo'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel(RegExp('^Color 2:')));
      await tester.pumpAndSettle();
      photos.gate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining("That photo couldn't be opened"),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('the pastel level is spoken in the format of the language', (
      tester,
    ) async {
      await openColors(
        tester,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      final handle = tester.ensureSemantics();
      final node = find.semantics.byValue(RegExp('%')).evaluate().single;
      expect(node.value, contains(' %'));
      handle.dispose();
    });
  });

  group('1.1.0: the iOS QA fixes', () {
    PBottomCard cardWidget(WidgetTester tester) =>
        tester.widget<PBottomCard>(find.byType(PBottomCard));
    Rect cardRect(WidgetTester tester) => tester.getRect(
      find.descendant(
        of: find.byType(PBottomCard),
        matching: find.byType(PCard),
      ),
    );

    testWidgets('the preview tag has the same margin on both sides', (
      tester,
    ) async {
      await openColors(tester);
      final tag = tester.getRect(find.byType(PTag));
      final card = cardRect(tester);
      expect(cardWidget(tester), isNotNull);
      expect(tag.left, card.left);
      // What is left of the tag is its own width, never the whole row: it
      // does not run to the right edge.
      expect(tag.right, lessThan(card.right - 40));
      expect(card.left, 390 - card.right);
      // The same on a wide screen, where the card is centered.
      tester.view.physicalSize = const Size(2700, 2700);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(PTag)).left, cardRect(tester).left);
    });

    testWidgets('the tag stays inside the card with large text, in Spanish', (
      tester,
    ) async {
      await openColors(
        tester,
        textScale: 2,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      final tag = tester.getRect(find.byType(PTag));
      final card = cardRect(tester);
      expect(tag.left, card.left);
      expect(tag.right, lessThanOrEqualTo(card.right));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'with the keyboard up the tag never goes under the status bar',
      (tester) async {
        await openColors(tester);
        // An iPhone with a Dynamic Island: 59 px of status bar, 336 px of keyboard.
        tester.view.padding = const FakeViewPadding(top: 177, bottom: 102);
        tester.view.viewPadding = const FakeViewPadding(top: 177, bottom: 102);
        tester.view.viewInsets = const FakeViewPadding(bottom: 1008);
        addTearDown(() {
          tester.view.resetPadding();
          tester.view.resetViewPadding();
          tester.view.resetViewInsets();
        });
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final tag = tester.getRect(find.byType(PTag));
        final header = tester.getRect(find.byType(PScreenHeader));
        expect(tag.top, greaterThanOrEqualTo(header.bottom));
        expect(header.top, greaterThanOrEqualTo(59));
        // And the card ends above the keyboard.
        expect(cardRect(tester).bottom, lessThanOrEqualTo(844 - 336));
      },
    );

    testWidgets('a half-typed RGB is not shown as hex', (tester) async {
      final recipe = Recipe(seed: 12);
      await openColors(tester, recipe: recipe);
      final before = field(tester).controller!.text;
      for (final text in ['2', '20', '200', '200,', '200, 180', '200,180,']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        expect(
          find.text("That isn't a color. Try #D56AA4 or 213, 106, 164."),
          findsNothing,
          reason: text,
        );
        // The first color is still the one it was: nothing from `#220000`.
        expect(shown(tester), same(recipe), reason: text);
        expect(
          find.bySemanticsLabel(RegExp('^Color 1: $before,')),
          findsOneWidget,
          reason: text,
        );
        // And it cannot be confirmed with a color nobody finished.
        expect(
          tester
              .widget<PButton>(
                find.widgetWithText(PButton, 'Use these 3 colors'),
              )
              .onPressed,
          isNull,
          reason: text,
        );
      }
      await tester.enterText(find.byType(TextField), '200,180,255');
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('^Color 1: #C8B4FF,')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<PButton>(find.widgetWithText(PButton, 'Use these 3 colors'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a hex with its # is read at once, and Done settles digits', (
      tester,
    ) async {
      await openColors(tester);
      final handle = tester.ensureSemantics();
      await tester.enterText(find.byType(TextField), '#abc');
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('^Color 1: #AABBCC,')),
        findsOneWidget,
      );
      // 123 might be the start of an RGB: the color stays where it was.
      await tester.enterText(find.byType(TextField), '123');
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp('^Color 1: #AABBCC,')),
        findsOneWidget,
      );
      // Done: now it is the hex it can be.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(field(tester).controller!.text, '#112233');
      expect(
        find.bySemanticsLabel(RegExp('^Color 1: #112233,')),
        findsOneWidget,
      );
      // Done on something that is not a color says so.
      await tester.enterText(find.byType(TextField), '200,');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(
        find.text("That isn't a color. Try #D56AA4 or 213, 106, 164."),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the wheel keeps a nearly vertical drag, the sheet stays put', (
      tester,
    ) async {
      await openColors(tester);
      await tester.tap(find.bySemanticsLabel('Pick on the color wheel'));
      await tester.pumpAndSettle();
      final wheel = find.byType(ColorWheel);
      final before = tester.getTopLeft(wheel);
      final start = tester.getCenter(wheel) + const Offset(60, 0);
      final gesture = await tester.startGesture(start);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 6));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // Still down: the sheet has not followed the finger.
      expect(tester.getTopLeft(wheel), before);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Color wheel'), findsOneWidget);
      expect(tester.getTopLeft(wheel), before);
      await tester.tap(find.text('Use this color'));
      await tester.pumpAndSettle();
      // The marker followed the finger down the wheel: from hue 0 to about 45.
      final hue = parseUserColor(field(tester).controller!.text)!.h;
      expect(hue, inInclusiveRange(30, 60));
    });
  });

  group('1.1.0: the dropper without aiming', () {
    final colors = [
      fromRgb(244, 167, 167),
      fromRgb(168, 235, 184),
      fromRgb(120, 160, 230),
    ];

    void expectSwatch(WidgetTester tester, int n, {required bool selected}) {
      final flags = tester
          .getSemantics(find.bySemanticsLabel(RegExp('^Swatch $n of 3')))
          .flagsCollection;
      expect(flags.isButton, isTrue, reason: 'swatch $n');
      expect(
        flags.isSelected,
        selected ? ui.Tristate.isTrue : ui.Tristate.isFalse,
        reason: 'swatch $n',
      );
    }

    Future<(ScriptedPhotoColors, SemanticsHandle)> openPhoto(
      WidgetTester tester, {
      List<OkLch>? dominant,
    }) async {
      final photos = ScriptedPhotoColors(
        color: fromRgb(79, 179, 193),
        dominant: dominant ?? colors,
      );
      await openColors(tester, photos: photos);
      photos.image = await makePhoto(tester);
      final handle = tester.ensureSemantics();
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsOneWidget);
      return (photos, handle);
    }

    testWidgets('every swatch says its color and its HEX', (tester) async {
      final (_, handle) = await openPhoto(tester);
      expect(find.text('Colors in your photo'), findsOneWidget);
      for (final (i, color) in colors.indexed) {
        final node = find.semantics.byLabel(
          RegExp('^Swatch ${i + 1} of 3: [a-z ]+, ${toHex(color)}\$'),
        );
        expect(node, findsOneWidget, reason: toHex(color));
        expectSwatch(tester, i + 1, selected: false);
        final size = tester.getSize(find.byKey(ValueKey('photo-swatch-$i')));
        expect(size.shortestSide, greaterThanOrEqualTo(44));
      }
      handle.dispose();
    });

    testWidgets('a screen reader picks a swatch and hears the color chosen', (
      tester,
    ) async {
      final (_, handle) = await openPhoto(tester);
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Swatch 2 of 3')));
      await tester.pumpAndSettle();
      // The palette strip says it has the color, and how to remove it.
      final chosen = find.semantics.byLabel(
        RegExp('^Remove color 1: [a-z ]+, ${toHex(colors[1])}\$'),
      );
      expect(chosen, findsOneWidget);
      expectSwatch(tester, 2, selected: true);
      expectSwatch(tester, 1, selected: false);
      await tester.tap(find.text('Use this palette'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(field(tester).controller!.text, toHex(colors[1]));
      handle.dispose();
    });

    testWidgets('the keyboard reaches a swatch and Enter picks it', (
      tester,
    ) async {
      final (_, handle) = await openPhoto(tester);
      bool onSwatch(int i) {
        final focus = FocusManager.instance.primaryFocus?.context;
        var found = false;
        focus?.visitAncestorElements((element) {
          if (element.widget.key == ValueKey('photo-swatch-$i')) found = true;
          return !found;
        });
        return found;
      }

      var tabs = 0;
      while (!onSwatch(0) && tabs++ < 12) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(onSwatch(0), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(onSwatch(1), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this palette'));
      await tester.pumpAndSettle();
      expect(field(tester).controller!.text, toHex(colors[1]));
      handle.dispose();
    });

    testWidgets('touching the photo shows a lens and keeps the swatch chosen', (
      tester,
    ) async {
      final (_, handle) = await openPhoto(tester);
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Swatch 1 of 3')));
      await tester.pumpAndSettle();
      expect(find.byType(RawMagnifier), findsNothing);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PhotoPickScreen)),
      );
      await tester.pump();
      expect(find.byType(RawMagnifier), findsOneWidget);
      await gesture.moveBy(const Offset(12, 8));
      await tester.pump();
      expect(find.byType(RawMagnifier), findsOneWidget);
      // The marker hides under the lens, or the lens would magnify it.
      final marker = find.descendant(
        of: find.byType(PhotoPickScreen),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).shape == BoxShape.circle &&
              (widget.decoration as BoxDecoration).border ==
                  Border.all(color: const Color(0xFFFFFFFF), width: 3),
        ),
      );
      expect(marker, findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(RawMagnifier), findsNothing);
      expect(marker, findsOneWidget);
      // The swatch is still in the palette: the photo only offers a color.
      expectSwatch(tester, 1, selected: true);
      expect(
        find.semantics.byLabel(
          RegExp('^Chosen color: [a-z ]+, ${toHex(fromRgb(79, 179, 193))}\$'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a photo with no main colors has no swatch row', (
      tester,
    ) async {
      final (_, handle) = await openPhoto(tester, dominant: const []);
      expect(find.text('Colors in your photo'), findsNothing);
      expect(find.byKey(const ValueKey('photo-swatch-0')), findsNothing);
      handle.dispose();
    });

    testWidgets('the swatches fit large text and a narrow phone', (
      tester,
    ) async {
      useViewport(tester, const Size(320, 640), textScale: 1.6);
      final photos = ScriptedPhotoColors(dominant: [...colors, ...colors]);
      final harness = await openHarness(tester, photos: photos);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: PhotoPickScreen(image: await makePhoto(tester), source: photos),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('photo-swatch-5')), findsOneWidget);
    });
  });

  group('1.1.0: a photo that is only in iCloud', () {
    Future<void> failWith(WidgetTester tester, Object error) async {
      final photos = ScriptedPhotoColors(error: error);
      await openColors(tester, photos: photos);
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
    }

    testWidgets('the cloud failure of the iOS picker has its own message', (
      tester,
    ) async {
      await failWith(
        tester,
        PlatformException(
          code: 'invalid_image',
          message: 'Cannot load representation of type public.image',
          details: 'CloudPhotoLibraryErrorDomain',
        ),
      );
      expect(
        find.text(
          "That photo is in iCloud and couldn't be downloaded. Check your connection or pick another.",
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining("That photo couldn't be opened"),
        findsNothing,
      );
    });

    testWidgets('any other failure keeps the general message', (tester) async {
      await failWith(
        tester,
        PlatformException(code: 'invalid_image', message: 'Could not save.'),
      );
      expect(
        find.textContaining("That photo couldn't be opened"),
        findsOneWidget,
      );
      expect(find.textContaining('iCloud'), findsNothing);
      // The general one still points at the cloud as a possible reason.
      expect(find.textContaining('cloud'), findsOneWidget);
    });

    testWidgets('in Spanish it says what the QA asked for', (tester) async {
      final photos = ScriptedPhotoColors(
        error: PlatformException(
          code: 'invalid_image',
          details: 'CloudPhotoLibraryErrorDomain',
        ),
      );
      await openColors(
        tester,
        photos: photos,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      await tester.tap(find.text('Desde una foto'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Esa foto está en iCloud y no se pudo descargar. Prueba con conexión o elige otra.',
        ),
        findsOneWidget,
      );
    });
  });

  group('1.1.0 review: large text, focus and leftovers', () {
    final colors = [
      fromRgb(244, 167, 167),
      fromRgb(168, 235, 184),
      fromRgb(250, 250, 240),
      fromRgb(10, 10, 20),
    ];

    testWidgets('the header and the preview tag never overlap at 200 %', (
      tester,
    ) async {
      await openColors(
        tester,
        textScale: 2,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      expect(tester.takeException(), isNull);
      final header = tester.getRect(find.byType(PScreenHeader));
      final tag = tester.getRect(find.byType(PTag));
      expect(tag.top, greaterThanOrEqualTo(header.bottom));
      // And with the keyboard up as well.
      tester.view.padding = const FakeViewPadding(top: 177, bottom: 102);
      tester.view.viewPadding = const FakeViewPadding(top: 177, bottom: 102);
      tester.view.viewInsets = const FakeViewPadding(bottom: 1008);
      addTearDown(() {
        tester.view.resetPadding();
        tester.view.resetViewPadding();
        tester.view.resetViewInsets();
      });
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(PTag)).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(PScreenHeader)).bottom),
      );
    });

    for (final language in [AppLanguage.en, AppLanguage.es]) {
      testWidgets('the photo screen fits 360 x 640 at 200 % in $language', (
        tester,
      ) async {
        useViewport(tester, const Size(360, 640), textScale: 2);
        final photos = ScriptedPhotoColors(dominant: [...colors, ...colors]);
        final harness = await openHarness(
          tester,
          photos: photos,
          settings: (s) => s.copyWith(language: language),
        );
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: PhotoPickScreen(
              image: await makePhoto(tester),
              source: photos,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The card has a ceiling, so the photo keeps room to be touched.
        final card = tester.getRect(find.byType(PCard));
        expect(card.height, lessThanOrEqualTo(640 * 0.5 + 0.5));
        final photo = tester.getRect(find.byType(RawImage));
        expect(photo.height, greaterThan(60));
        // What does not fit is one scroll away, buttons included.
        final use = find.byType(PButton).last;
        await tester.ensureVisible(use);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rect = tester.getRect(use);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        // Stacked: the main button is above Cancel.
        final buttons = tester.widgetList<PButton>(find.byType(PButton));
        expect(buttons.length, 2);
        expect(
          tester.getTopLeft(find.byType(PButton).first).dy,
          lessThan(tester.getTopLeft(find.byType(PButton).last).dy),
        );
        expect(buttons.first.primary, isTrue);
      });
    }

    testWidgets('the hint only talks about swatches when there are some', (
      tester,
    ) async {
      useViewport(tester, const Size(390, 844));
      Future<void> open(List<OkLch> dominant) async {
        await tester.pumpWidget(const SizedBox()); // a fresh screen
        final photos = ScriptedPhotoColors(dominant: dominant);
        final harness = await openHarness(tester, photos: photos);
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: PhotoPickScreen(
              image: await makePhoto(tester),
              source: photos,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open(const []);
      expect(
        find.text('Tap or drag over your photo, then add the color.'),
        findsOneWidget,
      );
      await open(colors);
      expect(
        find.text('Tap the photo and add the color, or choose a swatch.'),
        findsOneWidget,
      );
    });

    testWidgets('a swatch is focusable and says so to the screen reader', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors(dominant: colors);
      useViewport(tester, const Size(390, 844));
      final handle = tester.ensureSemantics();
      final harness = await openHarness(tester, photos: photos);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: PhotoPickScreen(image: await makePhoto(tester), source: photos),
        ),
      );
      await tester.pumpAndSettle();
      Finder swatch(int n) =>
          find.bySemanticsLabel(RegExp('^Swatch $n of ${colors.length}'));
      expect(
        tester.getSemantics(swatch(1)).flagsCollection.isFocused,
        ui.Tristate.isFalse,
      );
      var tabs = 0;
      while (tabs++ < 12 &&
          tester.getSemantics(swatch(1)).flagsCollection.isFocused !=
              ui.Tristate.isTrue) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      final flags = tester.getSemantics(swatch(1)).flagsCollection;
      expect(flags.isFocused, ui.Tristate.isTrue);
      expect(flags.isButton, isTrue);
      expect(tester.getSemantics(swatch(1)).label, contains('#F4A7A7'));
      // The ring is drawn outside the swatch, on the card, not over its color.
      final ring = find.descendant(
        of: find.byKey(const ValueKey('photo-swatch-0')),
        matching: find.byType(DecoratedBox),
      );
      final box = tester.getRect(find.byKey(const ValueKey('photo-swatch-0')));
      expect(
        ring.evaluate().any(
          (e) => tester.getRect(find.byWidget(e.widget)).width > box.width,
        ),
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('the iCloud message goes away with the next change', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors(
        error: PlatformException(
          code: 'invalid_image',
          details: 'CloudPhotoLibraryErrorDomain',
        ),
      );
      await openColors(tester, photos: photos);
      const message =
          "That photo is in iCloud and couldn't be downloaded. Check your connection or pick another.";
      for (final change in [
        () => tester.tap(find.bySemanticsLabel(RegExp('^Color 2:'))),
        () => tester.tap(find.bySemanticsLabel('Add a color')),
        () => tester.tap(find.bySemanticsLabel(RegExp('^Remove color'))),
        () => tester.enterText(find.byType(TextField), '#FFAA00'),
      ]) {
        final handle = tester.ensureSemantics();
        await tester.tap(find.text('From a photo'));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        await change();
        await tester.pumpAndSettle();
        expect(find.text(message), findsNothing);
        handle.dispose();
      }
    });
  });

  group('1.3.0: a whole palette from one photo', () {
    final pool = [
      fromRgb(244, 167, 167),
      fromRgb(168, 235, 184),
      fromRgb(120, 160, 230),
      fromRgb(250, 220, 140),
      fromRgb(200, 160, 230),
    ];

    Future<(ScriptedPhotoColors, _Result, SemanticsHandle)> openPhoto(
      WidgetTester tester, {
      List<OkLch>? dominant,
      OkLch Function(double x, double y)? sampler,
    }) async {
      final photos = ScriptedPhotoColors(
        dominant: dominant ?? pool,
        sampler: sampler,
      );
      final (_, result) = await openColors(tester, photos: photos);
      photos.image = await makePhoto(tester);
      final handle = tester.ensureSemantics();
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsOneWidget);
      return (photos, result, handle);
    }

    Future<void> swatch(WidgetTester tester, int n, {int of = 5}) async {
      tester.semantics.tap(find.semantics.byLabel(RegExp('^Swatch $n of $of')));
      await tester.pumpAndSettle();
    }

    Finder palette(int n) => find.byKey(ValueKey('photo-palette-${n - 1}'));

    Future<void> use(WidgetTester tester) async {
      await tester.tap(find.text('Use this palette'));
      await tester.pumpAndSettle();
    }

    Future<void> touch(WidgetTester tester, Offset at) async {
      await tester.tapAt(at);
      await tester.pumpAndSettle();
    }

    test('the strip holds as many colors as «Your colors»', () {
      expect(PhotoPickScreen.maxColors, ColorsScreen.maxColors);
    });

    testWidgets('three swatches come back as three colors, in order', (
      tester,
    ) async {
      final (_, result, handle) = await openPhoto(tester);
      expect(find.text('0 of 4'), findsOneWidget);
      for (final n in [3, 1, 4]) {
        await swatch(tester, n);
      }
      expect(find.text('3 of 4'), findsOneWidget);
      await use(tester);
      expect(find.byType(PhotoPickScreen), findsNothing);
      // They replace the palette: the new ones, at the usual pastel level.
      expect(find.text('3 of 4'), findsOneWidget);
      expect(field(tester).controller!.text, toHex(pool[2]));
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      expect(result.edits!.colors.map(toHex), [
        toHex(pool[2]),
        toHex(pool[0]),
        toHex(pool[3]),
      ]);
      expect(result.edits!.levels, [
        ColorsScreen.defaultPastel,
        ColorsScreen.defaultPastel,
        ColorsScreen.defaultPastel,
      ]);
      handle.dispose();
    });

    testWidgets('two colors replace a palette of three', (tester) async {
      final (_, result, handle) = await openPhoto(tester);
      await swatch(tester, 2);
      await swatch(tester, 5);
      await use(tester);
      expect(find.text('2 of 4'), findsOneWidget);
      expect(find.text('Use these 2 colors'), findsOneWidget);
      await tester.tap(find.text('Use these 2 colors'));
      await tester.pumpAndSettle();
      expect(result.edits!.colors.map(toHex), [toHex(pool[1]), toHex(pool[4])]);
      handle.dispose();
    });

    testWidgets('one color goes into the slot being edited, as before', (
      tester,
    ) async {
      final (_, result, handle) = await openPhoto(tester);
      await swatch(tester, 2);
      await use(tester);
      expect(find.text('3 of 4'), findsOneWidget);
      expect(field(tester).controller!.text, toHex(pool[1]));
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      final colors = result.edits!.colors;
      expect(colors, hasLength(3));
      expect(toHex(colors.first), toHex(pool[1]));
      handle.dispose();
    });

    testWidgets('a color of the strip is removed with a tap', (tester) async {
      final (_, result, handle) = await openPhoto(tester);
      for (final n in [1, 2, 3]) {
        await swatch(tester, n);
      }
      expect(find.text('3 of 4'), findsOneWidget);
      // The strip says what a tap does, for the screen reader too.
      expect(
        find.semantics.byLabel(
          RegExp('^Remove color 2: [a-z ]+, ${toHex(pool[1])}\$'),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(palette(2)).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(palette(2));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      expect(palette(3), findsNothing);
      // Its swatch is free again.
      final flags = tester
          .getSemantics(find.bySemanticsLabel(RegExp('^Swatch 2 of 5')))
          .flagsCollection;
      expect(flags.isSelected, ui.Tristate.isFalse);
      await use(tester);
      await tester.tap(find.text('Use these 2 colors'));
      await tester.pumpAndSettle();
      expect(result.edits!.colors.map(toHex), [toHex(pool[0]), toHex(pool[2])]);
      handle.dispose();
    });

    testWidgets('a swatch tapped again leaves the palette', (tester) async {
      final (_, _, handle) = await openPhoto(tester);
      await swatch(tester, 1);
      expect(find.text('1 of 4'), findsOneWidget);
      await swatch(tester, 1);
      expect(find.text('0 of 4'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('nothing chosen, nothing to use', (tester) async {
      final (_, _, handle) = await openPhoto(tester);
      final button = tester.widget<PButton>(
        find.widgetWithText(PButton, 'Use this palette'),
      );
      expect(button.onPressed, isNull);
      await swatch(tester, 1);
      expect(
        tester
            .widget<PButton>(find.widgetWithText(PButton, 'Use this palette'))
            .onPressed,
        isNotNull,
      );
      handle.dispose();
    });

    testWidgets('four is the limit: the rest wait until one is removed', (
      tester,
    ) async {
      final (photos, result, handle) = await openPhoto(
        tester,
        sampler: (x, y) => x < .5 ? pool[0] : fromRgb(30, 60, 90),
      );
      for (final n in [1, 2, 3, 4]) {
        await swatch(tester, n);
      }
      expect(find.text('4 of 4'), findsOneWidget);
      // The fifth cannot be added, and says why.
      final fifth = tester
          .getSemantics(find.bySemanticsLabel(RegExp('^Swatch 5 of 5')))
          .flagsCollection;
      expect(fifth.isEnabled, ui.Tristate.isFalse);
      await tester.tap(find.byKey(const ValueKey('photo-swatch-4')));
      await tester.pumpAndSettle();
      expect(find.text('4 of 4'), findsOneWidget);
      expect(palette(5), findsNothing);
      expect(
        find.text('Your palette is full. Tap one of its colors to remove it.'),
        findsOneWidget,
      );
      // Nor can the dropper: its button is off.
      final box = tester.getRect(find.byType(RawImage));
      await touch(tester, box.centerRight - const Offset(4, 0));
      expect(photos.samples, isNotEmpty);
      final add = tester.widget<PButton>(find.widgetWithText(PButton, 'Add'));
      expect(add.onPressed, isNull);
      // Removing one frees the slot.
      await tester.tap(palette(1));
      await tester.pumpAndSettle();
      expect(find.text('3 of 4'), findsOneWidget);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Add')).onPressed,
        isNotNull,
      );
      await tester.tap(find.widgetWithText(PButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('4 of 4'), findsOneWidget);
      await use(tester);
      await tester.tap(find.text('Use these 4 colors'));
      await tester.pumpAndSettle();
      expect(result.edits!.colors, hasLength(4));
      handle.dispose();
    });

    testWidgets('the dropper adds the colors of different spots', (
      tester,
    ) async {
      final (photos, result, handle) = await openPhoto(
        tester,
        dominant: const [],
        sampler: (x, y) => x < .5 ? pool[0] : pool[2],
      );
      final box = tester.getRect(find.byType(RawImage));
      await touch(tester, box.centerLeft + const Offset(4, 0));
      expect(photos.samples.last.x, lessThan(.5));
      await tester.tap(find.widgetWithText(PButton, 'Add'));
      await tester.pumpAndSettle();
      // The same color cannot be added twice.
      expect(find.text('Added'), findsOneWidget);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Added')).onPressed,
        isNull,
      );
      expect(find.text('1 of 4'), findsOneWidget);
      await touch(tester, box.centerRight - const Offset(4, 0));
      expect(photos.samples.last.x, greaterThan(.5));
      await tester.tap(find.widgetWithText(PButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 4'), findsOneWidget);
      await use(tester);
      await tester.tap(find.text('Use these 2 colors'));
      await tester.pumpAndSettle();
      expect(result.edits!.colors.map(toHex), [toHex(pool[0]), toHex(pool[2])]);
      handle.dispose();
    });

    testWidgets('a swatch and a spot with the same color are one color', (
      tester,
    ) async {
      final (_, _, handle) = await openPhoto(
        tester,
        sampler: (x, y) => pool[0],
      );
      await swatch(tester, 1);
      await touch(tester, tester.getCenter(find.byType(RawImage)));
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('1 of 4'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('cancelling after choosing changes nothing', (tester) async {
      final (_, result, handle) = await openPhoto(tester);
      await swatch(tester, 1);
      await swatch(tester, 2);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      // Colors picked and not used: it asks before throwing them away.
      expect(find.byType(PhotoPickScreen), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(find.text('3 of 4'), findsOneWidget);
      expect(
        field(tester).controller!.text,
        toHex(Recipe(seed: 12).effectivePalette.first),
      );
      expect(result.edits, isNull);
      handle.dispose();
    });

    testWidgets('the photo is let go when the palette is confirmed', (
      tester,
    ) async {
      final photos = ScriptedPhotoColors(dominant: pool);
      await openColors(tester, photos: photos);
      final image = await makePhoto(tester);
      photos.image = image;
      await tester.tap(find.text('From a photo'));
      await tester.pumpAndSettle();
      await swatch(tester, 1);
      await swatch(tester, 2);
      await use(tester);
      expect(find.byType(PhotoPickScreen), findsNothing);
      expect(image.debugDisposed, isTrue);
    });

    for (final language in [AppLanguage.en, AppLanguage.es]) {
      testWidgets(
        'the lens stays whole over a short photo at 200 % in ${language.name}',
        (tester) async {
          const screen = Size(360, 640);
          useViewport(tester, screen, textScale: 2);
          // The system bars: a status bar and a gesture area.
          const bars = FakeViewPadding(top: 72, bottom: 102);
          tester.view.padding = bars;
          tester.view.viewPadding = bars;
          addTearDown(() {
            tester.view.resetPadding();
            tester.view.resetViewPadding();
          });
          final photos = ScriptedPhotoColors(dominant: [...pool, ...pool]);
          final harness = await openHarness(
            tester,
            photos: photos,
            settings: (s) => s.copyWith(language: language),
          );
          await tester.pumpWidget(
            TestApp(
              harness: harness,
              home: PhotoPickScreen(
                image: await makePhoto(tester),
                source: photos,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final photo = tester.getRect(find.byType(RawImage));
          // The case of the review: too little photo for a lens above the
          // finger (84) and a lens below it, inside the photo.
          expect(photo.height, lessThan(132));
          expect(photo.height, greaterThan(40));

          final lensFinder = find.byKey(const ValueKey('photo-magnifier'));
          final visible = Rect.fromLTRB(
            0,
            24,
            screen.width,
            screen.height - 34,
          );
          void expectWhole(Offset finger, String where) {
            expect(lensFinder, findsOneWidget, reason: where);
            final lens = tester.getRect(lensFinder);
            expect(lens.size, const Size.square(96), reason: where);
            expect(
              visible.expandToInclude(lens),
              visible,
              reason: '$where: the lens $lens is cut by the screen or its bars',
            );
            // No layer between the lens and the screen can cut it.
            final holder = tester.getRect(
              find.ancestor(of: lensFinder, matching: find.byType(Stack)).first,
            );
            expect(holder.expandToInclude(lens), holder, reason: where);
            // It still looks at the finger.
            final magnifier = tester.widget<RawMagnifier>(
              find.byType(RawMagnifier),
            );
            expect(
              lens.center + magnifier.focalPointOffset,
              offsetMoreOrLessEquals(finger, epsilon: 0.01),
              reason: where,
            );
          }

          for (final (name, at) in [
            ('center', photo.center),
            ('top left', photo.topLeft + const Offset(8, 8)),
            ('bottom right', photo.bottomRight - const Offset(8, 8)),
            ('left edge', photo.centerLeft + const Offset(4, 0)),
            ('right edge', photo.centerRight - const Offset(4, 0)),
          ]) {
            final gesture = await tester.startGesture(at);
            await tester.pump();
            expectWhole(at, '$name, down');
            final toward = photo.center - at;
            final step =
                Offset(toward.dx.sign * 6, toward.dy.sign * 2).dx.abs() < 1
                ? const Offset(6, 0)
                : Offset(toward.dx.sign * 6, toward.dy.sign * 2);
            await gesture.moveBy(step);
            await tester.pump();
            expectWhole(at + step, '$name, drag');
            await gesture.up();
            await tester.pumpAndSettle();
            expect(lensFinder, findsNothing);
          }
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'a whole palette is confirmed with screen reader actions at 200 % '
        'in ${language.name}',
        (tester) async {
          final photos = ScriptedPhotoColors(dominant: pool);
          final (_, result) = await openColors(
            tester,
            photos: photos,
            textScale: 2,
            settings: (s) => s.copyWith(language: language),
          );
          useViewport(tester, const Size(360, 640), textScale: 2);
          await tester.pumpAndSettle();
          photos.image = await makePhoto(tester);
          final handle = tester.ensureSemantics();
          final es = language == AppLanguage.es;
          await tester.tap(find.text(es ? 'Desde una foto' : 'From a photo'));
          await tester.pumpAndSettle();
          expect(find.byType(PhotoPickScreen), findsOneWidget);

          // Four swatches, in this order, by the actions a screen reader has.
          for (final n in [3, 1, 4, 2]) {
            tester.semantics.tap(
              find.semantics.byLabel(
                RegExp(
                  '^${es ? 'Muestra' : 'Swatch'} $n ${es ? 'de' : 'of'} 5',
                ),
              ),
            );
            await tester.pumpAndSettle();
          }
          expect(find.text(es ? '4 de 4' : '4 of 4'), findsOneWidget);
          tester.semantics.tap(
            find.semantics.byLabel(
              es ? 'Usar esta paleta' : 'Use this palette',
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byType(PhotoPickScreen), findsNothing);
          expect(tester.takeException(), isNull);

          // «Your colors» got the four, in order, and fits at 200 %.
          final order = [pool[2], pool[0], pool[3], pool[1]];
          expect(find.text(es ? '4 de 4' : '4 of 4'), findsOneWidget);
          for (final (i, color) in order.indexed) {
            expect(
              find.bySemanticsLabel(
                RegExp('^Color ${i + 1}: ${toHex(color)},'),
              ),
              findsOneWidget,
            );
          }
          final confirm = find.byType(PButton).last;
          await tester.ensureVisible(confirm);
          await tester.pumpAndSettle();
          expect(tester.getRect(confirm).right, lessThanOrEqualTo(360));
          expect(tester.getRect(confirm).left, greaterThanOrEqualTo(0));
          tester.semantics.tap(
            find.semantics.byLabel(
              es ? 'Usar estos 4 colores' : 'Use these 4 colors',
            ),
          );
          await tester.pumpAndSettle();
          expect(result.edits!.colors.map(toHex), order.map(toHex));
          expect(result.recipe!.paletteOverride, isNotNull);
          expect(tester.takeException(), isNull);
          handle.dispose();
        },
      );
    }

    for (final scale in [1.0, 2.0]) {
      testWidgets('the strip and the buttons fit 360 x 640 at $scale x', (
        tester,
      ) async {
        useViewport(tester, const Size(360, 640), textScale: scale);
        final photos = ScriptedPhotoColors(dominant: pool);
        final harness = await openHarness(tester, photos: photos);
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: PhotoPickScreen(
              image: await makePhoto(tester),
              source: photos,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final handle = tester.ensureSemantics();
        for (final n in [1, 2, 3, 4]) {
          await swatch(tester, n);
        }
        await touch(tester, tester.getCenter(find.byType(RawImage)));
        expect(tester.takeException(), isNull);
        for (final n in [1, 2, 3, 4]) {
          final rect = tester.getRect(palette(n));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(360));
          expect(rect.height, greaterThanOrEqualTo(48));
        }
        expect(tester.getRect(find.byType(RawImage)).height, greaterThan(40));
        final use = find.widgetWithText(PButton, 'Use this palette');
        await tester.ensureVisible(use);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(use).right, lessThanOrEqualTo(360));
        handle.dispose();
      });
    }
  });
}
