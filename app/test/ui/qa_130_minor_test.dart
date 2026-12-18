import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

import 'harness.dart';

/// Minor findings of the 1.3.0 QA: F8, F9, R1 and the gallery card title.
void main() {
  setUpAll(loadBricolage);

  Future<void> openDetail(WidgetTester tester, Recipe recipe) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await tester.pumpWidget(
      TestApp(
        harness: harness,
        home: DetailScreen(recipe: recipe),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('F8: the header squares are the colors the person chose', () {
    testWidgets('three colors in «Your colors» show three squares', (
      tester,
    ) async {
      await openDetail(tester, Recipe(seed: 12));
      await tester.tap(find.bySemanticsLabel('Your colors'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '#D56AA4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use these 3 colors'));
      await tester.pumpAndSettle();
      // The engine holds six colors; the header shows only the three chosen.
      expect(
        tester
            .widget<WallpaperView>(find.byType(WallpaperView))
            .recipe
            .effectivePalette
            .length,
        greaterThan(3),
      );
      expect(find.byType(PSwatch), findsNWidgets(3));
    });

    testWidgets('a seeded wallpaper keeps its four', (tester) async {
      await openDetail(tester, Recipe(seed: 12));
      expect(find.byType(PSwatch), findsNWidgets(4));
    });
  });

  group('F9: text buttons carry their own label', () {
    testWidgets('the button node says its text and has no child label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final harness = await openHarness(tester);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: Scaffold(
            body: PButton(label: 'Done', onPressed: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.bySemanticsLabel('Done'));
      expect(node.label, 'Done');
      expect(
        node,
        matchesSemantics(
          label: 'Done',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
        ),
      );
      var children = 0;
      node.visitChildren((_) {
        children++;
        return true;
      });
      expect(children, 0, reason: 'the text is not in a child node');
      handle.dispose();
    });

    testWidgets('semanticsLabel still replaces the text', (tester) async {
      final handle = tester.ensureSemantics();
      final harness = await openHarness(tester);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: Scaffold(
            body: PButton(
              label: 'Short',
              semanticsLabel: 'Long explanation',
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Long explanation')).label,
        'Long explanation',
      );
      handle.dispose();
    });
  });

  group('R1: every tap on «Another version» counts', () {
    testWidgets('two taps without a frame between make two versions', (
      tester,
    ) async {
      await openDetail(tester, Recipe(seed: 12));
      WallpaperView view() =>
          tester.widget<WallpaperView>(find.byType(WallpaperView));
      expect(view().recipe.variant, 0);
      final another = find.bySemanticsLabel('Another version');
      await tester.tap(another);
      // No pump: the second tap arrives before the first version is drawn.
      await tester.tap(another);
      await tester.pumpAndSettle();
      expect(view().recipe.variant, 2);
    });

    testWidgets('five quick taps make five, in order', (tester) async {
      await openDetail(tester, Recipe(seed: 12));
      final another = find.bySemanticsLabel('Another version');
      for (var i = 0; i < 5; i++) {
        await tester.tap(another);
      }
      await tester.pumpAndSettle();
      expect(
        tester.widget<WallpaperView>(find.byType(WallpaperView)).recipe.variant,
        5,
      );
    });
  });

  group('iOS: the gallery card title never breaks a word', () {
    for (final (language, label) in [
      (AppLanguage.es, 'Composición'),
      (AppLanguage.en, 'Composition'),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$label at ${scale}x text, 360 dp', (tester) async {
          useViewport(tester, const Size(360, 800), textScale: scale);
          final harness = await openHarness(
            tester,
            settings: (s) => s.copyWith(
              language: language,
              galleryPosition: (
                index: 0,
                style: 'composicion',
                family: null,
                code: null,
                excluded: '',
              ),
            ),
          );
          await pumpApp(tester, harness);
          expect(tester.takeException(), isNull);
          expect(find.byType(GalleryScreen), findsOneWidget);
          final title = find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.header == true,
            ),
            matching: find.text(label),
          );
          expect(title, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(title);
          final painter = TextPainter(
            text: TextSpan(text: label, style: paragraph.text.style),
            textDirection: TextDirection.ltr,
            textScaler: paragraph.textScaler,
          )..layout();
          // The whole word fits on one line: it was not split.
          expect(
            paragraph.size.height,
            closeTo(painter.height, 0.5),
            reason: 'one line',
          );
          expect(painter.width, lessThanOrEqualTo(paragraph.size.width + 0.5));
          painter.dispose();
          final card = tester.getRect(find.byType(PBottomCard));
          expect(tester.getRect(title).right, lessThanOrEqualTo(card.right));
          expect(
            tester
                .getRect(
                  find.text(language == AppLanguage.es ? 'Abrir' : 'Open'),
                )
                .right,
            lessThanOrEqualTo(card.right),
          );
        });
      }
    }
  });
}
