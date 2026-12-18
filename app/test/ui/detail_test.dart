import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/review_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/render/style_renderer.dart';
import 'package:pastelia/review/civil_date.dart';
import 'package:pastelia/review/review_service.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/colors_screen.dart';
import 'package:pastelia/ui/theme/color_utils.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';

import '../support/fake_wallpaper_applier.dart';
import 'harness.dart';

Future<Harness> openDetail(
  WidgetTester tester,
  Recipe recipe, {
  WallpaperApplier? applier,
  Iterable<Recipe> favorites = const [],
  List<registry.Style>? styles,
  Future<ReviewService> Function(Directory)? openReview,
  bool showRotationSettings = false,
  AppSettings Function(AppSettings)? settings,
}) async {
  usePhone(tester);
  final harness = await openHarness(
    tester,
    applier: applier,
    favorites: favorites,
    openReview: openReview,
    showRotationSettings: showRotationSettings,
    settings: settings,
  );
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: DetailScreen(recipe: recipe, styles: styles),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Recipe shownRecipe(WidgetTester tester) =>
    tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

/// A legacy palette of opposite hues: every version keeps a conflict, so
/// `anotherVersion` has nothing valid to offer (see malla_test.dart).
Recipe recipeWithoutVariants() {
  final recipe = Recipe(
    seed: 1,
    amount: 1,
    paletteOverride: [
      const OkLch(.8, 0, 0),
      for (var i = 0; i < 8; i++) OkLch(.8, .10, i.isEven ? 380 : -160),
    ],
  );
  expect(recipe.anotherVersion(1), isNull);
  return recipe;
}

void main() {
  setUpAll(loadBricolage);

  group('Android', () {
    testWidgets('shows the wallpaper, a clock preview and the target picker', (
      tester,
    ) async {
      await openDetail(tester, Recipe(seed: 12));
      // The name of the style, in the header and in the strip.
      expect(find.text('Mesh'), findsNWidgets(2));
      expect(find.text('Seed 12'), findsOneWidget);
      expect(find.text('10:10'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      for (final label in ['Home', 'Lock', 'Both']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Apply to both'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Clock and icons preview'));
      await tester.pumpAndSettle();
      expect(find.text('10:10'), findsNothing);
      semantics.dispose();
    });

    testWidgets('apply sends the recipe to the chosen target', (tester) async {
      final applier = FakeWallpaperApplier();
      final recipe = Recipe(seed: 12);
      await openDetail(tester, recipe, applier: applier);

      await tester.tap(find.text('Lock'));
      await tester.pumpAndSettle();
      expect(find.text('Apply to lock'), findsOneWidget);
      await tester.tap(find.text('Apply to lock'));
      await tester.pumpAndSettle();

      expect(applier.applied, hasLength(1));
      expect(applier.applied.single.recipe, same(recipe));
      expect(applier.applied.single.target, WallpaperTarget.lock);
      expect(find.text('Applied to the lock screen.'), findsOneWidget);
    });

    testWidgets('apply defaults to both screens', (tester) async {
      final applier = FakeWallpaperApplier();
      await openDetail(tester, Recipe(seed: 3), applier: applier);
      await tester.tap(find.text('Apply to both'));
      await tester.pumpAndSettle();
      expect(applier.applied.single.target, WallpaperTarget.both);
      expect(
        find.text('Applied to the home and lock screens.'),
        findsOneWidget,
      );
    });

    testWidgets('apply shows progress while the system works', (tester) async {
      final gate = Completer<void>();
      final applier = ScriptedApplier(gate: gate);
      await openDetail(tester, Recipe(seed: 3), applier: applier);
      await tester.tap(find.text('Apply to both'));
      await tester.pump();
      expect(find.text('Applying…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // A second tap while busy does nothing.
      await tester.tap(find.text('Applying…'), warnIfMissed: false);
      gate.complete();
      await tester.pumpAndSettle();
      expect(applier.calls, 1);
      expect(find.text('Apply to both'), findsOneWidget);
    });

    testWidgets('a platform error becomes a message and keeps the screen', (
      tester,
    ) async {
      final applier = ScriptedApplier(
        error: const WallpaperException(WallpaperError.denied),
      );
      await openDetail(tester, Recipe(seed: 3), applier: applier);
      await tester.tap(find.text('Apply to both'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("doesn't have permission to do that"),
        findsOneWidget,
      );
      expect(find.text('Apply to both'), findsOneWidget);
    });

    testWidgets('appliedButNotRecorded says it worked but was not noted', (
      tester,
    ) async {
      final applier = ScriptedApplier(
        outcome: WallpaperOutcome.appliedButNotRecorded,
      );
      await openDetail(tester, Recipe(seed: 3), applier: applier);
      await tester.tap(find.text('Apply to both'));
      await tester.pumpAndSettle();
      expect(applier.applied, hasLength(1));
      expect(find.textContaining('Applied, but Pastelia'), findsOneWidget);
    });

    testWidgets('save image uses the exporter and reports it', (tester) async {
      final applier = FakeWallpaperApplier();
      final recipe = Recipe(seed: 5);
      await openDetail(tester, recipe, applier: applier);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Save image'));
      await tester.pumpAndSettle();
      semantics.dispose();
      expect(applier.saved, [same(recipe)]);
      expect(applier.applied, isEmpty);
      expect(find.text('Image saved to your gallery.'), findsOneWidget);
    });

    for (final save in [false, true]) {
      final action = save ? 'saving' : 'applying';
      testWidgets('Your colors cancels a review after $action', (tester) async {
        final delay = Completer<void>();
        final platform = _ReviewPlatform();
        final applier = FakeWallpaperApplier();
        var waiting = false;
        final harness = await openDetail(
          tester,
          Recipe(seed: 12),
          applier: applier,
          openReview: (directory) async {
            final store = await ReviewStore.open(directory);
            final first = CivilDate(2026, 11, 1);
            for (var i = 0; i < 5; i++) {
              await store.recordOpen(first.addDays(i));
            }
            return ReviewService(
              store: store,
              platform: platform,
              clock: () => DateTime(2026, 12, 8),
              delay: (_) {
                waiting = true;
                return delay.future;
              },
            );
          },
        );
        final semantics = tester.ensureSemantics();
        await tester.tap(
          save
              ? find.bySemanticsLabel('Save image')
              : find.text('Apply to both'),
        );
        await tester.pumpAndSettle();
        expect(save ? applier.saved.length : applier.applied.length, 1);
        expect(waiting, isTrue);
        await tester.tap(find.bySemanticsLabel('Your colors'));
        await tester.pumpAndSettle();
        expect(find.byType(ColorsScreen), findsOneWidget);
        expect(find.byType(DetailScreen, skipOffstage: false), findsOneWidget);
        await settleIo(tester);

        delay.complete();
        await tester.pump();
        expect(platform.availabilityChecks, 0);
        expect(harness.services.review.store.value.requestCount, 0);
        semantics.dispose();
      });
    }

    testWidgets('another version updates the palette and its swatches', (
      tester,
    ) async {
      final recipe = Recipe(seed: 12);
      await openDetail(tester, recipe);
      final semantics = tester.ensureSemantics();
      final another = find.bySemanticsLabel('Another version');
      final yourColors = find.bySemanticsLabel('Your colors');
      await tester.tap(another);
      await tester.pumpAndSettle();
      expect(find.text('Seed 12 · version 1'), findsOneWidget);
      final version = shownRecipe(tester);
      final palette = version.effectivePalette;
      expect(palette.map(toHex), isNot(recipe.effectivePalette.map(toHex)));
      expect(
        tester.widgetList<PSwatch>(find.byType(PSwatch)).map((s) => s.color),
        palette.take(4).map(colorOf),
      );

      await tester.tap(yourColors);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        toHex(palette.first),
      );
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      expect(shownRecipe(tester), same(version));

      await tester.tap(another);
      await tester.pumpAndSettle();
      expect(shownRecipe(tester).variant, 2);
      expect(
        shownRecipe(tester).effectivePalette.map(toHex),
        isNot(palette.map(toHex)),
      );
      semantics.dispose();
    });

    testWidgets('a favorite reopened with an explicit palette keeps it', (
      tester,
    ) async {
      final saved = Recipe(seed: 12).nextVersion(changePalette: true)!;
      final recipe = Recipe.fromCode(saved.toCode());
      await openDetail(tester, recipe, favorites: [saved]);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Another version'));
      await tester.pumpAndSettle();
      final next = shownRecipe(tester);
      expect(next.variant, recipe.variant + 1);
      expect(next.toCode(), recipe.anotherVersion(next.variant)!.toCode());
      semantics.dispose();
    });

    testWidgets('another version without a valid variant warns and disables', (
      tester,
    ) async {
      final recipe = recipeWithoutVariants();
      await openDetail(tester, recipe);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Another version'));
      await tester.pumpAndSettle();
      expect(
        find.text('This wallpaper has no more valid versions.'),
        findsOneWidget,
      );
      expect(find.text('Seed ${recipe.seed}'), findsOneWidget);

      final node = tester.getSemantics(
        find.bySemanticsLabel('Another version'),
      );
      expect(node.flagsCollection.isEnabled, ui.Tristate.isFalse);
      semantics.dispose();
    });

    group('the rotation hint after the first favorite', () {
      const hint = 'You can rotate your favorites as your wallpaper';

      /// Saves the favorite, then lets the hint, if there is one, appear.
      Future<void> favorite(
        WidgetTester tester,
        Harness harness, {
        bool hint = true,
      }) async {
        final favorites = harness.services.favorites;
        final count = favorites.value.length;
        await tester.tap(find.bySemanticsLabel('Add to favorites'));
        await settleIo(tester, until: () => favorites.value.length > count);
        await settleIo(
          tester,
          until: hint
              ? () => harness.services.settings.value.rotationHintSeen
              : () => true,
        );
      }

      testWidgets('shows once, with an action, and closes by itself', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final harness = await openDetail(
          tester,
          Recipe(seed: 12),
          showRotationSettings: true,
        );
        await favorite(tester, harness);
        expect(find.text(hint), findsOneWidget);
        expect(find.text('Set up'), findsOneWidget);
        expect(harness.services.settings.value.rotationHintSeen, isTrue);
        final bar = tester.widget<SnackBar>(find.byType(SnackBar));
        expect(bar.persist, isFalse);
        expect(bar.duration, const Duration(seconds: 10));

        // It leaves on its own, even though it has an action.
        await tester.pump(const Duration(seconds: 11));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(hint), findsNothing);

        // Not again: not for the next favorite, nor after removing the first.
        await tester.tap(find.bySemanticsLabel('Remove from favorites'));
        await settleIo(
          tester,
          until: () => harness.services.favorites.value.isEmpty,
        );
        await favorite(tester, harness, hint: false);
        expect(find.text(hint), findsNothing);
        semantics.dispose();
      });

      testWidgets('its action opens rotation after nine seconds', (tester) async {
        final semantics = tester.ensureSemantics();
        final harness = await openDetail(
          tester,
          Recipe(seed: 12),
          showRotationSettings: true,
        );
        await favorite(tester, harness);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 9));
        final action = find.text('Set up').hitTestable();
        expect(action, findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('A wallpaper that changes by itself'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('is in Spanish too', (tester) async {
        final semantics = tester.ensureSemantics();
        final harness = await openDetail(
          tester,
          Recipe(seed: 12),
          showRotationSettings: true,
          settings: (s) => s.copyWith(language: AppLanguage.es),
        );
        await tester.tap(find.bySemanticsLabel('Añadir a favoritos'));
        await settleIo(
          tester,
          until: () => harness.services.settings.value.rotationHintSeen,
        );
        expect(
          find.text('Puedes rotar tus favoritos como fondo'),
          findsOneWidget,
        );
        expect(find.text('Configurar'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('stays quiet when the rotation is already on', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final harness = await openDetail(
          tester,
          Recipe(seed: 12),
          showRotationSettings: true,
          settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        );
        await favorite(tester, harness, hint: false);
        expect(find.text(hint), findsNothing);
        expect(harness.services.settings.value.rotationHintSeen, isFalse);
        semantics.dispose();
      });

      testWidgets(
        'stays quiet for a second favorite and where there is no rotation',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final harness = await openDetail(
            tester,
            Recipe(seed: 12),
            showRotationSettings: true,
            favorites: [Recipe(seed: 3)],
          );
          await favorite(tester, harness, hint: false);
          expect(find.text(hint), findsNothing);
          semantics.dispose();

          final ios = await openDetail(tester, Recipe(seed: 12));
          final other = tester.ensureSemantics();
          await favorite(tester, ios, hint: false);
          expect(find.text(hint), findsNothing);
          expect(ios.services.settings.value.rotationHintSeen, isFalse);
          other.dispose();
        },
      );
    });

    testWidgets('the heart adds and removes the favorite', (tester) async {
      final recipe = Recipe(seed: 12);
      final harness = await openDetail(tester, recipe);
      final favorites = harness.services.favorites;
      expect(favorites.contains(recipe), isFalse);

      final heart = find.bySemanticsLabel('Add to favorites');
      final semantics = tester.ensureSemantics();
      await tester.tap(heart);
      await settleIo(tester, until: () => favorites.contains(recipe));
      expect(favorites.contains(recipe), isTrue);
      expect(find.bySemanticsLabel('Remove from favorites'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Remove from favorites'));
      await settleIo(tester, until: () => !favorites.contains(recipe));
      expect(favorites.contains(recipe), isFalse);
      semantics.dispose();
    });

    testWidgets('a read-only store explains why the heart did nothing', (
      tester,
    ) async {
      usePhone(tester);
      final harness = await openHarness(tester, readOnly: true);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: DetailScreen(recipe: Recipe(seed: 1)),
        ),
      );
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Add to favorites'));
      await settleIo(tester);
      expect(find.text("Favorites can't be saved right now."), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('retouch sliders react right away and can be reset', (
      tester,
    ) async {
      await openDetail(tester, Recipe(seed: 12));
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNWidgets(3));
      expect(find.byType(WallpaperView), findsOneWidget);
      for (final label in ['Softness', 'Grain', 'Amount']) {
        expect(find.text(label), findsOneWidget);
      }

      final softness = find.byType(Slider).first;
      expect(tester.widget<Slider>(softness).value, closeTo(0.6, 1e-9));
      await tester.drag(softness, const Offset(120, 0));
      await tester.pump();
      expect(tester.widget<Slider>(softness).value, greaterThan(0.6));

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(softness).value, closeTo(0.6, 1e-9));

      // The preview behind follows the slider at once.
      await tester.drag(softness, const Offset(120, 0));
      await tester.pump();
      expect(
        tester
            .widget<WallpaperView>(find.byType(WallpaperView))
            .recipe
            .softness,
        greaterThan(0.6),
      );
    });

    testWidgets('the retouched recipe is what gets applied', (tester) async {
      final applier = FakeWallpaperApplier();
      await openDetail(tester, Recipe(seed: 12), applier: applier);
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider).at(1), const Offset(-200, 0));
      await tester.pump();
      await tester.tap(find.text('Apply to both'));
      await tester.pumpAndSettle();
      expect(applier.applied.single.recipe.grain, lessThan(0.35));
      expect(applier.applied.single.recipe.seed, 12);
    });
  });

  group('style at once', () {
    // A short strip of two styles keeps these tests small; the tests that say
    // so mark Cutout as not built through debugUnbuiltStyles.
    final twoStyles = [
      registry.styles['malla']!,
      registry.Style(registry.styles['papel']!.generator, codePrefix: 'rc'),
    ];
    Recipe shown(WidgetTester tester) =>
        tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe;

    testWidgets('shows the 15 styles, all of them built and enabled', (
      tester,
    ) async {
      final harness = await openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      // The strip scrolls; its first chips are always on screen.
      expect(find.bySemanticsLabel('Mesh'), findsWidgets);
      final cutout = find.bySemanticsLabel('Cutout');
      expect(cutout, findsOneWidget);
      expect(
        tester.getSemantics(cutout).flagsCollection.isEnabled,
        ui.Tristate.isTrue,
      );
      expect(find.text('Soon'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('coming soon')), findsNothing);
      expect(find.textContaining('1 of 15'), findsOneWidget);
      expect(registry.styles.values.every((s) => s.available), isTrue);

      // Thumbnails are asked for built styles, at 64 px wide.
      final strip = harness.renders.where((r) => r.width == 192);
      expect(strip, isNotEmpty);
      expect(strip.first.height, 417);
      semantics.dispose();
    });

    testWidgets('the real strip changes between two real styles', (
      tester,
    ) async {
      final recipe = Recipe(seed: 77, softness: 0.2, grain: 0.7);
      await openDetail(tester, recipe);
      final semantics = tester.ensureSemantics();
      expect(shown(tester).style, 'malla');
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pumpAndSettle();
      final cutout = shown(tester);
      expect(cutout.style, 'papel');
      expect(cutout.seed, 77);
      expect(cutout.softness, 0.2);
      expect(cutout.toCode(), isNot(recipe.toCode()));
      expect(find.textContaining('2 of 15'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Mesh').last);
      await tester.pumpAndSettle();
      expect(shown(tester).style, recipe.style);
      expect(
        shown(tester).effectivePalette.map(toHex),
        recipe.effectivePalette.map(toHex),
      );
      semantics.dispose();
    });

    testWidgets('changing style keeps the seed, the palette and the settings', (
      tester,
    ) async {
      final palette = [const OkLch(.9, .05, 20), const OkLch(.85, .06, 200)];
      final recipe = Recipe(
        seed: 77,
        softness: 0.2,
        grain: 0.7,
        amount: 0.9,
        paletteOverride: palette,
      );
      await openDetail(tester, recipe, styles: twoStyles);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pumpAndSettle();
      final next = shown(tester);
      expect(next.style, 'papel');
      expect(next.seed, 77);
      expect(next.softness, 0.2);
      expect(next.grain, 0.7);
      expect(next.amount, 0.9);
      expect(next.paletteOverride, palette);
      expect(find.textContaining('2 of 2'), findsOneWidget);

      // Returning keeps an already explicit palette.
      await tester.tap(find.bySemanticsLabel('Mesh').last);
      await tester.pumpAndSettle();
      expect(shown(tester).toCode(), recipe.toCode());
      semantics.dispose();
    });

    for (final (style, label, position) in [
      ('cantos', 'Pebbles', 13),
      ('prisma', 'Prism', 14),
      ('terrazo', 'Terrazzo', 15),
    ]) {
      testWidgets('$label works from the strip with Your colors and variants', (
        tester,
      ) async {
        final recipe = Recipe(seed: 77, softness: .2, grain: .7);
        await openDetail(tester, recipe);
        final semantics = tester.ensureSemantics();
        final choice = find.bySemanticsLabel(label);
        final strip = tester.widget<ListView>(
          find.descendant(
            of: find.byType(StyleStrip),
            matching: find.byType(ListView),
          ),
        ).controller!;
        strip.jumpTo(strip.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(choice.hitTestable(), findsOneWidget);
        final thumbnail = tester
            .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
            .singleWhere((tile) => tile.recipe.style == style);
        await tester.tap(choice);
        await tester.pumpAndSettle();
        final selected = shown(tester);
        expect(selected.toCode(), thumbnail.recipe.toCode());
        expect(selected.toCode(), recipe.withStylePinned(style).toCode());
        expect(find.textContaining('$position of 15'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Another version'));
        await tester.pumpAndSettle();
        final variation = shown(tester);
        expect(
          variation.toCode(),
          selected.nextVersion(changePalette: true)!.toCode(),
        );
        expect(variation.variant, 1);

        await tester.tap(find.bySemanticsLabel('Your colors'));
        await tester.pumpAndSettle();
        expect(find.byType(ColorsScreen), findsOneWidget);
        await tester.enterText(find.byType(TextField), '#D56AA4');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use these 3 colors'));
        await tester.pumpAndSettle();
        final edited = shown(tester);
        expect(edited.style, style);
        expect(edited.paletteOverride, isNotNull);
        expect(
          edited.effectivePalette.map(toHex),
          isNot(variation.effectivePalette.map(toHex)),
        );

        await tester.tap(find.bySemanticsLabel('Another version'));
        await tester.pumpAndSettle();
        final next = shown(tester);
        expect(next.style, style);
        expect(next.variant, edited.variant + 1);
        expect(
          next.effectivePalette.map(toHex),
          edited.effectivePalette.map(toHex),
        );
        expect(next.toCode(), edited.anotherVersion(next.variant)!.toCode());
        semantics.dispose();
      });
    }

    testWidgets(
      'Organic and Mesh use the same pigments in the strip and detail',
      (tester) async {
        final recipe = Recipe(seed: 77);
        await openDetail(
          tester,
          recipe,
          styles: [registry.styles['malla']!, registry.styles['organico']!],
        );
        final semantics = tester.ensureSemantics();
        final expected = recipe.effectivePalette.map(toHex).toList();
        final thumbnail = tester
            .widgetList<ThumbnailTile>(find.byType(ThumbnailTile))
            .singleWhere((tile) => tile.recipe.style == 'organico');
        expect(thumbnail.recipe.effectivePalette.map(toHex), expected);
        await tester.tap(find.bySemanticsLabel('Organic').last);
        await tester.pumpAndSettle();
        expect(shown(tester).style, 'organico');
        expect(shown(tester).effectivePalette.map(toHex), expected);
        expect(shown(tester).toCode(), thumbnail.recipe.toCode());

        await tester.tap(find.bySemanticsLabel('Another version'));
        await tester.pumpAndSettle();
        final next = shown(tester);
        expect(next.variant, 1);
        expect(next.effectivePalette.map(toHex), isNot(expected));
        expect(colorFamilyOf(next), ColorFamily.terrosa);
        semantics.dispose();
      },
    );

    testWidgets('the chosen style is announced as selected', (tester) async {
      await openDetail(tester, Recipe(seed: 12), styles: twoStyles);
      final semantics = tester.ensureSemantics();
      Finder chip(String label) => find
          .descendant(
            of: find.byType(StyleStrip),
            matching: find.bySemanticsLabel(label),
          )
          .first;
      expect(
        tester.getSemantics(chip('Mesh')).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      await tester.tap(chip('Cutout'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(chip('Cutout')).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      expect(
        tester.getSemantics(chip('Mesh')).flagsCollection.isSelected,
        ui.Tristate.isFalse,
      );
      semantics.dispose();
    });

    testWidgets('a style that is not drawn yet says so and cannot be applied', (
      tester,
    ) async {
      debugUnbuiltStyles = {'papel'};
      addTearDown(() => debugUnbuiltStyles = {});
      final applier = FakeWallpaperApplier();
      await openDetail(
        tester,
        Recipe(seed: 12),
        styles: twoStyles,
        applier: applier,
      );
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pumpAndSettle();
      // The notice is part of the semantics tree: only the canvas is hidden.
      expect(
        find.bySemanticsLabel('This style is coming soon.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Apply to both'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(applier.applied, isEmpty);
      semantics.dispose();
    });

    testWidgets('Another version is available again after changing style', (
      tester,
    ) async {
      final recipe = recipeWithoutVariants();
      await openDetail(tester, recipe, styles: twoStyles);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Another version'));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Another version'))
            .flagsCollection
            .isEnabled,
        ui.Tristate.isFalse,
      );
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pumpAndSettle();
      // The variant is local to a style, so the warning goes with it.
      expect(
        find.text('This wallpaper has no more valid versions.'),
        findsNothing,
      );
      semantics.dispose();
    });

    testWidgets('the change is one frame, with a short fade', (tester) async {
      await openDetail(tester, Recipe(seed: 12), styles: twoStyles);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Cutout'));
      // The next frame already shows the new recipe...
      await tester.pump();
      expect(shown(tester).style, 'papel');
      // ...and the old wallpaper is still fading out under it.
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.byType(FadeTransition), findsWidgets);
      await tester.pump(const Duration(milliseconds: 200));
      semantics.dispose();
    });

    testWidgets('no fade when the system asks for no animations', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await openDetail(tester, Recipe(seed: 12), styles: twoStyles);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Cutout'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(WallpaperView),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      semantics.dispose();
    });
  });

  testWidgets('Your colors reopens with four source colors and their levels', (
    tester,
  ) async {
    await openDetail(tester, Recipe(seed: 12));
    final semantics = tester.ensureSemantics();
    await tester.tap(find.text('Adjust'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your colors'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);

    final field = find.byType(TextField);
    final slider = find.byType(Slider);
    final colors = ['#D56AA4', '#102030', '#73AAE7', '#EECC44'];
    final levels = [0.2, 0.4, 0.7, 0.9];
    for (var i = 0; i < colors.length; i++) {
      if (i > 0) {
        await tester.tap(
          find.bySemanticsLabel(
            i == 3 ? 'Add a color' : RegExp('^Color ${i + 1}:'),
          ),
        );
        await tester.pumpAndSettle();
      }
      await tester.enterText(field, colors[i]);
      tester.widget<Slider>(slider).onChanged!(levels[i]);
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Use these 4 colors'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsNothing);
    final edited = shownRecipe(tester);
    expect(edited.paletteOverride, hasLength(6));
    await tester.tap(find.text('Your colors'));
    await tester.pumpAndSettle();
    expect(find.text('4 of 4'), findsOneWidget);
    expect(shownRecipe(tester), same(edited));
    for (var i = 0; i < colors.length; i++) {
      await tester.tap(find.bySemanticsLabel(RegExp('^Color ${i + 1}:')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, colors[i]);
      expect(tester.widget<Slider>(slider).value, levels[i]);
    }
    await tester.tap(find.text('Use these 4 colors'));
    await tester.pumpAndSettle();
    expect(shownRecipe(tester), same(edited));

    await tester.tap(find.bySemanticsLabel('Another version'));
    await tester.pumpAndSettle();
    final next = shownRecipe(tester);
    expect(next.variant, edited.variant + 1);
    expect(next.toCode(), edited.anotherVersion(next.variant)!.toCode());
    semantics.dispose();
  });

  testWidgets('the palette swatches open Your colors from the header', (
    tester,
  ) async {
    await openDetail(tester, Recipe(seed: 12));
    final semantics = tester.ensureSemantics();
    final shortcut = find.bySemanticsLabel('Your colors');
    expect(shortcut, findsOneWidget);
    // Reachable from the Style tab, without going to Adjust.
    expect(tester.getSize(shortcut).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(shortcut).width, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(shortcut),
      matchesSemantics(
        label: 'Your colors',
        isButton: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the header shortcut keeps the same flow as Adjust', (
    tester,
  ) async {
    await openDetail(tester, Recipe(seed: 12));
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Your colors'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp('^Use ')));
    await tester.pumpAndSettle();
    expect(find.byType(ColorsScreen), findsNothing);
    expect(find.byType(DetailScreen), findsOneWidget);
    // The button in Adjust is still there.
    await tester.tap(find.text('Adjust'));
    await tester.pumpAndSettle();
    expect(find.text('Your colors'), findsOneWidget);
    semantics.dispose();
  });

  group('iOS', () {
    testWidgets('save to Photos leads to the instructions', (tester) async {
      await withPlatform(TargetPlatform.iOS, () async {
        final applier = FakeWallpaperApplier(supportsDirectApply: false);
        final recipe = Recipe(seed: 17);
        await openDetail(tester, recipe, applier: applier);

        expect(find.text('Home'), findsNothing);
        expect(find.text('Apply to both'), findsNothing);
        expect(find.text('Save to Photos'), findsOneWidget);

        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();

        expect(applier.saved, [same(recipe)]);
        expect(find.text('Saved to Photos'), findsOneWidget);
        expect(
          find.text('Now set it as your wallpaper from Settings.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Add New Wallpaper', findRichText: true),
          findsOneWidget,
        );
        expect(find.text('Another version'), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
      });
    });

    testWidgets('only Android keeps the second export icon', (tester) async {
      await withPlatform(TargetPlatform.iOS, () async {
        await openDetail(
          tester,
          Recipe(seed: 17),
          applier: FakeWallpaperApplier(supportsDirectApply: false),
        );
        final semantics = tester.ensureSemantics();
        expect(find.bySemanticsLabel('Save image'), findsNothing);
        expect(find.text('Save to Photos'), findsOneWidget);
        // The rest of the header is still there.
        expect(find.bySemanticsLabel('Another version'), findsOneWidget);
        semantics.dispose();
      });
    });

    testWidgets('another version from the instructions returns to the sheet', (
      tester,
    ) async {
      await withPlatform(TargetPlatform.iOS, () async {
        final applier = FakeWallpaperApplier(supportsDirectApply: false);
        await openDetail(tester, Recipe(seed: 17), applier: applier);
        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Another version'));
        await tester.pumpAndSettle();
        expect(find.text('Save to Photos'), findsOneWidget);
        expect(find.text('Seed 17 · version 1'), findsOneWidget);
      });
    });

    // QA 1.3.0, F1 on iOS: the sheet that comes back has «Save to Photos» where
    // «Another version» was, so a second quick tap saved the new version.
    testWidgets('two quick taps on another version do not save again', (
      tester,
    ) async {
      await withPlatform(TargetPlatform.iOS, () async {
        final applier = FakeWallpaperApplier(supportsDirectApply: false);
        await openDetail(tester, Recipe(seed: 17), applier: applier);
        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();
        expect(applier.saved, hasLength(1));
        final spot = tester.getCenter(find.text('Another version'));
        await tester.tapAt(spot);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        // The main sheet is back and its button is under the finger.
        expect(
          tester.getRect(find.widgetWithText(PButton, 'Save to Photos')),
          isA<Rect>().having((r) => r.contains(spot), 'under the tap', true),
        );
        await tester.tapAt(spot);
        await tester.pumpAndSettle();
        expect(applier.saved, hasLength(1));
        expect(find.text('Save to Photos'), findsOneWidget);
        expect(find.text('Seed 17 · version 1'), findsOneWidget);
        // A deliberate tap a moment later saves as always.
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();
        expect(applier.saved, hasLength(2));
      });
    });
  });

  testWidgets('the detail works with large text and in dark', (tester) async {
    usePhone(tester, textScale: 1.3);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final harness = await openHarness(tester);
    await tester.pumpWidget(
      TestApp(
        harness: harness,
        home: DetailScreen(recipe: Recipe(seed: 12)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Adjust'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(kMinTarget, 48);
  });

  group('formats', () {
    for (final (language, use24) in [
      (AppLanguage.en, false),
      (AppLanguage.en, true),
      (AppLanguage.es, false),
      (AppLanguage.es, true),
    ]) {
      testWidgets('the preview clock in ${language.name}, 24h $use24', (
        tester,
      ) async {
        usePhone(tester);
        tester.platformDispatcher.alwaysUse24HourFormatTestValue = use24;
        addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
        final harness = await openHarness(
          tester,
          settings: (s) => s.copyWith(language: language),
        );
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: DetailScreen(recipe: Recipe(seed: 12)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('10:10'), findsOneWidget);
      });
    }
  });

  group('review fixes', () {
    final twoStyles = [
      registry.styles['malla']!,
      registry.Style(registry.styles['papel']!.generator, codePrefix: 'rc'),
    ];
    testWidgets('nothing changes the recipe while it is being applied', (
      tester,
    ) async {
      final gate = Completer<void>();
      final applier = ScriptedApplier(gate: gate);
      final original = Recipe(seed: 3);
      await openDetail(tester, original, applier: applier, styles: twoStyles);
      final semantics = tester.ensureSemantics();
      await tester.tap(find.text('Apply to both'));
      await tester.pump();

      // The style strip is off, whether touched or reached by TalkBack.
      final cutout = find.bySemanticsLabel('Cutout');
      expect(
        tester.getSemantics(cutout).flagsCollection.isEnabled,
        ui.Tristate.isFalse,
      );
      await tester.tap(cutout, warnIfMissed: false);
      await tester.pump();
      expect(shownRecipe(tester).style, 'malla');

      // So are the retouch sliders, Reset, Your colors and Another version.
      await tester.tap(find.text('Adjust'));
      await tester.pump();
      for (final slider in tester.widgetList<Slider>(find.byType(Slider))) {
        expect(slider.onChanged, isNull);
      }
      await tester.tap(find.text('Your colors'), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(ColorsScreen), findsNothing);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Another version'))
            .flagsCollection
            .isEnabled,
        ui.Tristate.isFalse,
      );

      gate.complete();
      await tester.pumpAndSettle();
      // What was applied is what the screen shows.
      expect(applier.applied.single.recipe.toCode(), original.toCode());
      expect(shownRecipe(tester).toCode(), original.toCode());
      expect(
        find.text('Applied to the home and lock screens.'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('two quick taps start one export, not two', (tester) async {
      final gate = Completer<void>();
      final applier = ScriptedApplier(gate: gate);
      await openDetail(tester, Recipe(seed: 3), applier: applier);
      final apply = find.text('Apply to both');
      // No frame between the taps: the button has not been rebuilt yet.
      await tester.tap(apply);
      await tester.tap(apply);
      await tester.pump();
      expect(applier.calls, 1);
      gate.complete();
      await tester.pumpAndSettle();
      expect(applier.calls, 1);
      expect(applier.applied, hasLength(1));
    });

    for (final (name, size, scale) in [
      ('a phone', const ui.Size(1170, 2532), 1.0),
      ('a phone with large text', const ui.Size(1170, 2532), 1.3),
      ('a low window with large text', const ui.Size(1170, 1500), 1.3),
    ]) {
      testWidgets('the retry of a failed drawing is reachable on $name', (
        tester,
      ) async {
        var loads = 0;
        Future<StyleRenderer> failing(String id, {int? engineVersion}) {
          loads++;
          return Future.error(StateError('no shader'));
        }

        final harness = await openHarness(tester);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: DetailScreen(recipe: Recipe(seed: 12), loadRenderer: failing),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text("This wallpaper couldn't be drawn."), findsOneWidget);
        final retry = find.text('Try again');
        expect(retry, findsOneWidget);
        // Not under the card, which is as tall as its content really is.
        final card = tester.getRect(find.byType(PBottomCard));
        expect(tester.getRect(retry).bottom, lessThanOrEqualTo(card.top));
        await tester.tap(retry);
        await tester.pump();
        expect(loads, greaterThan(1));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the card can be put aside and brought back', (tester) async {
      await openDetail(tester, Recipe(seed: 12));
      final semantics = tester.ensureSemantics();
      expect(find.byType(PBottomCard), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Put the card aside'));
      await tester.pumpAndSettle();
      expect(find.byType(PBottomCard), findsNothing);
      expect(find.text('Apply to both'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Bring the card back'));
      await tester.pumpAndSettle();
      expect(find.byType(PBottomCard), findsOneWidget);
      expect(find.text('Apply to both'), findsOneWidget);
      // A real tap by TalkBack reaches it too.
      tester.semantics.tap(find.semantics.byLabel('Put the card aside'));
      await tester.pumpAndSettle();
      expect(find.byType(PBottomCard), findsNothing);
      semantics.dispose();
    });

    testWidgets('the notice of a style not ready is above the card', (
      tester,
    ) async {
      debugUnbuiltStyles = {'papel'};
      addTearDown(() => debugUnbuiltStyles = {});
      await openDetail(tester, Recipe.fromCode('rc1-00000001-d'));
      final notice = tester.getRect(find.text('This style is coming soon.'));
      final card = tester.getRect(find.byType(PBottomCard));
      expect(notice.bottom, lessThanOrEqualTo(card.top));
    });

    testWidgets('on iOS the instructions also say there are no more versions', (
      tester,
    ) async {
      await withPlatform(TargetPlatform.iOS, () async {
        final applier = FakeWallpaperApplier(supportsDirectApply: false);
        await openDetail(tester, recipeWithoutVariants(), applier: applier);
        await tester.tap(find.text('Save to Photos'));
        await tester.pumpAndSettle();
        expect(find.text('Saved to Photos'), findsOneWidget);
        await tester.tap(find.text('Another version'));
        await tester.pumpAndSettle();
        expect(
          find.text('This wallpaper has no more valid versions.'),
          findsOneWidget,
        );
        final button = find.ancestor(
          of: find.text('Another version'),
          matching: find.byType(PButton),
        );
        expect(tester.widget<PButton>(button).onPressed, isNull);
      });
    });

    testWidgets('a new palette from Your colors brings Another version back', (
      tester,
    ) async {
      await openDetail(tester, recipeWithoutVariants());
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Another version'));
      await tester.pumpAndSettle();
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Another version'))
            .flagsCollection
            .isEnabled,
        ui.Tristate.isFalse,
      );
      await tester.tap(find.text('Adjust'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Your colors'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Use these'));
      await tester.pumpAndSettle();
      expect(
        find.text('This wallpaper has no more valid versions.'),
        findsNothing,
      );
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Another version'))
            .flagsCollection
            .isEnabled,
        ui.Tristate.isTrue,
      );
      semantics.dispose();
    });

    testWidgets(
      'the main controls answer the screen reader, not only a touch',
      (tester) async {
        await openDetail(tester, Recipe(seed: 12));
        final semantics = tester.ensureSemantics();
        tester.semantics.tap(find.semantics.byLabel('Adjust'));
        await tester.pumpAndSettle();
        expect(find.text('Softness'), findsWidgets);
        tester.semantics.tap(find.semantics.byLabel('Lock'));
        await tester.pumpAndSettle();
        expect(find.text('Apply to lock'), findsOneWidget);
        tester.semantics.tap(find.semantics.byLabel('Back'));
        await tester.pumpAndSettle();
        semantics.dispose();
      },
    );
  });
}

final class _ReviewPlatform implements StoreReviewPlatform {
  int availabilityChecks = 0;

  @override
  Future<bool> isAvailable() async {
    availabilityChecks++;
    return false;
  }

  @override
  Future<void> requestReview() async {}

  @override
  Future<void> openStoreListing() async {}
}
