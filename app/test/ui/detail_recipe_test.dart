import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/user_color.dart' show toHex;
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/launcher_preview.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

Future<Harness> _openDetail(
  WidgetTester tester,
  Recipe recipe, {
  double textScale = 1,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(tester);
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

const _undo = 'Back to the previous one';

/// The button always has its place (so «Another version» and the checkbox do
/// not move when it is needed); it is on only while there is a step to undo.
Finder _undoButton() => iconButton(_undo);

bool _undoOn(WidgetTester tester) =>
    tester.widget<PIconButton>(_undoButton()).onPressed != null;

Future<void> _anotherVersion(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Another version'));
  await tester.pumpAndSettle();
}

/// Plays the clipboard: what [Clipboard.setData] sends is kept in [text].
final class _Clipboard {
  String? text;
  final calls = <String>[];

  void install(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      if (call.method == 'Clipboard.setData') {
        text = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  }
}

void main() {
  setUpAll(loadBricolage);

  group('Back to the previous one', () {
    testWidgets('is off until «Another version» is used', (tester) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      expect(_undoOn(tester), isFalse);
      expect(
        tester.getSemantics(find.bySemanticsLabel(_undo)),
        matchesSemantics(label: _undo, isButton: true, hasEnabledState: true),
      );
      await _anotherVersion(tester);
      expect(find.semantics.byLabel(_undo), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('brings back the recipe and its palette', (tester) async {
      final original = Recipe(seed: 12);
      await _openDetail(tester, original);
      final semantics = tester.ensureSemantics();
      await _anotherVersion(tester);
      final version = _shown(tester);
      expect(version.variant, 1);
      expect(
        version.effectivePalette.map(toHex),
        isNot(original.effectivePalette.map(toHex)),
      );
      expect(_undoOn(tester), isTrue);

      await tester.tap(_undoButton());
      await tester.pumpAndSettle();
      expect(_shown(tester).toCode(), original.toCode());
      expect(
        _shown(tester).effectivePalette.map(toHex),
        original.effectivePalette.map(toHex),
      );
      expect(find.text('Seed 12'), findsOneWidget);
      // One step only: once back, there is nothing more to go back to.
      expect(_undoOn(tester), isFalse);
      semantics.dispose();
    });

    testWidgets('goes back one step even after several versions', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      await _anotherVersion(tester);
      final first = _shown(tester);
      await _anotherVersion(tester);
      expect(_shown(tester).variant, 2);
      await tester.tap(_undoButton());
      await tester.pumpAndSettle();
      expect(_shown(tester).toCode(), first.toCode());
      semantics.dispose();
    });

    testWidgets('keeps an own palette and the adjustments of the recipe', (
      tester,
    ) async {
      final own = Recipe(
        seed: 12,
        grain: .6,
        paletteOverride: const [
          OkLch(.82, .08, 20),
          OkLch(.86, .07, 200),
          OkLch(.9, .05, 310),
        ],
      );
      await _openDetail(tester, own);
      final semantics = tester.ensureSemantics();
      await _anotherVersion(tester);
      expect(_shown(tester).variant, 1);
      await tester.tap(_undoButton());
      await tester.pumpAndSettle();
      expect(_shown(tester).toCode(), own.toCode());
      expect(_shown(tester).paletteOverride, own.paletteOverride);
      expect(_shown(tester).grain, .6);
      semantics.dispose();
    });

    testWidgets('brings back the edits of «Your colors» too', (tester) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Your colors').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Use these'));
      await tester.pumpAndSettle();
      final edited = _shown(tester);
      expect(edited.paletteOverride, isNotNull);

      await _anotherVersion(tester);
      expect(_shown(tester).variant, edited.variant + 1);
      await tester.tap(_undoButton());
      await tester.pumpAndSettle();
      expect(_shown(tester).toCode(), edited.toCode());

      // The edits are the ones the colors screen opens with again.
      await tester.tap(find.text('Your colors').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '#D56AA4',
      );
      semantics.dispose();
    });

    testWidgets('is dropped by any other change, so it never jumps an edit', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      await _anotherVersion(tester);
      expect(_undoOn(tester), isTrue);

      // A retouch slider.
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      expect(_undoOn(tester), isTrue);
      tester.widget<Slider>(find.byType(Slider).first).onChanged!(.9);
      await tester.pumpAndSettle();
      expect(_undoOn(tester), isFalse);

      // Another version brings it back; a style change drops it.
      await _anotherVersion(tester);
      expect(_undoOn(tester), isTrue);
      await tester.tap(find.text('Style'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pumpAndSettle();
      expect(_undoOn(tester), isFalse);
      semantics.dispose();
    });

    testWidgets('answers the screen reader and fits large text', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12), textScale: 2);
      final semantics = tester.ensureSemantics();
      await _anotherVersion(tester);
      tester.semantics.tap(find.semantics.byLabel(_undo));
      await tester.pumpAndSettle();
      expect(_undoOn(tester), isFalse);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });

  group('Clock and icons light', () {
    LauncherPreview preview(WidgetTester tester) =>
        tester.widget<LauncherPreview>(find.byType(LauncherPreview));

    Color? clockColor(WidgetTester tester) =>
        tester.widget<Text>(find.text('10:10')).style?.color;

    testWidgets('only changes the simulation, not the wallpaper', (
      tester,
    ) async {
      final recipe = Recipe(seed: 12);
      await _openDetail(tester, recipe);
      final semantics = tester.ensureSemantics();
      expect(preview(tester).light, isFalse);
      final dark = clockColor(tester);

      await tester.tap(find.bySemanticsLabel('Clock and icons light'));
      await tester.pumpAndSettle();
      expect(preview(tester).light, isTrue);
      expect(clockColor(tester), const Color(0xFFFFFFFF));
      expect(clockColor(tester), isNot(dark));
      expect(_shown(tester), same(recipe));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Clock and icons light'))
            .flagsCollection
            .isSelected,
        Tristate.isTrue,
      );

      await tester.tap(find.bySemanticsLabel('Clock and icons light'));
      await tester.pumpAndSettle();
      expect(preview(tester).light, isFalse);
      expect(clockColor(tester), dark);
      semantics.dispose();
    });

    testWidgets('is offered only while the preview is on', (tester) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Clock and icons light'), findsOneWidget);
      final eye = tester.getTopLeft(
        find.bySemanticsLabel('Clock and icons preview'),
      );
      await tester.tap(find.bySemanticsLabel('Clock and icons preview'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Clock and icons light'), findsNothing);
      // The eye does not move when the other button goes away.
      expect(
        tester.getTopLeft(find.bySemanticsLabel('Clock and icons preview')),
        eye,
      );
      semantics.dispose();
    });

    testWidgets('the choice is kept while the preview is off and on', (
      tester,
    ) async {
      await _openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Clock and icons light'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Clock and icons preview'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Clock and icons preview'));
      await tester.pumpAndSettle();
      expect(preview(tester).light, isTrue);
      semantics.dispose();
    });
  });

  group('Copy recipe', () {
    Future<void> copy(WidgetTester tester) async {
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy recipe'));
      await tester.pumpAndSettle();
    }

    testWidgets('puts the whole code on the clipboard and says so', (
      tester,
    ) async {
      final clipboard = _Clipboard()..install(tester);
      final recipe = Recipe(seed: 12).anotherVersion(3)!.copyWith(grain: .75);
      await _openDetail(tester, recipe);
      await copy(tester);
      expect(clipboard.text, recipe.toCode());
      expect(Recipe.fromCode(clipboard.text!).toCode(), recipe.toCode());
      expect(find.textContaining('Recipe copied.'), findsOneWidget);
    });

    testWidgets('copies what is on screen after a change, palette included', (
      tester,
    ) async {
      final clipboard = _Clipboard()..install(tester);
      await _openDetail(tester, Recipe(seed: 12));
      await _anotherVersion(tester);
      final version = _shown(tester);
      await copy(tester);
      expect(clipboard.text, version.toCode());
      expect(Recipe.fromCode(clipboard.text!).variant, 1);
    });

    testWidgets('never reads the clipboard', (tester) async {
      final clipboard = _Clipboard()..install(tester);
      await _openDetail(tester, Recipe(seed: 12));
      await copy(tester);
      expect(clipboard.calls.where((c) => c == 'Clipboard.getData'), isEmpty);
    });

    testWidgets('the message goes away when the recipe changes', (
      tester,
    ) async {
      _Clipboard().install(tester);
      await _openDetail(tester, Recipe(seed: 12));
      await copy(tester);
      expect(find.textContaining('Recipe copied.'), findsOneWidget);
      tester.widget<Slider>(find.byType(Slider).first).onChanged!(.2);
      await tester.pumpAndSettle();
      expect(find.textContaining('Recipe copied.'), findsNothing);
    });

    testWidgets('a clipboard that fails says so', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            throw PlatformException(code: 'denied');
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _openDetail(tester, Recipe(seed: 12));
      await copy(tester);
      expect(find.text('The recipe couldn\'t be copied.'), findsOneWidget);
    });

    testWidgets('fits large text', (tester) async {
      _Clipboard().install(tester);
      await _openDetail(tester, Recipe(seed: 12), textScale: 2);
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Copy recipe'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
