import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/engine/recipe.dart';

void main() {
  late Directory directory;
  final first = Recipe(seed: 10);
  final second = Recipe(seed: 32);
  final third = Recipe(seed: 99).anotherVersion(2)!;
  final date = DateTime.utc(2026, 12, 4, 10);

  setUp(
    () async => directory = await Directory.systemTemp.createTemp('favorites-'),
  );
  tearDown(() async => directory.delete(recursive: true));

  test('ordered mutations and notifications survive reopening', () async {
    final store = await FavoritesStore.open(directory, clock: () => date);
    var notifications = 0;
    store.addListener(() => notifications++);
    await Future.wait([store.add(first), store.add(second), store.add(first)]);
    await store.move(1, 0);
    expect(store.value.map((entry) => entry.code), [
      second.toCode(),
      first.toCode(),
    ]);
    await store.add(third);
    await store.remove(second);
    expect(store.contains(second), isFalse);
    expect(store.contains(third), isTrue);
    expect(notifications, 5);
    store.dispose();
    final reopened = await FavoritesStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.map((entry) => entry.code), [
      first.toCode(),
      third.toCode(),
    ]);
    expect(reopened.value.map((entry) => entry.addedAt), [date, date]);
  });

  test(
    'skips unreadable recipes and preserves their records on rewrite',
    () async {
      final file = File.fromUri(directory.uri.resolve('favorites.json'));
      final future = {
        'code': 'm99-0000000a-d',
        'addedAt': '2026-12-04T11:00:00+01:00',
        'extra': {'keep': true},
      };
      final unknown = {'code': 'unknown', 'addedAt': date.toIso8601String()};
      Map<String, String> entry(Recipe recipe) => {
        'code': recipe.toCode(),
        'addedAt': date.toIso8601String(),
      };
      await file.writeAsString(
        jsonEncode({
          'version': 1,
          'favorites': [entry(first), future, entry(second), unknown],
        }),
      );

      final store = await FavoritesStore.open(directory, clock: () => date);
      expect(store.recoveredFromCorruption, isFalse);
      expect(store.isReadOnly, isFalse);
      expect(store.value.map((favorite) => favorite.code), [
        first.toCode(),
        second.toCode(),
      ]);
      await store.move(1, 0);
      expect(store.value.map((favorite) => favorite.code), [
        second.toCode(),
        first.toCode(),
      ]);
      await store.remove(second);
      await store.add(third);
      expect(jsonDecode(await file.readAsString()), {
        'version': 1,
        'favorites': [future, entry(first), unknown, entry(third)],
      });
      store.dispose();

      final reopened = await FavoritesStore.open(directory);
      addTearDown(reopened.dispose);
      expect(reopened.value.map((favorite) => favorite.code), [
        first.toCode(),
        third.toCode(),
      ]);
      expect(reopened.exportJson(), await file.readAsString());
    },
  );

  test('restore puts the removed entry back untouched, in one write', () async {
    final file = File.fromUri(directory.uri.resolve('favorites.json'));
    final future = {
      'code': 'm99-0000000a-d',
      'addedAt': '2026-12-04T11:00:00+01:00',
      'extra': {'keep': true},
    };
    Map<String, String> entry(Recipe recipe, DateTime at) => {
      'code': recipe.toCode(),
      'addedAt': at.toIso8601String(),
    };
    final early = DateTime.utc(2026, 12, 1);
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'favorites': [
          entry(first, early),
          future,
          entry(second, early),
          entry(third, date),
        ],
      }),
    );
    final store = await FavoritesStore.open(directory, clock: () => date);
    addTearDown(store.dispose);
    final original = await file.readAsString();

    final removed = await store.removeByCode(second.toCode());
    expect(removed, isNotNull);
    // The place counts the hidden entry of a newer version.
    expect(removed!.index, 2);
    expect(removed.entry.addedAt, early);
    expect(await store.removeByCode(second.toCode()), isNull);
    expect(store.value.map((favorite) => favorite.code), [
      first.toCode(),
      third.toCode(),
    ]);

    var notifications = 0;
    store.addListener(() => notifications++);
    await store.restore(removed);
    expect(notifications, 1);
    expect(store.value.map((favorite) => favorite.code), [
      first.toCode(),
      second.toCode(),
      third.toCode(),
    ]);
    expect(jsonDecode(await file.readAsString()), jsonDecode(original));

    // Already a favorite again: nothing to put back.
    await store.restore(removed);
    expect(notifications, 1);
  });

  test(
    'restore checks the persisted list after an already queued move',
    () async {
      final store = await FavoritesStore.open(directory);
      addTearDown(store.dispose);
      await store.add(first);
      await store.add(second);
      await store.add(third);
      final removed = (await store.removeByCode(second.toCode()))!;

      final move = store.move(1, 0);
      expect(store.canRestore(removed), isTrue);
      final restore = store.restore(removed);
      await Future.wait([move, restore]);

      final expected = [third.toCode(), first.toCode()];
      expect(store.value.map((favorite) => favorite.code), expected);
      final file = File.fromUri(directory.uri.resolve('favorites.json'));
      final entries =
          jsonDecode(await file.readAsString())['favorites'] as List;
      expect(entries.map((entry) => entry['code']), expected);
    },
  );

  test('two concurrent opens share writes until both are closed', () async {
    final [left, right] = await Future.wait([
      FavoritesStore.open(directory),
      FavoritesStore.open(Directory.fromUri(directory.uri.resolve('./'))),
    ]);
    try {
      final codes = {first.toCode(), second.toCode()};
      await Future.wait([left.add(first), right.add(second)]);
      expect(left.value.map((entry) => entry.code).toSet(), codes);
      expect(right.value.map((entry) => entry.code).toSet(), codes);
    } finally {
      left.dispose();
      try {
        await right.add(third);
      } finally {
        right.dispose();
      }
    }
    final reopened = await FavoritesStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.map((entry) => entry.code).toSet(), {
      first.toCode(),
      second.toCode(),
      third.toCode(),
    });
  });

  String backup(List<String> codes) => jsonEncode({
    'version': 1,
    'favorites': [
      for (final code in codes)
        {'code': code, 'addedAt': date.toIso8601String()},
    ],
  });

  test('invalid backups leave the store and its file intact', () async {
    final store = await FavoritesStore.open(directory, clock: () => date);
    addTearDown(store.dispose);
    await store.add(first);
    final snapshot = store.exportJson();
    final file = File.fromUri(directory.uri.resolve('favorites.json'));
    var notifications = 0;
    store.addListener(() => notifications++);

    for (final source in [
      '{"version":1,"favorites":[',
      '{"version":1,"entries":[]}',
      '{"version":99,"favorites":[]}',
      backup([third.toCode(), 'm1-0000000a-a']),
    ]) {
      await expectLater(
        store.importJson(source),
        throwsA(isA<FavoritesImportException>()),
      );
      expect(store.exportJson(), snapshot);
      expect(await file.readAsString(), snapshot);
    }
    expect(notifications, 0);
  });

  test('import counts duplicate canonical codes and queued writes', () async {
    final store = await FavoritesStore.open(directory, clock: () => date);
    addTearDown(store.dispose);
    await store.add(first);
    final source = backup(['m1-0000000A-d', third.toCode(), third.toCode()]);
    final [imported, repeated] = await Future.wait([
      store.importJson(source),
      store.importJson(source),
    ]);
    expect(imported.added, 1);
    expect(imported.alreadyPresent, 2);
    expect(imported.preservedUnreadable, 0);
    expect(repeated.added, 0);
    expect(repeated.alreadyPresent, 3);
    expect(repeated.preservedUnreadable, 0);
    expect(store.value.map((entry) => entry.code), [
      first.toCode(),
      third.toCode(),
    ]);
  });

  test(
    'a formerly hidden favorite is restored while a future version is kept',
    () async {
      const cantos = 'ct1-00000008-d';
      const future = 'ct2-00000008-d';
      final store = await FavoritesStore.open(directory, clock: () => date);
      final source = backup([first.toCode(), cantos, future]);
      final result = await store.importJson(source);
      expect(result.added, 2);
      expect(result.preservedUnreadable, 1);
      final visible = [first.toCode(), cantos];
      expect(store.value.map((favorite) => favorite.code), visible);
      expect(jsonDecode(store.exportJson()), jsonDecode(source));
      store.dispose();

      final reopened = await FavoritesStore.open(directory);
      addTearDown(reopened.dispose);
      expect(reopened.value.map((favorite) => favorite.code), visible);
      expect(jsonDecode(reopened.exportJson()), jsonDecode(source));
    },
  );

  test('the import is noticed, even when it adds nothing', () async {
    final store = await FavoritesStore.open(directory, clock: () => date);
    addTearDown(store.dispose);
    var imports = 0;
    store.onImported = () => imports++;
    String backup(List<String> codes) => jsonEncode({
      'version': 1,
      'favorites': [
        for (final code in codes)
          {'code': code, 'addedAt': date.toIso8601String()},
      ],
    });

    // A damaged file is not an import: nothing happened.
    await expectLater(
      store.importJson('{"version":1,"favorites":['),
      throwsFormatException,
    );
    expect(imports, 0);

    // A backup with nothing new is an import all the same.
    await store.add(first);
    await store.importJson(backup([first.toCode()]));
    expect(imports, 1);
    expect(store.value, hasLength(1));

    // A backup with something new is an import too.
    await store.importJson(backup([first.toCode(), second.toCode()]));
    expect(imports, 2);
    expect(store.value, hasLength(2));
  });

  test('a mixed-version backup round-trips into an empty store', () async {
    final future = {
      'code': 'm99-0000000a-d',
      'addedAt': '2026-12-04T11:00:00+01:00',
      'extra': {'keep': true},
    };
    await File.fromUri(directory.uri.resolve('favorites.json')).writeAsString(
      jsonEncode({
        'version': 1,
        'favorites': [
          for (final recipe in [first, second]) ...[
            {'code': recipe.toCode(), 'addedAt': date.toIso8601String()},
            if (recipe == first) future,
          ],
        ],
      }),
    );
    final original = await FavoritesStore.open(directory);
    addTearDown(original.dispose);
    final backup = original.exportJson();

    final destination = await directory.createTemp('import-');
    final imported = await FavoritesStore.open(destination);
    final restored = await imported.importJson(backup);
    expect(restored.added, 2);
    expect(restored.alreadyPresent, 0);
    expect(restored.preservedUnreadable, 1);
    final repeated = await imported.importJson(backup);
    expect(repeated.added, 0);
    expect(repeated.alreadyPresent, 3);
    expect(repeated.preservedUnreadable, 0);
    imported.dispose();

    final reopened = await FavoritesStore.open(destination);
    addTearDown(reopened.dispose);
    expect(reopened.value.map((favorite) => favorite.code), [
      first.toCode(),
      second.toCode(),
    ]);
    expect(jsonDecode(reopened.exportJson()), jsonDecode(backup));
  });

  test(
    'backups round-trip ct1, pr1 and te1 favorites with their edits',
    () async {
      final original = await FavoritesStore.open(directory, clock: () => date);
      addTearDown(original.dispose);
      final recipes = [
        for (final code in [
          'ct1-0000000f-d',
          'pr1-0000000d-d',
          'te1-00000009-d',
        ])
          Recipe.fromCode(code)
              .nextVersion(changePalette: true)!
              .copyWith(grain: .33, amount: .75),
      ];
      for (final recipe in recipes) {
        await original.add(recipe);
      }
      final backup = original.exportJson();
      final destination = await directory.createTemp('import-');
      final imported = await FavoritesStore.open(destination);
      final result = await imported.importJson(backup);
      expect(result.added, 3);
      expect(result.preservedUnreadable, 0);
      expect(imported.exportJson(), backup);
      imported.dispose();

      final reopened = await FavoritesStore.open(destination);
      addTearDown(reopened.dispose);
      expect(
        reopened.value.map((favorite) => favorite.code),
        recipes.map((recipe) => recipe.toCode()),
      );
      expect(
        reopened.value.map((favorite) => favorite.recipe.toJson()),
        recipes.map((recipe) => recipe.toJson()),
      );
    },
  );

  test(
    'publication replaces complete JSON and recovers after a failed rename',
    () async {
      final store = await FavoritesStore.open(directory, clock: () => date);
      addTearDown(store.dispose);
      final file = File.fromUri(directory.uri.resolve('favorites.json'));
      await store.add(first);
      final old = await file.readAsString();
      final write = store.add(second);
      final during = await file.readAsString();
      await write;
      final published = await file.readAsString();
      expect(during, anyOf(old, published));
      expect(published, store.exportJson());
      expect(await directory.list().toList(), hasLength(1));

      await file.delete();
      final blocked = await Directory(file.path).create();
      var notifications = 0;
      store.addListener(() => notifications++);
      await expectLater(store.add(third), throwsA(isA<FileSystemException>()));
      expect(store.exportJson(), published);
      expect(notifications, 0);
      expect(await directory.list().toList(), hasLength(1));
      await blocked.delete();
      await store.add(third);
      expect(await file.readAsString(), store.exportJson());
      expect(notifications, 1);
    },
  );
}
