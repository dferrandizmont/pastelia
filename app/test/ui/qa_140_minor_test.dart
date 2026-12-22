import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';

import 'harness.dart';

/// Minor findings of the 1.4.0 QA: F2 and F4 (F3 is in keep_colors_test).
void main() {
  setUpAll(loadBricolage);

  group('F2: the apply button is whole at first sight', () {
    for (final (language, apply, retouch, home) in [
      (AppLanguage.es, 'Aplicar en ambas', 'Retocar', 'Inicio'),
      (AppLanguage.en, 'Apply to both', 'Adjust', 'Home'),
    ]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('360 x 780, ${scale}x text (${language.name})', (
          tester,
        ) async {
          useViewport(tester, const Size(360, 780), textScale: scale);
          final harness = await openHarness(
            tester,
            settings: (s) => s.copyWith(language: language),
          );
          await tester.pumpWidget(
            TestApp(
              harness: harness,
              home: DetailScreen(recipe: Recipe(seed: 18, style: 'relieve')),
            ),
          );
          await tester.pumpAndSettle();
          final card = find.byType(PBottomCard);
          void expectWhole() {
            final button = tester.getRect(find.widgetWithText(PButton, apply));
            expect(button.height, greaterThanOrEqualTo(52));
            expect(
              button.bottom,
              lessThanOrEqualTo(tester.getRect(card).bottom - 14),
            );
            expect(
              find.widgetWithText(PButton, apply).hitTestable(),
              findsOneWidget,
            );
          }

          expectWhole();
          if (scale == 1) {
            // And so is the name of the chosen style, in the strip.
            final name = find.descendant(
              of: find.byType(StyleStrip),
              matching: find.text(
                language == AppLanguage.es ? 'Relieve' : 'Relief',
              ),
            );
            expect(
              tester.getRect(name).bottom,
              lessThan(tester.getRect(find.text(home)).top),
            );
          }
          await tester.tap(find.text(retouch));
          await tester.pumpAndSettle();
          expectWhole();
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('with 2x text everything scrolls together', (tester) async {
      useViewport(tester, const Size(360, 640), textScale: 2);
      final harness = await openHarness(tester);
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: DetailScreen(recipe: Recipe(seed: 18)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final apply = find.widgetWithText(PButton, 'Apply to both');
      await tester.ensureVisible(apply);
      await tester.pumpAndSettle();
      expect(apply.hitTestable(), findsOneWidget);
    });
  });

  group('the hint of the styles to hide', () {
    for (final (rotation, text) in [
      (true, 'Your favorites keep rotating.'),
      (false, 'in the gallery and in Surprise me. One'),
    ]) {
      testWidgets('rotation $rotation', (tester) async {
        useViewport(tester, const Size(360, 804));
        final harness = await openHarness(
          tester,
          showRotationSettings: rotation,
        );
        await pumpApp(tester, harness);
        await tester.tap(find.widgetWithText(PButton, 'All'));
        await tester.pumpAndSettle();
        final hide = find.widgetWithText(PButton, "Styles I don't want to see");
        await tester.ensureVisible(hide);
        await tester.tap(hide);
        await tester.pumpAndSettle();
        expect(find.textContaining(text), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('F4: hiding one style keeps the gallery buttons in a row', () {
    for (final (language, short, full, surprise) in [
      (
        AppLanguage.es,
        'Sin 1 estilo',
        'Filtro: Todos menos Terrazo',
        'Sorpréndeme',
      ),
      (AppLanguage.en, 'All but 1', 'Filter: All but Terrazzo', 'Surprise me'),
    ]) {
      testWidgets('360 dp (${language.name})', (tester) async {
        useViewport(tester, const Size(360, 804));
        final handle = tester.ensureSemantics();
        final harness = await openHarness(
          tester,
          settings: (s) =>
              s.copyWith(language: language, excludedStyles: ['terrazo']),
        );
        await pumpApp(tester, harness);
        final filter = find.widgetWithText(PButton, short);
        expect(filter, findsOneWidget);
        expect(
          tester.getTopLeft(filter).dy,
          tester.getTopLeft(find.widgetWithText(PButton, surprise)).dy,
        );
        expect(find.bySemanticsLabel(full), findsOneWidget);
        handle.dispose();
      });
    }
  });
}
