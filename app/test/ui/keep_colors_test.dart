import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart' show TerrosaTone;
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/user_color.dart' show toHex;
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import '../support/fake_wallpaper_applier.dart';
import 'harness.dart';

const _keep = 'Keep these colors';
const _another = 'Another version';
const _undo = 'Back to the previous one';

Future<Harness> _open(
  WidgetTester tester,
  Recipe recipe, {
  double textScale = 1,
  FakeWallpaperApplier? applier,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(tester, applier: applier);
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

List<String> _hexes(Recipe recipe) =>
    recipe.effectivePalette.map(toHex).toList();

bool? _checked(WidgetTester tester) {
  final flags = tester
      .getSemantics(find.bySemanticsLabel(_keep))
      .flagsCollection;
  return switch (flags.isChecked) {
    CheckedState.isTrue => true,
    CheckedState.isFalse => false,
    _ => null,
  };
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBricolage);

  group('Keep these colors', () {
    testWidgets('is off for a gallery wallpaper and says so', (tester) async {
      await _open(tester, Recipe(seed: 12));
      final handle = tester.ensureSemantics();
      expect(find.text(_keep), findsOneWidget);
      expect(_checked(tester), isFalse);
      final node = tester.getSemantics(find.bySemanticsLabel(_keep));
      expect(node.hint, contains('Off'));
      handle.dispose();
    });

    testWidgets('is on for an own palette that was reopened', (tester) async {
      final own = Recipe(
        seed: 12,
        paletteOverride: const [OkLch(.82, .08, 20), OkLch(.86, .07, 200)],
      );
      await _open(tester, own);
      final handle = tester.ensureSemantics();
      expect(_checked(tester), isTrue);
      await _tap(tester, _another);
      expect(_hexes(_shown(tester)), _hexes(own));
      handle.dispose();
    });

    // Organico keeps one of two reserved accents next to the palette: both
    // seeds below are drawn, one with each, and neither may change.
    final accents = <TerrosaTone, int>{};
    for (var seed = 1; accents.length < 2; seed++) {
      accents.putIfAbsent(
        Recipe(seed: seed, style: 'organico').effectiveOrganicoAccent!,
        () => seed,
      );
    }
    for (final (style, seed) in [
      ('malla', 12),
      ('organico', 12),
      for (final seed in accents.values) ('organico', seed),
    ]) {
      testWidgets('on, ten versions keep the palette in $style, seed $seed', (
        tester,
      ) async {
        final original = Recipe(seed: seed, style: style);
        await _open(tester, original);
        final handle = tester.ensureSemantics();
        await _tap(tester, _keep);
        expect(_checked(tester), isTrue);
        for (var version = 1; version <= 10; version++) {
          await _tap(tester, _another);
          final shown = _shown(tester);
          expect(shown.variant, version);
          expect(_hexes(shown), _hexes(original));
          expect(
            shown.effectiveOrganicoAccent,
            original.effectiveOrganicoAccent,
            reason: 'version $version',
          );
          // What is drawn can be replayed from its code, accent included.
          final replayed = Recipe.fromCode(shown.toCode());
          expect(replayed.toCode(), shown.toCode());
          expect(_hexes(replayed), _hexes(original));
          expect(
            replayed.effectiveOrganicoAccent,
            original.effectiveOrganicoAccent,
            reason: 'version $version, from its code',
          );
        }
        handle.dispose();
      });
    }

    testWidgets('off, another version still changes the colors', (
      tester,
    ) async {
      final original = Recipe(seed: 12);
      await _open(tester, original);
      final handle = tester.ensureSemantics();
      await _tap(tester, _another);
      expect(_hexes(_shown(tester)), isNot(_hexes(original)));
      // And back off after being on.
      await _tap(tester, _keep);
      await _tap(tester, _keep);
      expect(_checked(tester), isFalse);
      final before = _hexes(_shown(tester));
      await _tap(tester, _another);
      expect(_hexes(_shown(tester)), isNot(before));
      handle.dispose();
    });

    testWidgets('«Back to the previous one» still works with it on', (
      tester,
    ) async {
      final original = Recipe(seed: 12, style: 'organico');
      await _open(tester, original);
      final handle = tester.ensureSemantics();
      await _tap(tester, _keep);
      await _tap(tester, _another);
      expect(find.semantics.byLabel(_undo), findsOneWidget);
      // Turning it off does not take the way back from the user.
      await _tap(tester, _keep);
      expect(find.semantics.byLabel(_undo), findsOneWidget);
      await _tap(tester, _keep);
      await _tap(tester, _undo);
      expect(_shown(tester).toCode(), original.toCode());
      expect(tester.widget<PIconButton>(iconButton(_undo)).onPressed, isNull);
      handle.dispose();
    });

    // QA 1.3.0, F1: «Back to the previous one» used to grow in under the
    // checkbox, the card (anchored at the bottom) grew upwards and the second
    // quick tap on «Another version» landed on «Keep these colors».
    for (final (name, scale, direct) in [
      ('Android', 1.0, true),
      ('Android, 1.3x text', 1.3, true),
      ('iOS sheet', 1.0, false),
    ]) {
      testWidgets('two quick taps on «Another version» keep the colors '
          '($name)', (tester) async {
        final original = Recipe(seed: 12);
        await _open(
          tester,
          original,
          textScale: scale,
          applier: FakeWallpaperApplier(supportsDirectApply: direct),
        );
        final handle = tester.ensureSemantics();
        await _tap(tester, _keep);
        expect(_checked(tester), isTrue);
        final another = tester.getCenter(find.bySemanticsLabel(_another));
        final keepRow = tester.getRect(find.bySemanticsLabel(_keep));
        // The same spot twice, a little over half a second apart.
        await tester.tapAt(another);
        // A frame to start any animation, then the 600 ms.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        // «Back to the previous one» is there now, and nothing moved.
        expect(find.semantics.byLabel(_undo), findsOneWidget);
        // With large text a line of the seed caption or of the style strip may
        // come or go; each button stays inside its own 48 px, far from the
        // other. Before, the card grew by 56 dp upwards.
        expect(
          (tester.getCenter(find.bySemanticsLabel(_another)) - another)
              .distance,
          lessThan(6),
        );
        expect(
          (tester.getCenter(find.bySemanticsLabel(_keep)) - keepRow.center)
              .distance,
          lessThan(6),
        );
        await tester.tapAt(another);
        await tester.pumpAndSettle();
        expect(_checked(tester), isTrue);
        expect(_shown(tester).variant, 2);
        expect(_hexes(_shown(tester)), _hexes(original));
        handle.dispose();
      });
    }

    testWidgets('«Back to the previous one» holds its place, dimmed, until '
        'there is something to go back to', (tester) async {
      await _open(tester, Recipe(seed: 12));
      final handle = tester.ensureSemantics();
      final keepRow = tester.getRect(find.bySemanticsLabel(_keep));
      // Nothing to undo: read as a disabled button (QA 1.4.0, F3).
      expect(
        tester.getSemantics(find.bySemanticsLabel(_undo)),
        matchesSemantics(
          label: _undo,
          isButton: true,
          hasEnabledState: true,
        ),
      );
      final button = iconButton(_undo);
      expect(tester.widget<PIconButton>(button).onPressed, isNull);
      await _tap(tester, _another);
      expect(tester.widget<PIconButton>(button).onPressed, isNotNull);
      expect(tester.getRect(find.bySemanticsLabel(_keep)), keepRow);
      await _tap(tester, _undo);
      expect(tester.widget<PIconButton>(button).onPressed, isNull);
      expect(tester.getRect(find.bySemanticsLabel(_keep)), keepRow);
      handle.dispose();
    });

    testWidgets('after changing colors by hand they are kept', (tester) async {
      await _open(tester, Recipe(seed: 12));
      final handle = tester.ensureSemantics();
      expect(_checked(tester), isFalse);
      await _tap(tester, 'Your colors');
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      expect(_checked(tester), isTrue);
      final edited = _hexes(_shown(tester));
      await _tap(tester, _another);
      expect(_hexes(_shown(tester)), edited);
      handle.dispose();
    });

    testWidgets('turning it off lets an own palette change, and undoes', (
      tester,
    ) async {
      final own = Recipe(
        seed: 12,
        paletteOverride: const [
          OkLch(.82, .08, 20),
          OkLch(.86, .07, 200),
          OkLch(.9, .05, 310),
        ],
      );
      await _open(tester, own);
      final handle = tester.ensureSemantics();
      await _tap(tester, _keep);
      expect(_checked(tester), isFalse);
      await _tap(tester, _another);
      expect(_hexes(_shown(tester)), isNot(_hexes(own)));
      await _tap(tester, _undo);
      expect(_hexes(_shown(tester)), _hexes(own));
      handle.dispose();
    });

    testWidgets('the choice is for this screen only', (tester) async {
      await _open(tester, Recipe(seed: 12));
      final handle = tester.ensureSemantics();
      await _tap(tester, _keep);
      expect(_checked(tester), isTrue);
      await tester.pumpWidget(const SizedBox());
      await _open(tester, Recipe(seed: 12));
      expect(_checked(tester), isFalse);
      handle.dispose();
    });

    testWidgets('has a 48 px target and fits 200 % text, light and dark', (
      tester,
    ) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpWidget(const SizedBox());
        await _open(tester, Recipe(seed: 12), textScale: 2);
        expect(tester.takeException(), isNull);
        final handle = tester.ensureSemantics();
        final row = tester.getRect(find.bySemanticsLabel(_keep));
        expect(row.height, greaterThanOrEqualTo(48));
        expect(row.left, greaterThanOrEqualTo(0));
        expect(row.right, lessThanOrEqualTo(390));
        await tester.tap(find.text(_keep));
        await tester.pumpAndSettle();
        expect(_checked(tester), isTrue);
        handle.dispose();
      }
    });

    testWidgets('is also in the instructions that follow «Save to Photos»', (
      tester,
    ) async {
      await withPlatform(TargetPlatform.iOS, () async {
        final original = Recipe(seed: 17);
        await _open(
          tester,
          original,
          applier: FakeWallpaperApplier(supportsDirectApply: false),
        );
        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();
        expect(find.text('Saved to Photos'), findsOneWidget);
        expect(find.text(_keep), findsOneWidget);
        await tester.tap(find.text(_keep));
        await tester.pumpAndSettle();
        await tester.tap(find.text(_another));
        await tester.pumpAndSettle();
        // Back on the sheet, with the next composition and the same colors.
        expect(find.text('Save to Photos'), findsOneWidget);
        expect(_shown(tester).variant, 1);
        expect(_hexes(_shown(tester)), _hexes(original));
      });
    });
  });
}
