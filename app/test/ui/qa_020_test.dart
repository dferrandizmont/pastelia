import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart' as registry;
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/ui/labels.dart';
import 'package:pastelia/ui/orientation_policy.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/screens/suggestions_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

/// Fixes of the 0.2.0 QA round: text that must stay whole.
void main() {
  setUpAll(loadBricolage);

  AppSettings Function(AppSettings) language(AppLanguage language) =>
      (s) => s.copyWith(language: language);

  /// Height of one line of the buttons (20 px), scaled.
  bool oneLine(WidgetTester tester, Finder text, double scale) =>
      tester.getSize(text).height <= 20 * scale + 1;

  for (final scale in [1.0, 1.3]) {
    for (final entry in [(AppLanguage.es, 'Usar'), (AppLanguage.en, 'Use')]) {
      testWidgets('palette ideas: «${entry.$2}» stays on one line at 360 dp, '
          'text $scale', (tester) async {
        useViewport(tester, const ui.Size(360, 780), textScale: scale);
        final harness = await openHarness(tester, settings: language(entry.$1));
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: SuggestionsScreen(
              recipe: Recipe(seed: 12),
              color: const OkLch(0.85, 0.08, 330),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final labels = find.text(entry.$2);
        expect(labels, findsNWidgets(5));
        for (var i = 0; i < 5; i++) {
          expect(
            oneLine(tester, labels.at(i), scale),
            isTrue,
            reason: 'row $i: ${tester.getSize(labels.at(i))}',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final scale in [1.0, 1.3, 2.0]) {
    for (final lang in [AppLanguage.es, AppLanguage.en]) {
      testWidgets('style strip: the 15 names are whole, ${lang.name}, '
          'text $scale', (tester) async {
        useViewport(tester, const ui.Size(360, 780), textScale: scale);
        final harness = await openHarness(tester, settings: language(lang));
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: Scaffold(
              body: SingleChildScrollView(
                child: StyleStrip(
                  recipe: Recipe(seed: 12),
                  recipeForStyle: (id) => Recipe(seed: 12).withStylePinned(id),
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final strip = find.byType(StyleStrip);
        final list = find.descendant(
          of: strip,
          matching: find.byType(Scrollable),
        );
        final l10n = AppL10n.of(tester.element(strip));
        final names = {
          for (final id in registry.styles.keys) styleLabel(l10n, id),
        };
        expect(names, hasLength(15));
        // Scroll to each cell and check its label was not cut or ellipsized.
        final seen = <String>{};
        for (var step = 0; step < 40 && seen.length < names.length; step++) {
          for (final text in tester.widgetList<Text>(
            find.descendant(of: list, matching: find.byType(Text)),
          )) {
            final label = text.data;
            if (label == null || !names.contains(label) || !seen.add(label)) {
              continue;
            }
            final finder = find.descendant(of: list, matching: find.text(label));
            final box = tester.renderObject<RenderBox>(finder.first);
            final paragraph = tester.renderObject<RenderParagraph>(
              finder.first,
            );
            expect(paragraph.didExceedMaxLines, isFalse, reason: text.data);
            expect(box.size.width, greaterThan(0));
          }
          await tester.drag(list, const Offset(-200, 0));
          await tester.pumpAndSettle();
        }
        expect(seen, unorderedEquals(names));
      });
    }
  }

  for (final lang in [AppLanguage.es, AppLanguage.en]) {
    testWidgets(
      'gallery: «Sorpréndeme» is not split at text 1.3, ${lang.name}',
      (tester) async {
        useViewport(tester, const ui.Size(360, 780), textScale: 1.3);
        final harness = await openHarness(tester, settings: language(lang));
        await tester.pumpWidget(
          TestApp(harness: harness, home: const GalleryScreen()),
        );
        await tester.pumpAndSettle();
        final label = find.text(
          lang == AppLanguage.es ? 'Sorpréndeme' : 'Surprise me',
        );
        expect(label, findsOneWidget);
        // One line: a word is never broken across two.
        expect(
          oneLine(tester, label, 1.3),
          isTrue,
          reason: '${tester.getSize(label)}',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  group('gallery drag (m1)', () {
    final featured = [Recipe(seed: 12), Recipe(seed: 21, style: 'papel')];

    Future<void> openGallery(WidgetTester tester) async {
      useViewport(tester, const ui.Size(360, 780));
      final harness = await openHarness(tester, featured: featured);
      await pumpApp(tester, harness);
    }

    int seed(WidgetTester tester) =>
        tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe.seed;

    testWidgets('a slow drag past a quarter of the width changes it', (
      tester,
    ) async {
      await openGallery(tester);
      expect(seed(tester), 12);
      await tester.timedDrag(
        find.byType(WallpaperView),
        const Offset(-150, 0),
        const Duration(seconds: 3),
      );
      await tester.pumpAndSettle();
      expect(seed(tester), 21);
      await tester.timedDrag(
        find.byType(WallpaperView),
        const Offset(150, 0),
        const Duration(seconds: 3),
      );
      await tester.pumpAndSettle();
      expect(seed(tester), 12);
    });

    testWidgets('a short, slow drag leaves it as it is', (tester) async {
      await openGallery(tester);
      await tester.timedDrag(
        find.byType(WallpaperView),
        const Offset(-40, 0),
        const Duration(seconds: 2),
      );
      await tester.pumpAndSettle();
      expect(seed(tester), 12);
    });

    testWidgets('a quick flick still changes it', (tester) async {
      await openGallery(tester);
      await tester.fling(
        find.byType(WallpaperView),
        const Offset(-80, 0),
        1500,
      );
      await tester.pumpAndSettle();
      expect(seed(tester), 21);
    });
  });

  testWidgets(
    'favorites edit mode: each remove button names its wallpaper (m4)',
    (tester) async {
      useViewport(tester, const ui.Size(360, 780));
      final harness = await openHarness(
        tester,
        favorites: [
          Recipe(seed: 23),
          Recipe(seed: 23, style: 'papel'),
          Recipe(seed: 23, style: 'vidrio'),
        ],
      );
      await tester.pumpWidget(
        TestApp(harness: harness, home: const FavoritesScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();
      for (final style in ['Mesh', 'Cutout', 'Frosted']) {
        expect(
          find.bySemanticsLabel(
            'Remove wallpaper $style, seed 23, from favorites',
          ),
          findsOneWidget,
        );
      }
      semantics.dispose();
    },
  );

  group('tablet landscape (F2)', () {
    for (final lang in [AppLanguage.es, AppLanguage.en]) {
      testWidgets('the card shows the style strip and apply without scroll, '
          '${lang.name}', (tester) async {
        useViewport(tester, const ui.Size(1280, 800), pixelRatio: 2);
        final harness = await openHarness(tester, settings: language(lang));
        await tester.pumpWidget(
          TestApp(
            harness: harness,
            home: DetailScreen(recipe: Recipe(seed: 12)),
          ),
        );
        await tester.pumpAndSettle();
        final card = tester.getRect(
          find.descendant(
            of: find.byType(PBottomCard),
            matching: find.byType(PCard),
          ),
        );
        final screen = tester.getRect(find.byType(Scaffold));
        // At the right, not centered.
        expect(card.left, greaterThan(screen.width / 2));
        expect(card.right, lessThanOrEqualTo(screen.right));
        final strip = tester.getRect(find.byType(StyleStrip));
        final apply = tester.getRect(find.byType(PButton).last);
        expect(strip.bottom, lessThanOrEqualTo(card.bottom));
        expect(apply.bottom, lessThanOrEqualTo(card.bottom));
        expect(card.top, greaterThan(0));
        // The card's own scroll has nothing to scroll.
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byType(PBottomCard),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(scrollable.position.maxScrollExtent, 0);
      });
    }
  });

  group('orientation (F2)', () {
    test('phones stay upright, tablets turn', () {
      expect(orientationsFor(const Size(360, 780)), [
        DeviceOrientation.portraitUp,
      ]);
      expect(orientationsFor(const Size(780, 360)), [
        DeviceOrientation.portraitUp,
      ]);
      expect(orientationsFor(const Size(1280, 800)), isEmpty);
      expect(orientationsFor(const Size(800, 1280)), isEmpty);
    });

    testWidgets('the policy reports what the screen allows, once per change', (
      tester,
    ) async {
      final seen = <List<DeviceOrientation>>[];
      Widget app() => MaterialApp(
        home: OrientationPolicy(onChanged: seen.add, child: const SizedBox()),
      );
      useViewport(tester, const ui.Size(360, 780));
      await tester.pumpWidget(app());
      expect(seen, [
        [DeviceOrientation.portraitUp],
      ]);
      // A tablet-sized window releases the lock.
      tester.view.physicalSize = const ui.Size(1280, 800) * 3;
      await tester.pumpAndSettle();
      expect(seen.length, 2);
      expect(seen.last, isEmpty);
      // The app without a listener never touches the platform.
      await tester.pumpWidget(
        const MaterialApp(
          home: OrientationPolicy(onChanged: null, child: SizedBox()),
        ),
      );
    });
  });

  group('restoration (m7)', () {
    final featured = [Recipe(seed: 12), Recipe(seed: 21, style: 'papel')];

    String detailCode(WidgetTester tester) => tester
        .widget<WallpaperView>(
          find.descendant(
            of: find.byType(DetailScreen),
            matching: find.byType(WallpaperView),
          ),
        )
        .recipe
        .toCode();

    testWidgets('the detail comes back after the app is recreated', (
      tester,
    ) async {
      useViewport(tester, const ui.Size(360, 780));
      final harness = await openHarness(tester, featured: featured);
      await pumpApp(tester, harness);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final opened = detailCode(tester);
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      expect(detailCode(tester), opened);
    });

    testWidgets('it comes back as it was edited, not as it was opened', (
      tester,
    ) async {
      useViewport(tester, const ui.Size(360, 780));
      final harness = await openHarness(tester, featured: featured);
      await pumpApp(tester, harness);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final opened = detailCode(tester);
      await tester.tap(find.text('Cutout'));
      await tester.pumpAndSettle();
      expect(detailCode(tester), isNot(opened));
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Another version'));
      await tester.pumpAndSettle();
      semantics.dispose();
      final edited = detailCode(tester);
      expect(edited, isNot(opened));
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      expect(detailCode(tester), edited);
    });

    testWidgets('a damaged code is dropped, with no error screen', (
      tester,
    ) async {
      useViewport(tester, const ui.Size(360, 780));
      final harness = await openHarness(tester);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).restorablePush<void>(
                  restorableDetailRoute,
                  arguments: {'code': 'not-a-code', 'family': null},
                ),
                child: const Text('restore'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('restore'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
      expect(find.text('restore'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
