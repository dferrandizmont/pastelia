import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_target.dart';

void main() {
  late Directory directory;

  setUp(
    () async => directory = await Directory.systemTemp.createTemp('settings-'),
  );
  tearDown(() async => directory.delete(recursive: true));

  test(
    'defaults and all settings including the last wallpaper persist',
    () async {
      final store = await SettingsStore.open(directory);
      expect(store.value.theme, AppTheme.system);
      expect(store.value.language, AppLanguage.system);
      expect(store.value.welcomeSeen, isFalse);
      expect(store.value.rotationMode, RotationMode.never);
      expect(store.value.rotationSource, RotationSource.favorites);
      expect(store.value.rotationCount, 14);
      expect(store.value.rotationHintSeen, isFalse);
      expect(store.value.lastApplied, isNull);
      expect(store.value.galleryPosition, (
        index: 0,
        style: null,
        family: null,
        code: null,
        excluded: '',
      ));

      final recipe = Recipe(seed: 27).anotherVersion(109)!;
      final position = (
        index: 74,
        style: 'malla',
        family: ColorFamily.lilac,
        code: Recipe(seed: 32).toCode(),
        excluded: '',
      );
      var notifications = 0;
      store.addListener(() => notifications++);
      await Future.wait([
        store.update(
          (settings) => settings.copyWith(
            theme: AppTheme.dark,
            language: AppLanguage.es,
            welcomeSeen: true,
            rotationMode: RotationMode.onUnlock,
            rotationSource: RotationSource.surprise,
            rotationCount: 27,
            rotationHintSeen: true,
            galleryPosition: position,
          ),
        ),
        store.recordApplied(recipe, WallpaperTarget.lock),
      ]);
      expect(notifications, 2);
      store.dispose();
      final reopened = await SettingsStore.open(directory);
      addTearDown(reopened.dispose);
      expect(reopened.value.theme, AppTheme.dark);
      expect(reopened.value.language, AppLanguage.es);
      expect(reopened.value.welcomeSeen, isTrue);
      expect(reopened.value.rotationMode, RotationMode.onUnlock);
      expect(reopened.value.rotationSource, RotationSource.surprise);
      expect(reopened.value.rotationCount, 27);
      expect(reopened.value.rotationHintSeen, isTrue);
      expect(reopened.value.lastApplied?.target, WallpaperTarget.lock);
      expect(reopened.value.lastApplied?.recipe.toCode(), recipe.toCode());
      expect(reopened.value.galleryPosition, position);
    },
  );

  test('rotation count clamps on update and when reopening settings', () async {
    final file = File.fromUri(directory.uri.resolve('settings.json'));
    var store = await SettingsStore.open(directory);
    for (final (input, expected) in [(0, 5), (99, 50)]) {
      await store.update((settings) => settings.copyWith(rotationCount: input));
      expect(store.value.rotationCount, expected);
      final saved =
          jsonDecode(await file.readAsString()) as Map<String, Object?>;
      expect(saved['rotationCount'], expected);
      store.dispose();

      saved['rotationCount'] = input;
      await file.writeAsString(jsonEncode(saved));
      store = await SettingsStore.open(directory);
      expect(store.recoveredFromCorruption, isFalse);
      expect(store.value.rotationCount, expected);
    }
    store.dispose();
  });

  for (final legacy in ['selectedStyles', 'all']) {
    test(
      'migrates $legacy to surprise and keeps the gallery filters',
      () async {
        final file = File.fromUri(directory.uri.resolve('settings.json'));
        final initial = await SettingsStore.open(directory);
        final old =
            jsonDecode(initial.encode(initial.value)) as Map<String, Object?>;
        initial.dispose();
        old['rotationSource'] = legacy;
        old['rotationStyles'] = ['malla'];
        old['galleryPosition'] = {
          'index': 3,
          'style': 'seda',
          'family': 'lilac',
        };
        await file.writeAsString(jsonEncode(old));

        final store = await SettingsStore.open(directory);
        addTearDown(store.dispose);
        expect(store.recoveredFromCorruption, isFalse);
        expect(store.value.rotationSource, RotationSource.surprise);
        expect(store.value.galleryPosition.style, 'seda');
        expect(store.value.galleryPosition.family, ColorFamily.lilac);
        await store.update(
          (settings) => settings.copyWith(rotationMode: RotationMode.daily),
        );
        final saved =
            jsonDecode(await file.readAsString()) as Map<String, Object?>;
        expect(saved['rotationSource'], 'surprise');
        expect(saved, isNot(contains('rotationStyles')));
      },
    );
  }

  test('old settings can open without a gallery position', () async {
    final file = File.fromUri(directory.uri.resolve('settings.json'));
    final initial = await SettingsStore.open(directory);
    final oldSettings = jsonDecode(
      initial.encode(initial.value.copyWith(theme: AppTheme.dark)),
    ) as Map<String, Object?>;
    oldSettings.remove('galleryPosition');
    oldSettings.remove('rotationCount');
    oldSettings['systemColorsFollowWallpaper'] = true;
    initial.dispose();
    await file.writeAsString(jsonEncode(oldSettings));

    final reopened = await SettingsStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.recoveredFromCorruption, isFalse);
    expect(reopened.value.theme, AppTheme.dark);
    expect(reopened.value.rotationCount, 14);
    expect(reopened.value.galleryPosition, (
      index: 0,
      style: null,
      family: null,
      code: null,
      excluded: '',
    ));
  });

  test('a future schema opens read-only without replacing its file', () async {
    final file = File.fromUri(directory.uri.resolve('settings.json'));
    const future = '{"version":42,"futureData":true}';
    await file.writeAsString(future);
    final store = await SettingsStore.open(directory);
    addTearDown(store.dispose);
    expect(store.isReadOnly, isTrue);
    expect(store.unsupportedSchemaVersion, 42);
    expect(store.recoveredFromCorruption, isFalse);
    expect(store.value.theme, AppTheme.system);
    await expectLater(
      store.update((settings) => settings.copyWith(theme: AppTheme.dark)),
      throwsStateError,
    );
    expect(await file.readAsString(), future);
    expect(store.value.theme, AppTheme.system);
    expect(await directory.list().length, 1);
  });

  test(
    'integer-valued decimal schema versions preserve the original bytes',
    () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      final initial = await SettingsStore.open(directory);
      final current = initial
          .encode(initial.value)
          .replaceFirst('"version":1', '"version":1.0');
      initial.dispose();
      for (final source in [current, '{"version":2.0,"futureData":true}']) {
        final bytes = source.codeUnits;
        await file.writeAsBytes(bytes);
        final store = await SettingsStore.open(directory);
        expect(store.isReadOnly, source != current);
        expect(store.unsupportedSchemaVersion, source == current ? null : 2);
        expect(store.recoveredFromCorruption, isFalse);
        if (store.isReadOnly) {
          await expectLater(store.update((value) => value), throwsStateError);
        }
        expect(await file.readAsBytes(), bytes);
        store.dispose();
      }
    },
  );

  group('gallery positions by filter', () {
    GalleryPosition place(
      int index, {
      String? style,
      ColorFamily? family,
      String? code,
    }) =>
        (index: index, style: style, family: family, code: code, excluded: '');

    test('the places of the filters persist, newest last', () async {
      final store = await SettingsStore.open(directory);
      final seda = place(18, style: 'seda', code: Recipe(seed: 3).toCode());
      final pink = place(9, family: ColorFamily.pink);
      await store.update(
        (s) => s.copyWith(
          galleryPosition: pink,
          galleryFilterPositions: [seda, pink],
        ),
      );
      store.dispose();
      final reopened = await SettingsStore.open(directory);
      addTearDown(reopened.dispose);
      expect(reopened.value.galleryFilterPositions, [seda, pink]);
      expect(reopened.value.positionFor('seda', null), seda);
      expect(reopened.value.positionFor(null, ColorFamily.pink), pink);
      expect(reopened.value.positionFor('malla', null), isNull);
    });

    test('a 1.3.0 file has no list and its place is still found', () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      final initial = await SettingsStore.open(directory);
      final old =
          jsonDecode(initial.encode(initial.value)) as Map<String, Object?>;
      initial.dispose();
      old.remove('galleryFilterPositions');
      old['galleryPosition'] = {
        'index': 2400,
        'style': 'seda',
        'family': 'lilac',
        'code': Recipe(seed: 9, style: 'seda').toCode(),
      };
      await file.writeAsString(jsonEncode(old));

      final store = await SettingsStore.open(directory);
      addTearDown(store.dispose);
      expect(store.recoveredFromCorruption, isFalse);
      expect(store.value.galleryFilterPositions, isEmpty);
      final legacy = store.value.galleryPosition;
      expect(legacy.index, 2400);
      expect(store.value.positionFor('seda', ColorFamily.lilac), legacy);

      // Moving to another filter folds the old place in before replacing it.
      final other = place(4, style: 'malla');
      final kept = store.value.withFilterPosition(other);
      expect(kept, [legacy, other]);
      await store.update(
        (s) => s.copyWith(galleryPosition: other, galleryFilterPositions: kept),
      );
      expect(store.value.positionFor('seda', ColorFamily.lilac), legacy);
      expect(store.value.positionFor('malla', null), other);
    });

    test('the last place wins over an older entry of its filter', () {
      final settings = AppSettings(
        galleryPosition: place(30, style: 'seda'),
        galleryFilterPositions: [place(18, style: 'seda')],
      );
      expect(settings.positionFor('seda', null)?.index, 30);
    });

    test('a filter at its start is not kept, and the list is bounded', () {
      var settings = AppSettings();
      for (var i = 0; i < maxGalleryFilterPositions + 8; i++) {
        final position = place(i + 1, style: 'style$i');
        settings = settings.copyWith(
          galleryPosition: position,
          galleryFilterPositions: settings.withFilterPosition(position),
        );
      }
      expect(
        settings.galleryFilterPositions,
        hasLength(maxGalleryFilterPositions),
      );
      expect(settings.positionFor('style0', null), isNull);
      expect(
        settings.positionFor('style${maxGalleryFilterPositions + 7}', null),
        isNotNull,
      );
      final back = settings.withFilterPosition(
        place(0, style: 'style${maxGalleryFilterPositions + 7}'),
      );
      expect(back, hasLength(maxGalleryFilterPositions - 1));
    });

    test('unreadable entries are dropped, not an error', () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      final initial = await SettingsStore.open(directory);
      final saved =
          jsonDecode(initial.encode(initial.value)) as Map<String, Object?>;
      initial.dispose();
      saved['galleryFilterPositions'] = [
        {'index': 7, 'style': 'seda', 'family': null, 'code': null},
        {'index': -3, 'style': 'malla'},
        {'index': 'x'},
        'not a map',
        {'index': 5, 'style': 'tinta', 'family': 'no-such-family'},
        {'index': 8, 'style': 'seda', 'family': null, 'code': null},
      ];
      await file.writeAsString(jsonEncode(saved));
      final store = await SettingsStore.open(directory);
      expect(store.recoveredFromCorruption, isFalse);
      expect(store.value.galleryFilterPositions, [place(8, style: 'seda')]);
      saved['galleryFilterPositions'] = 'nonsense';
      store.dispose();
      await file.writeAsString(jsonEncode(saved));
      final again = await SettingsStore.open(directory);
      addTearDown(again.dispose);
      expect(again.recoveredFromCorruption, isFalse);
      expect(again.value.galleryFilterPositions, isEmpty);
    });
  });
  group('styles I do not want to see', () {
    GalleryPosition place(
      int index, {
      String? style,
      ColorFamily? family,
      String excluded = '',
    }) => (
      index: index,
      style: style,
      family: family,
      code: null,
      excluded: excluded,
    );

    test(
      'none by default, and they persist sorted and without repeats',
      () async {
        final store = await SettingsStore.open(directory);
        expect(store.value.excludedStyles, isEmpty);
        await store.update(
          (s) => s.copyWith(excludedStyles: ['terrazo', 'prisma', 'terrazo']),
        );
        expect(store.value.excludedStyles, ['prisma', 'terrazo']);
        final saved = jsonDecode(
          await File.fromUri(directory.uri.resolve('settings.json'))
              .readAsString(),
        ) as Map<String, Object?>;
        expect(saved['excludedStyles'], ['prisma', 'terrazo']);
        store.dispose();

        final reopened = await SettingsStore.open(directory);
        addTearDown(reopened.dispose);
        expect(reopened.value.excludedStyles, ['prisma', 'terrazo']);
      },
    );

    test('nothing is written while none are excluded', () async {
      final store = await SettingsStore.open(directory);
      addTearDown(store.dispose);
      expect(
        jsonDecode(store.encode(store.value)),
        isNot(contains('excludedStyles')),
      );
      await store.update((s) => s.copyWith(excludedStyles: ['terrazo']));
      await store.update((s) => s.copyWith(excludedStyles: const []));
      expect(store.value.excludedStyles, isEmpty);
      expect(
        jsonDecode(store.encode(store.value)),
        isNot(contains('excludedStyles')),
      );
    });

    test('a 1.3.0 file reads as none excluded and its place stays', () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      await file.writeAsString(
        await File('test/fixtures/settings_v1_3_0.json').readAsString(),
      );
      final store = await SettingsStore.open(directory);
      addTearDown(store.dispose);
      expect(store.recoveredFromCorruption, isFalse);
      expect(store.value.excludedStyles, isEmpty);
      expect(store.value.galleryPosition, (
        index: 2400,
        style: null,
        family: ColorFamily.pink,
        code: 'mo1-30247df8-d',
        excluded: '',
      ));
      expect(store.value.positionFor(null, ColorFamily.pink)?.index, 2400);
      // Saving it again keeps the file readable by 1.3.0: only a new key.
      await store.update((s) => s.copyWith(theme: AppTheme.dark));
      final saved =
          jsonDecode(await file.readAsString()) as Map<String, Object?>;
      expect(saved, isNot(contains('excludedStyles')));
      expect((saved['galleryPosition']! as Map)['index'], 2400);
    });

    test('a damaged list hides nothing, and all of them is none', () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      final initial = await SettingsStore.open(directory);
      final saved =
          jsonDecode(initial.encode(initial.value)) as Map<String, Object?>;
      initial.dispose();
      for (final damaged in <Object?>[
        'nonsense',
        7,
        {'a': 1},
        [1, null, true],
      ]) {
        saved['excludedStyles'] = damaged;
        await file.writeAsString(jsonEncode(saved));
        final store = await SettingsStore.open(directory);
        expect(store.recoveredFromCorruption, isFalse);
        expect(store.value.excludedStyles, isEmpty);
        store.dispose();
      }
      saved['excludedStyles'] = ['terrazo', 1, 'no-such-style', 'prisma'];
      await file.writeAsString(jsonEncode(saved));
      final partial = await SettingsStore.open(directory);
      expect(partial.value.excludedStyles, ['prisma', 'terrazo']);
      partial.dispose();
      saved['excludedStyles'] = Catalog.styles;
      await file.writeAsString(jsonEncode(saved));
      final every = await SettingsStore.open(directory);
      addTearDown(every.dispose);
      expect(every.value.excludedStyles, isEmpty);
    });

    test(
      'all and all-but-some are different filters, with their own places',
      () {
        final settings = AppSettings();
        final key = excludedStylesKey(['terrazo', 'prisma']);
        expect(key, 'prisma,terrazo');
        expect(
          galleryFilterKey(null, null, key),
          isNot(galleryFilterKey(null, null)),
        );
        expect(
          galleryFilterKey(null, null, key),
          isNot(galleryFilterKey(null, null, 'prisma')),
        );
        // As 1.3.0 wrote them, when nothing is hidden or a style is fixed.
        expect(galleryFilterKey(null, null), '*|*');
        expect(galleryFilterKey('seda', ColorFamily.pink, key), 'seda|pink');

        final mixed = place(12);
        final but = place(30, excluded: key);
        var positions = settings.withFilterPosition(mixed);
        final withBut = settings.copyWith(
          galleryPosition: mixed,
          galleryFilterPositions: positions,
        );
        positions = withBut.withFilterPosition(but);
        final both = withBut.copyWith(
          galleryPosition: but,
          galleryFilterPositions: positions,
        );
        expect(both.positionFor(null, null)?.index, 12);
        expect(both.positionFor(null, null, key)?.index, 30);
        expect(both.positionFor(null, null, 'prisma'), isNull);
      },
    );

    test('the place of each filter persists with its hidden styles', () async {
      final store = await SettingsStore.open(directory);
      final key = excludedStylesKey(['terrazo']);
      final mixed = place(12);
      final but = place(30, excluded: key);
      await store.update(
        (s) => s.copyWith(
          galleryPosition: mixed,
          galleryFilterPositions: s.withFilterPosition(mixed),
          excludedStyles: ['terrazo'],
        ),
      );
      await store.update(
        (s) => s.copyWith(
          galleryPosition: but,
          galleryFilterPositions: s.withFilterPosition(but),
        ),
      );
      store.dispose();
      final reopened = await SettingsStore.open(directory);
      addTearDown(reopened.dispose);
      expect(reopened.value.excludedStyles, ['terrazo']);
      expect(reopened.value.galleryPosition, but);
      expect(reopened.value.positionFor(null, null)?.index, 12);
      expect(reopened.value.positionFor(null, null, key)?.index, 30);
    });

    test('a fixed style never keeps hidden styles in its place', () async {
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      final initial = await SettingsStore.open(directory);
      final saved =
          jsonDecode(initial.encode(initial.value)) as Map<String, Object?>;
      initial.dispose();
      saved['galleryPosition'] = {
        'index': 4,
        'style': 'seda',
        'family': null,
        'code': null,
        'excluded': ['terrazo'],
      };
      await file.writeAsString(jsonEncode(saved));
      final store = await SettingsStore.open(directory);
      addTearDown(store.dispose);
      expect(store.value.galleryPosition.excluded, '');
      expect(store.value.positionFor('seda', null)?.index, 4);
    });
  });
}
