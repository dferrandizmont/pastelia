import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/ui/screens/photo_pick_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart' show PButton;

import '../support/scripted_photo_colors.dart';
import 'harness.dart';

/// The six main colors of the test photo, all different.
final _dominant = [
  fromRgb(79, 179, 193),
  fromRgb(244, 167, 167),
  fromRgb(255, 240, 181),
  fromRgb(190, 220, 160),
  fromRgb(200, 170, 230),
  fromRgb(240, 200, 150),
];

/// A color for each place of the photo: the left third reads the first color,
/// the middle one the second, the right one the sixth (never in a palette of
/// the first four swatches).
OkLch _sampler(double x, double y) =>
    x < .33 ? _dominant[0] : (x < .66 ? _dominant[1] : _dominant[5]);

class _Host extends StatelessWidget {
  const _Host({required this.image, required this.source, required this.out});

  final ui.Image image;
  final ScriptedPhotoColors source;
  final List<List<OkLch>?> out;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          final colors = await Navigator.of(context).push<List<OkLch>>(
            MaterialPageRoute(
              builder: (_) => PhotoPickScreen(image: image, source: source),
            ),
          );
          out.add(colors);
        },
        child: const Text('host-open'),
      ),
    ),
  );
}

Future<(ScriptedPhotoColors, List<List<OkLch>?>)> _open(
  WidgetTester tester, {
  double textScale = 1,
}) async {
  usePhone(tester, textScale: textScale);
  final source = ScriptedPhotoColors(dominant: _dominant, sampler: _sampler);
  final harness = await openHarness(tester, photos: source);
  final image = await makePhoto(tester);
  final out = <List<OkLch>?>[];
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: _Host(image: image, source: source, out: out),
    ),
  );
  await tester.tap(find.text('host-open'));
  await tester.pumpAndSettle();
  return (source, out);
}

Finder _area() => find.byKey(const ValueKey('photo-area'));
Finder _swatch(int i) => find.byKey(ValueKey('photo-swatch-$i'));

