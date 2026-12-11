import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
      ));

      final recipe = Recipe(seed: 27).anotherVersion(109)!;
      final position = (
        index: 74,
        style: 'malla',
        family: ColorFamily.lilac,
        code: Recipe(seed: 32).toCode(),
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
}
