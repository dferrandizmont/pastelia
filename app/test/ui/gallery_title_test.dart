import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';

import 'harness.dart';

/// QA 1.3.0, F2: at font 1.3x the gallery title broke as «Pasteli / a» because
/// it shared the row 50/50 with a spacer. The name never breaks mid-word.
void main() {
  setUpAll(loadBricolage);

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('gallery title stays on one line at 360 dp, ${scale}x text', (
      tester,
    ) async {
      useViewport(tester, const Size(360, 800), textScale: scale);
      final harness = await openHarness(tester);
      await pumpApp(tester, harness);
      expect(tester.takeException(), isNull);
      expect(find.byType(GalleryScreen), findsOneWidget);
      final title = find.descendant(
        of: find.byType(PTitleCard),
        matching: find.byType(RichText),
      );
      final paragraph = tester.renderObject<RenderParagraph>(title);
      // 24 px of line height before the text scale: one line, not two.
      expect(
        paragraph.size.height,
        lessThanOrEqualTo(paragraph.textScaler.scale(24) + 0.5),
        reason: 'one line at ${scale}x',
      );
      final card = tester.getRect(find.byType(PTitleCard));
      expect(card.left, greaterThanOrEqualTo(0));
      // Leaves room for the two icon buttons at the right.
      expect(card.right, lessThanOrEqualTo(360 - 16 - 2 * 48 - 8));
    });
  }
}
