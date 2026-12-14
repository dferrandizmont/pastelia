import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/review_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/favorites_backup_files.dart';
import 'package:pastelia/review/review_service.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/screens/settings_screen.dart';

import 'harness.dart';

const _channel = MethodChannel('es.pastelia.app/favorites_backup');

/// Plays the system's file picker: [handler] answers each call by method.
final class FakePicker {
  final calls = <String>[];
  final saved = <String>[];
  Object? Function(String method)? script;

  void install() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      if (call.method == 'save') {
        saved.add(utf8.decode(call.arguments['bytes'] as List<int>));
      }
      final answer = script?.call(call.method);
      if (answer is PlatformException) throw answer;
      return answer;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }
}

final class _ListingPlatform implements StoreReviewPlatform {
  var listings = 0;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> requestReview() async {}

  @override
  Future<void> openStoreListing() async => listings++;
}

String _backup(Iterable<String> codes) => jsonEncode({
  'version': 1,
  'favorites': [
    for (final code in codes) {'code': code, 'addedAt': '2026-12-04T10:00:00Z'},
  ],
});

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

Future<Harness> _openSettings(
  WidgetTester tester, {
  Iterable<Recipe> favorites = const [],
  ReviewService? review,
  AppLanguage language = AppLanguage.system,
  double textScale = 1,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(
    tester,
    favorites: favorites,
    review: review,
    settings: (s) => s.copyWith(language: language),
  );
  await tester.pumpWidget(
    TestApp(harness: harness, home: const SettingsScreen()),
  );
  await tester.pumpAndSettle();
  return harness;
}

Future<Harness> _openSettingsFromGallery(WidgetTester tester) async {
  usePhone(tester);
  final harness = await openHarness(
    tester,
    settings: (s) => s.copyWith(language: AppLanguage.en),
  );
  await pumpApp(tester, harness);
  await tester.tap(find.bySemanticsLabel('Settings'));
  await tester.pumpAndSettle();
  expect(find.byType(SettingsScreen), findsOneWidget);
  return harness;
}

bool _snackBarShown() => find.byType(SnackBar).evaluate().isNotEmpty;

Future<void> _tapRow(WidgetTester tester, String title) async {
  final row = find.text(title);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
}

void main() {
  setUpAll(loadBricolage);

  group('Export', () {
    testWidgets('says why it is off when there are no favorites', (
      tester,
    ) async {
      final picker = FakePicker()..install();
      final semantics = tester.ensureSemantics();
      await _openSettings(tester);
      expect(
        find.text('Nothing to export yet: heart a wallpaper first'),
        findsOneWidget,
      );
      await tester.tap(find.text('Export favorites'));
      await tester.pumpAndSettle();
      expect(picker.calls, isNot(contains('save')));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(RegExp('^Export favorites')))
            .flagsCollection
            .isEnabled,
        isNot(Tristate.isTrue),
      );
      semantics.dispose();
    });

    testWidgets('saves the backup of the store and confirms it', (
      tester,
    ) async {
      final picker = FakePicker()
        ..install()
        ..script = (_) => true;
      final harness = await _openSettings(
        tester,
        favorites: [Recipe(seed: 4), Recipe(seed: 9)],
      );
      expect(find.text('Save a copy in a file'), findsOneWidget);
      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(picker.saved, [harness.services.favorites.exportJson()]);
      expect(find.text('Backup saved.'), findsOneWidget);
    });

    testWidgets('exports a collection with only newer recipes', (tester) async {
      final picker = FakePicker()
        ..install()
        ..script = (method) => method == 'save' ? true : null;
      final harness = await _openSettings(tester);
      final favorites = harness.services.favorites;
      const code = 'm99-0000000a-d';
      await tester.runAsync(() => favorites.importJson(_backup([code])));
      await tester.pumpAndSettle();

      expect(favorites.value, isEmpty);
      expect(find.text('Save a copy in a file'), findsOneWidget);
      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(picker.saved, [favorites.exportJson()]);
      expect(picker.saved.single, contains(code));
      expect(find.text('Backup saved.'), findsOneWidget);
    });

    testWidgets('a backup over the UTF-8 limit is never sent to Files', (
      tester,
    ) async {
      final picker = FakePicker()..install();
      final harness = await _openSettings(tester, favorites: [Recipe(seed: 4)]);
      final favorites = harness.services.favorites;
      const limit = FavoritesBackupFiles.maxBackupBytes;
      // Future recipes keep their extra fields verbatim when re-exported.
      final json = jsonEncode({
        'version': 1,
        'favorites': [
          {
            'code': 'm99-0000000a-d',
            'addedAt': '2026-12-04T10:00:00Z',
            'note': 'é' * (limit ~/ 2),
          },
        ],
      });
      await tester.runAsync(() => favorites.importJson(json));
      await tester.pumpAndSettle();
      expect(favorites.exportJson().length, lessThan(limit));
      expect(utf8.encode(favorites.exportJson()).length, greaterThan(limit));

      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(picker.calls, isNot(contains('save')));
      expect(
        find.text(
          "Your favorites backup exceeds the 2 MiB limit and couldn't be saved.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('a closed picker is silent', (tester) async {
      final picker = FakePicker()
        ..install()
        ..script = (_) => null;
      await _openSettings(tester, favorites: [Recipe(seed: 4)]);
      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(picker.calls, contains('save'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a failed write says so', (tester) async {
      FakePicker()
        ..install()
        ..script = (_) => PlatformException(code: 'IO_ERROR');
      await _openSettings(tester, favorites: [Recipe(seed: 4)]);
      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(
        find.text('The backup couldn\'t be saved. Try again.'),
        findsOneWidget,
      );
    });

    testWidgets('no picker on the device is explained, not hidden', (
      tester,
    ) async {
      FakePicker()
        ..install()
        ..script = (_) => PlatformException(code: 'UNAVAILABLE');
      await _openSettings(tester, favorites: [Recipe(seed: 4)]);
      await _tapRow(tester, 'Export favorites');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('file picker isn\'t available'),
        findsOneWidget,
      );
    });
  });

  group('Import', () {
    Future<void> importing(WidgetTester tester, Harness harness) async {
      await _tapRow(tester, 'Import favorites');
      await settleIo(tester, until: _snackBarShown);
      await tester.pumpAndSettle();
    }

    testWidgets('counts restored favorites and duplicates in the store', (
      tester,
    ) async {
      final present = Recipe(seed: 4);
      final fresh = [Recipe(seed: 21), Recipe(seed: 22)];
      FakePicker()
        ..install()
        ..script = (method) => method == 'open'
            ? _bytes(_backup([present, ...fresh].map((r) => r.toCode())))
            : null;
      final harness = await _openSettings(tester, favorites: [present]);
      await importing(tester, harness);
      expect(
        find.text('2 favorites restored. 1 duplicate skipped.'),
        findsOneWidget,
      );
      expect(harness.services.favorites.value, hasLength(3));
    });

    testWidgets('a backup with nothing new says so', (tester) async {
      final present = [Recipe(seed: 4), Recipe(seed: 5)];
      FakePicker()
        ..install()
        ..script = (method) => method == 'open'
            ? _bytes(_backup(present.map((r) => r.toCode())))
            : null;
      final harness = await _openSettings(tester, favorites: present);
      await importing(tester, harness);
      expect(find.text('2 duplicates skipped.'), findsOneWidget);
      expect(harness.services.favorites.value, hasLength(2));
    });

    for (final (copies, summary) in [
      (2, 'Se omitió 1 duplicado.'),
      (3, 'Se omitieron 2 duplicados.'),
    ]) {
      testWidgets('skips repeated entries in an empty collection ($copies)', (
        tester,
      ) async {
        final code = Recipe(seed: 4).toCode();
        FakePicker()
          ..install()
          ..script = (method) => method == 'open'
              ? _bytes(_backup(List.filled(copies, code)))
              : null;
        final harness = await _openSettings(tester, language: AppLanguage.es);

        await _tapRow(tester, 'Importar favoritos');
        await settleIo(tester, until: _snackBarShown);
        await tester.pumpAndSettle();
        expect(find.text('1 favorito recuperado. $summary'), findsOneWidget);
        expect(harness.services.favorites.value.single.code, code);
      });
    }

    testWidgets('recipes of a newer version are kept and said apart', (
      tester,
    ) async {
      FakePicker()
        ..install()
        ..script = (method) => method == 'open'
            ? _bytes(_backup([Recipe(seed: 8).toCode(), 'm99-0000000a-d']))
            : null;
      final harness = await _openSettings(tester);
      await importing(tester, harness);
      expect(
        find.textContaining('1 favorite restored. 1 comes from a newer'),
        findsOneWidget,
      );
      expect(harness.services.favorites.exportJson(), contains('m99-'));
    });

    testWidgets('an empty backup says it has nothing', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) => method == 'open' ? _bytes(_backup([])) : null;
      final harness = await _openSettings(tester);
      await importing(tester, harness);
      expect(find.text('That backup has no favorites.'), findsOneWidget);
    });

    testWidgets('an invalid file changes nothing and says so', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) =>
            method == 'open' ? _bytes('{"version":1,"favorites":[') : null;
      final harness = await _openSettings(tester, favorites: [Recipe(seed: 4)]);
      final before = harness.services.favorites.exportJson();
      await importing(tester, harness);
      expect(
        find.text(
          'That file isn\'t a Pastelia favorites backup, so nothing was changed.',
        ),
        findsOneWidget,
      );
      expect(harness.services.favorites.exportJson(), before);
    });

    testWidgets('a binary file is an invalid one', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) =>
            method == 'open' ? Uint8List.fromList([0x61, 0x00, 0x62]) : null;
      final harness = await _openSettings(tester);
      await importing(tester, harness);
      expect(
        find.textContaining('isn\'t a Pastelia favorites'),
        findsOneWidget,
      );
    });

    testWidgets('a file that is too big says so', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) =>
            method == 'open' ? PlatformException(code: 'TOO_LARGE') : null;
      final harness = await _openSettings(tester);
      await importing(tester, harness);
      expect(find.textContaining('too big to be a favorites'), findsOneWidget);
    });

    testWidgets('a closed picker is silent', (tester) async {
      final picker = FakePicker()
        ..install()
        ..script = (_) => null;
      final harness = await _openSettings(tester);
      await importing(tester, harness);
      expect(picker.calls, contains('open'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('an import is told to the store once, not by the screen', (
      tester,
    ) async {
      FakePicker()
        ..install()
        ..script = (method) => method == 'open'
            ? _bytes(_backup([Recipe(seed: 4).toCode()]))
            : null;
      final harness = await _openSettings(tester);
      var imports = 0;
      harness.services.favorites.onImported = () => imports++;
      await importing(tester, harness);
      expect(imports, 1);
    });

    testWidgets('a read-only store says it cannot save', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) => method == 'open'
            ? _bytes(_backup([Recipe(seed: 4).toCode()]))
            : null;
      usePhone(tester);
      final harness = await openHarness(tester, readOnly: true);
      await tester.pumpWidget(
        TestApp(harness: harness, home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      await importing(tester, harness);
      expect(find.text('Favorites can\'t be saved right now.'), findsOneWidget);
    });
  });

  group('A picker that finished while the app was recreated', () {
    testWidgets(
      'restores Settings from the gallery and imports the selection',
      (tester) async {
        final original = Completer<Object?>();
        final recovered = Completer<Object?>();
        var recreating = false;
        final picker = FakePicker()
          ..install()
          ..script = (method) => switch (method) {
            'open' => original.future,
            'recoverLostSelection' when recreating => recovered.future,
            _ => null,
          };
        final harness = await _openSettingsFromGallery(tester);
        await _tapRow(tester, 'Import favorites');
        expect(picker.calls, ['recoverLostSelection', 'open']);

        recreating = true;
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(picker.calls.last, 'recoverLostSelection');
        original.complete(null);
        recovered.complete(_bytes(_backup([Recipe(seed: 4).toCode()])));
        await settleIo(tester, until: _snackBarShown);
        await tester.pumpAndSettle();
        expect(find.text('1 favorite restored.'), findsOneWidget);
        expect(harness.services.favorites.value, hasLength(1));
      },
    );

    testWidgets('a recovered selection is imported after closing Settings', (
      tester,
    ) async {
      final recovered = Completer<Object?>();
      final picker = FakePicker()
        ..install()
        ..script = (method) =>
            method == 'recoverLostSelection' ? recovered.future : null;
      final harness = await _openSettingsFromGallery(tester);
      expect(picker.calls, ['recoverLostSelection']);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen, skipOffstage: false), findsNothing);
      expect(find.byType(GalleryScreen), findsOneWidget);

      final favorites = harness.services.favorites;
      final code = Recipe(seed: 4).toCode();
      recovered.complete(_bytes(_backup([code])));
      await settleIo(tester, until: () => favorites.value.isNotEmpty);
      expect(favorites.value.single.code, code);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a recovered file read error is shown', (tester) async {
      FakePicker()
        ..install()
        ..script = (_) => PlatformException(code: 'IO');
      await _openSettings(tester);
      expect(
        find.text("The file couldn't be read. Try again."),
        findsOneWidget,
      );
    });

    testWidgets('a saved backup is confirmed', (tester) async {
      FakePicker()
        ..install()
        ..script = (method) => method == 'recoverLostSelection' ? true : null;
      await _openSettings(tester);
      await tester.pumpAndSettle();
      expect(find.text('Backup saved.'), findsOneWidget);
    });

    testWidgets('nothing lost, or no plugin, shows nothing', (tester) async {
      // No handler at all: the plugin is missing, as on a device without it.
      await _openSettings(tester);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Rate Pastelia', () {
    testWidgets('opens the store page through the review service', (
      tester,
    ) async {
      final platform = _ListingPlatform();
      final review = ReviewService(
        store: ReviewStore.unavailable(StateError('not used')),
        platform: platform,
      );
      await _openSettings(tester, review: review);
      await _tapRow(tester, 'Rate Pastelia');
      await tester.pumpAndSettle();
      expect(platform.listings, 1);
    });

    testWidgets('does nothing visible where there is no store', (tester) async {
      await _openSettings(tester);
      await _tapRow(tester, 'Rate Pastelia');
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Open a recipe', () {
    Future<void> openDialog(WidgetTester tester) async {
      await _tapRow(tester, 'Open a recipe');
      await tester.pumpAndSettle();
    }

    testWidgets('a pasted code opens the detail with that recipe', (
      tester,
    ) async {
      final recipe = Recipe(seed: 12).anotherVersion(2)!.copyWith(grain: .7);
      await _openSettings(tester);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField), '  ${recipe.toCode()}\n');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final detail = tester.widget<DetailScreen>(find.byType(DetailScreen));
      expect(detail.recipe.toCode(), recipe.toCode());
    });

    testWidgets('the recipe detail and Settings both survive restoration', (
      tester,
    ) async {
      final recipe = Recipe(seed: 15, style: 'seda');
      await _openSettingsFromGallery(tester);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField), recipe.toCode());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      final detail = tester.widget<DetailScreen>(find.byType(DetailScreen));
      expect(detail.recipe.toCode(), recipe.toCode());
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('a code broken over two lines still opens', (tester) async {
      final recipe = Recipe(seed: 12).anotherVersion(1)!;
      final code = recipe.toCode();
      await _openSettings(tester);
      await openDialog(tester);
      await tester.enterText(
        find.byType(TextField),
        '${code.substring(0, 12)}\n${code.substring(12)}',
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DetailScreen>(find.byType(DetailScreen)).recipe.toCode(),
        code,
      );
    });

    testWidgets('an invalid code says so and keeps the dialog', (tester) async {
      await _openSettings(tester);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField), 'esto no es una receta');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.text('That isn\'t a valid recipe. Copy the whole code again.'),
        findsOneWidget,
      );
      expect(find.byType(DetailScreen), findsNothing);
      // The message goes away as soon as the text changes.
      await tester.enterText(find.byType(TextField), 'm1');
      await tester.pump();
      expect(find.textContaining('valid recipe'), findsNothing);
    });

    testWidgets('a cut code is invalid, not a crash', (tester) async {
      final code = Recipe(seed: 12).anotherVersion(1)!.toCode();
      await _openSettings(tester);
      await openDialog(tester);
      await tester.enterText(
        find.byType(TextField),
        code.substring(0, code.length - 6),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('valid recipe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a code of a newer version asks to update', (tester) async {
      await _openSettings(tester);
      await openDialog(tester);
      await tester.enterText(find.byType(TextField), 'm99-0000000a-d');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('newer version of Pastelia'), findsOneWidget);
      expect(find.byType(DetailScreen), findsNothing);
    });

    testWidgets('an empty field asks for a code and Cancel closes', (
      tester,
    ) async {
      await _openSettings(tester);
      await openDialog(tester);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Paste a code first.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(DetailScreen), findsNothing);
    });

    testWidgets('the clipboard is never read by the app', (tester) async {
      final reads = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          reads.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _openSettings(tester);
      await openDialog(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      // The text field may ask whether there is something to paste; it never
      // reads it.
      expect(reads, isNot(contains('Clipboard.getData')));
    });
  });

  for (final (name, scale) in [('en', 2.0), ('es', 2.0)]) {
    testWidgets('Settings does not break at 200 % text ($name)', (
      tester,
    ) async {
      FakePicker().install();
      final harness = await _openSettings(
        tester,
        favorites: [Recipe(seed: 4)],
        textScale: scale,
      );
      if (name == 'es') {
        await tester.tap(find.text('Language'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Español'));
        // Choosing a language also closes its list.
        await settleIo(
          tester,
          until: () =>
              harness.services.settings.value.language == AppLanguage.es,
        );
        await tester.pumpAndSettle();
        expect(find.text('Favoritos y recetas'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      // Every new row can be scrolled to and keeps its 56 px.
      for (final title
          in name == 'es'
              ? ['Exportar favoritos', 'Importar favoritos', 'Abrir receta']
              : ['Export favorites', 'Import favorites', 'Open a recipe']) {
        await tester.ensureVisible(find.text(title));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: title);
      }
      expect(harness.services.favorites.value, isNotEmpty);
    });
  }
}