void main() {
  setUpAll(loadBricolage);

  group('F4: the photo keeps its size', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('while colors are picked, added and removed, ${scale}x', (
        tester,
      ) async {
        await _open(tester, textScale: scale);
        final sizes = <String, Size>{};
        void note(String step) => sizes[step] = tester.getSize(_area());
        note('start');
        // A tap on the photo: the color on the finger.
        await tester.tapAt(tester.getTopLeft(_area()) + const Offset(60, 100));
        await tester.pumpAndSettle();
        note('picked');
        for (var i = 0; i < 4; i++) {
          await tester.ensureVisible(_swatch(i));
          await tester.tap(_swatch(i));
          await tester.pumpAndSettle();
          note('added ${i + 1}');
        }
        // A pick with the palette full, then with nothing picked yet.
        await tester.tapAt(tester.getTopLeft(_area()) + const Offset(330, 100));
        await tester.pumpAndSettle();
        note('picked when full');
        await tester.tap(find.byKey(const ValueKey('photo-palette-0')));
        await tester.pumpAndSettle();
        note('removed');
        for (final entry in sizes.entries) {
          expect(
            entry.value,
            sizes['start'],
            reason: '«${entry.key}» changed the photo area',
          );
        }
      });
    }
  });

  group('F3: the loupe shows the real colors', () {
    testWidgets('its decoration has no shadow over the lens', (tester) async {
      await _open(tester);
      final gesture = await tester.startGesture(
        tester.getTopLeft(_area()) + const Offset(60, 100),
      );
      await tester.pump();
      final magnifier = tester.widget<RawMagnifier>(find.byType(RawMagnifier));
      // A shadow is painted over the lens and tinted the photo by 60 %.
      expect(magnifier.decoration.shadows, isNull);
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('F5: a removal clears the color on the finger', () {
    Finder marker() => find.descendant(
      of: _area(),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );

    // The first touch picks the left third, the second the middle one.
    Future<void> touch(WidgetTester tester, double dx) async {
      await tester.tapAt(tester.getTopLeft(_area()) + Offset(dx, 100));
      await tester.pumpAndSettle();
    }

    testWidgets('from the palette strip', (tester) async {
      await _open(tester);
      await touch(tester, 40);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      // A second color is on the finger, never added.
      await touch(tester, 180);
      expect(find.text('Add'), findsOneWidget);
      expect(marker(), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('photo-palette-0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('photo-palette-0')), findsNothing);
      expect(find.text('Add'), findsNothing);
      expect(find.text('Added'), findsNothing);
      expect(marker(), findsNothing);
      expect(find.textContaining('Tap the photo'), findsOneWidget);
    });

    testWidgets('but a color waiting for room in a full palette stays', (
      tester,
    ) async {
      await _open(tester);
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(_swatch(i));
        await tester.tap(_swatch(i));
        await tester.pumpAndSettle();
      }
      // The sixth color of the photo is on the finger: no room for it yet.
      await touch(tester, 330);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Add')).onPressed,
        isNull,
      );
      expect(marker(), findsOneWidget);
      // The message asks for this removal, and then it can be added.
      await tester.tap(find.byKey(const ValueKey('photo-palette-0')));
      await tester.pumpAndSettle();
      expect(marker(), findsOneWidget);
      expect(
        tester.widget<PButton>(find.widgetWithText(PButton, 'Add')).onPressed,
        isNotNull,
      );
    });

    testWidgets('from a swatch that is ticked', (tester) async {
      await _open(tester);
      await tester.ensureVisible(_swatch(2));
      await tester.tap(_swatch(2));
      await tester.pumpAndSettle();
      await touch(tester, 180);
      expect(find.text('Add'), findsOneWidget);
      await tester.ensureVisible(_swatch(2));
      await tester.tap(_swatch(2));
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsNothing);
      expect(marker(), findsNothing);
    });
  });

  group('F6: leaving with picked colors asks first', () {
    Future<void> pickOne(WidgetTester tester) async {
      await tester.ensureVisible(_swatch(0));
      await tester.tap(_swatch(0));
      await tester.pumpAndSettle();
    }

    final dialog = find.byType(AlertDialog);

    Future<void> leave(WidgetTester tester, String how) async {
      switch (how) {
        case 'Cancel':
          await tester.tap(find.text('Cancel'));
        case 'arrow':
          await tester.tap(find.bySemanticsLabel('Back'));
        default:
          await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
    }

    for (final how in ['Cancel', 'arrow', 'system back']) {
      testWidgets('$how with a color picked: asks, and keeps on «Keep»', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final (_, out) = await _open(tester);
        await pickOne(tester);
        await leave(tester, how);
        expect(dialog, findsOneWidget);
        expect(find.text('Discard these colors?'), findsOneWidget);
        await tester.tap(find.text('Keep picking'));
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(find.byType(PhotoPickScreen), findsOneWidget);
        // The pick is still there.
        expect(find.byKey(const ValueKey('photo-palette-0')), findsOneWidget);
        expect(out, isEmpty);
        handle.dispose();
      });

      testWidgets('$how with a color picked: «Discard» leaves with nothing', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final (_, out) = await _open(tester);
        await pickOne(tester);
        await leave(tester, how);
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.byType(PhotoPickScreen), findsNothing);
        expect(out, [null]);
        handle.dispose();
      });

      testWidgets('$how with nothing picked leaves at once', (tester) async {
        final handle = tester.ensureSemantics();
        final (_, out) = await _open(tester);
        await leave(tester, how);
        expect(dialog, findsNothing);
        expect(find.byType(PhotoPickScreen), findsNothing);
        expect(out, [null]);
        handle.dispose();
      });
    }

    testWidgets('after removing every pick it leaves at once again', (
      tester,
    ) async {
      final (_, out) = await _open(tester);
      await pickOne(tester);
      await tester.tap(find.byKey(const ValueKey('photo-palette-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(out, [null]);
    });

    testWidgets('«Use this palette» does not ask', (tester) async {
      final (_, out) = await _open(tester);
      await pickOne(tester);
      await tester.tap(find.text('Use this palette'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(out.single, hasLength(1));
    });

    testWidgets('is in Spanish, and fits 200 % text', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, textScale: 2);
      final source = ScriptedPhotoColors(dominant: _dominant);
      final harness = await openHarness(
        tester,
        photos: source,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      await tester.pumpWidget(
        TestApp(
          harness: harness,
          home: PhotoPickScreen(image: await makePhoto(tester), source: source),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(_swatch(0));
      await tester.tap(_swatch(0));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('¿Descartar estos colores?'), findsOneWidget);
      expect(find.text('Seguir eligiendo'), findsOneWidget);
      expect(find.text('Descartar'), findsOneWidget);
      // Both answers are reachable buttons.
      for (final label in ['Seguir eligiendo', 'Descartar']) {
        final rect = tester.getRect(find.widgetWithText(TextButton, label));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(390));
      }
      handle.dispose();
    });
  });
}
