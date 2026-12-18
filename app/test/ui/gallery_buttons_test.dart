import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/ui/labels.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/icons.dart';

import 'harness.dart';

const _styles = [
  'malla',
  'papel',
  'modulo',
  'relieve',
  'vidrio',
  'tinta',
  'seda',
  'capas',
  'dunas',
  'composicion',
  'bloques',
  'organico',
];

/// The two buttons under the strip: the filter has the chevron, «Surprise me»
/// has the shuffle icon and no chevron («Open» has no icon at all).
Finder _filterButton() => find.byWidgetPredicate(
  (w) => w is PButton && w.trailing != null,
  description: 'filter button',
);

Finder _surpriseButton() => find.byWidgetPredicate(
  (w) => w is PButton && w.icon != null && w.trailing == null,
  description: 'surprise button',
);

RenderParagraph _paragraph(WidgetTester tester, Finder button) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.descendant(of: button, matching: find.byType(Text)),
        matching: find.byType(RichText),
      ),
    );

/// Button text is 20 px of line height before the text scale, so the height of
/// the paragraph says how many lines it was laid out in.
int _lines(RenderParagraph paragraph) =>
    (paragraph.size.height / paragraph.textScaler.scale(20)).round();

/// A word that fits the paragraph on its own is never split by the line
/// breaker, so a label whose every word fits breaks only between words.
void _expectNoWordBreaks(RenderParagraph paragraph, String reason) {
  final span = paragraph.text as TextSpan;
  for (final word in span.toPlainText().split(' ')) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: span.style),
      textDirection: TextDirection.ltr,
      textScaler: paragraph.textScaler,
    )..layout();
    expect(
      painter.width,
      lessThanOrEqualTo(paragraph.size.width),
      reason: '$reason: «$word» does not fit whole',
    );
    painter.dispose();
  }
}

/// The filter label the gallery shows for a style and a family.
String _filterLabel(AppL10n l10n, String? style, ColorFamily? family) {
  final parts = [
    if (style != null) styleLabel(l10n, style),
    if (family != null) familyLabel(l10n, family),
  ];
  return parts.isEmpty ? l10n.filterAll : parts.join(' · ');
}

/// The pair of buttons alone, in the 308 px the gallery card leaves on a
/// 360 px screen (12 px margin and 14 px padding on each side).
Widget _pair(Locale locale, String? style, ColorFamily? family) => MaterialApp(
  localizationsDelegates: const [
    AppL10n.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: AppL10n.supportedLocales,
  locale: locale,
  theme: buildTheme(Brightness.light),
  home: Builder(
    builder: (context) {
      final l10n = AppL10n.of(context);
      final label = _filterLabel(l10n, style, family);
      return Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 308,
          child: PButtonPair(
            first: PButton(
              label: label,
              primary: false,
              height: 48,
              onPressed: () {},
              semanticsLabel: l10n.galleryFilter(label),
              trailing: PIcons.chevronDown,
            ),
            second: PButton(
              label: l10n.surpriseMe,
              icon: PIcons.shuffle,
              height: 48,
              onPressed: () {},
            ),
          ),
        ),
      );
    },
  ),
);

void main() {
  setUpAll(loadBricolage);

  for (final locale in [const Locale('es'), const Locale('en')]) {
    testWidgets(
      'every style and family keeps both labels on one line at 360 dp '
      '(${locale.languageCode})',
      (tester) async {
        useViewport(tester, const Size(360, 800));
        var inline = 0;
        var stacked = 0;
        final filters = <(String?, ColorFamily?)>[
          (null, null),
          for (final style in _styles) (style, null),
          for (final family in ColorFamily.values) (null, family),
          for (final style in _styles)
            for (final family in ColorFamily.values) (style, family),
        ];
        for (final (style, family) in filters) {
          await tester.pumpWidget(_pair(locale, style, family));
          await tester.pumpAndSettle();
          final reason = '${locale.languageCode} $style/$family';
          expect(tester.takeException(), isNull, reason: reason);
          final filter = _filterButton();
          final surprise = _surpriseButton();
          expect(_lines(_paragraph(tester, filter)), 1, reason: reason);
          expect(_lines(_paragraph(tester, surprise)), 1, reason: reason);
          final sideBySide =
              tester.getTopLeft(filter).dy == tester.getTopLeft(surprise).dy;
          sideBySide ? inline++ : stacked++;
        }
        // Short filters keep the buttons in a row; long ones stack.
        expect(inline, greaterThan(0));
        expect(stacked, greaterThan(0));
      },
    );

    testWidgets(
      'at 1.3x text the labels break only between words '
      '(${locale.languageCode})',
      (tester) async {
        useViewport(tester, const Size(360, 800), textScale: 1.3);
        for (final family in ColorFamily.values) {
          await tester.pumpWidget(_pair(locale, 'composicion', family));
          await tester.pumpAndSettle();
          final reason = '${locale.languageCode} composicion/$family';
          expect(tester.takeException(), isNull, reason: reason);
          final filter = _filterButton();
          final surprise = _surpriseButton();
          // Large text: stacked, each button as wide as the card.
          expect(
            tester.getTopLeft(surprise).dy,
            greaterThan(tester.getTopLeft(filter).dy),
            reason: reason,
          );
          _expectNoWordBreaks(_paragraph(tester, filter), reason);
          _expectNoWordBreaks(_paragraph(tester, surprise), reason);
          expect(_lines(_paragraph(tester, surprise)), 1, reason: reason);
        }
      },
    );

    // The same, in the real gallery with the longest style and family names.
    for (final (family, scale) in [
      (ColorFamily.sand, 1.0),
      (ColorFamily.terrosa, 1.0),
      (ColorFamily.sand, 1.3),
    ]) {
      testWidgets(
        'gallery at 360 x 800, ${family.name}, ${scale}x text, no label '
        'wraps (${locale.languageCode})',
        (tester) async {
          useViewport(tester, const Size(360, 800), textScale: scale);
          final language = locale.languageCode == 'es'
              ? AppLanguage.es
              : AppLanguage.en;
          final harness = await openHarness(
            tester,
            settings: (s) => s.copyWith(
              language: language,
              galleryPosition: (
                index: 0,
                style: 'composicion',
                family: family,
                code: null,
                excluded: '',
              ),
            ),
          );
          await pumpApp(tester, harness);
          expect(tester.takeException(), isNull);
          expect(find.byType(GalleryScreen), findsOneWidget);
          final filter = _filterButton();
          final surprise = _surpriseButton();
          expect(_lines(_paragraph(tester, surprise)), 1);
          if (scale == 1) {
            expect(_lines(_paragraph(tester, filter)), 1);
          } else {
            _expectNoWordBreaks(_paragraph(tester, filter), 'filter');
          }
          for (final button in [filter, surprise]) {
            final rect = tester.getRect(button);
            expect(rect.left, greaterThanOrEqualTo(0));
            expect(rect.right, lessThanOrEqualTo(360));
          }
        },
      );
    }
  }
}
