import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/review_store.dart';
import 'package:pastelia/review/civil_date.dart';

void main() {
  late Directory directory;

  /// The file of the state, inside its own directory.
  File stateFile() =>
      File.fromUri(directory.uri.resolve('device-state/review.json'));

  setUp(
    () async => directory = await Directory.systemTemp.createTemp('review-'),
  );
  tearDown(() async => directory.delete(recursive: true));

  test('starts with nothing recorded', () async {
    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    expect(store.value.firstOpenDay, isNull);
    expect(store.value.lastOpenDay, isNull);
    expect(store.value.openDays, 0);
    expect(store.value.requestCount, 0);
    expect(store.value.lastRequestDay, isNull);
    expect(store.value.lastRequestVersion, isNull);
    expect(store.value.requestVersions, isEmpty);
    expect(store.value.historyLost, isFalse);
  });

  test('keeps the days of use and the requests', () async {
    final store = await ReviewStore.open(directory);
    final day = CivilDate(2026, 12, 8);
    await store.recordOpen(day);
    await store.recordOpen(day.addDays(2));
    await store.recordRequest(day.addDays(2), '1.1.0');
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.firstOpenDay, day);
    expect(reopened.value.lastOpenDay, day.addDays(2));
    expect(reopened.value.openDays, 2);
    expect(reopened.value.requestCount, 1);
    expect(reopened.value.lastRequestDay, day.addDays(2));
    expect(reopened.value.lastRequestVersion, '1.1.0');
    expect(reopened.value.requestVersions, ['1.1.0']);
    expect(reopened.value.historyLost, isFalse);
  });

  test('the state lives in its own directory, out of the copies', () async {
    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    await store.recordOpen(CivilDate(2026, 12, 8));
    expect(stateFile().existsSync(), isTrue);
    // It is not next to the favorites and the settings, which do travel.
    expect(
      File.fromUri(directory.uri.resolve('review.json')).existsSync(),
      isFalse,
    );
  });

  test('migrates the previous file with its exhausted quota intact', () async {
    final old = File.fromUri(directory.uri.resolve('review.json'));
    const history =
        '{"version":1,"firstOpenDay":"2025-11-08","lastOpenDay":"2026-12-07",'
        '"openDays":12,"requestCount":3,"lastRequestDay":"2026-08-01",'
        '"requestVersions":["1.0.0","1.1.0","1.2.0"]}';
    await old.writeAsString(history);

    final store = await ReviewStore.open(directory);
    expect(old.existsSync(), isFalse);
    expect(await stateFile().readAsString(), history);
    expect(store.value.requestCount, 3);
    expect(store.value.historyLost, isFalse);
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.requestVersions, ['1.0.0', '1.1.0', '1.2.0']);
    expect(reopened.value.requestCount, 3);
    expect(reopened.value.lastRequestDay, CivilDate(2026, 8, 1));
  });

  test('migrates an irrecoverable old history and keeps it blocked', () async {
    final old = File.fromUri(directory.uri.resolve('review.json'));
    const damaged = '{"version":1,"openDays":';
    await old.writeAsString(damaged);

    final store = await ReviewStore.open(directory);
    expect(old.existsSync(), isFalse);
    expect(store.corruptionBackup!.parent.path, stateFile().parent.path);
    expect(await store.corruptionBackup!.readAsString(), damaged);
    expect(store.value.historyLost, isTrue);
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.historyLost, isTrue);
  });

  test('migrates an exhausted legacy quota with only its last version', () async {
    final old = File.fromUri(directory.uri.resolve('review.json'));
    await old.writeAsString(
      '{"version":1,"firstOpenDay":"2025-11-08","lastOpenDay":"2026-12-07",'
      '"openDays":12,"requestCount":3,"lastRequestDay":"2026-08-01",'
      '"lastRequestVersion":"1.0.0"}',
    );

    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    expect(await old.exists(), isFalse);
    expect(store.value.requestCount, 3);
    expect(store.value.historyLost, isTrue);
  });

  test('conflicting legacy and current histories block automatic requests', () async {
    final current = await ReviewStore.open(directory);
    await current.recordOpen(CivilDate(2026, 12, 8));
    current.dispose();
    final old = File.fromUri(directory.uri.resolve('review.json'));
    await old.writeAsString('{"version":1,"openDays":0,"requestCount":0}');

    final store = await ReviewStore.open(directory);
    expect(await old.exists(), isFalse);
    expect(store.value.openDays, 1);
    expect(store.value.historyLost, isTrue);
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.historyLost, isTrue);
  });

  test('an exclusion failure disables the store before migrating or writing', () async {
    final old = File.fromUri(directory.uri.resolve('review.json'));
    const history = '{"version":1,"openDays":0,"requestCount":0}';
    await old.writeAsString(history);
    final failure = PlatformException(code: 'backup-exclusion-failed');

    final store = await ReviewStore.open(
      directory,
      excludeFromBackup: (path) async {
        expect(Directory(path).existsSync(), isTrue);
        expect(await old.readAsString(), history);
        throw failure;
      },
    );
    addTearDown(store.dispose);
    expect(store.isReadOnly, isTrue);
    expect(store.loadError, same(failure));
    expect(await old.readAsString(), history);
    await expectLater(
      store.recordOpen(CivilDate(2026, 12, 8)),
      throwsStateError,
    );
    expect(stateFile().existsSync(), isFalse);
  });

  test('a history that does not make sense blocks the requests', () async {
    await stateFile().parent.create(recursive: true);
    await stateFile().writeAsString(
      '{"version":1,"firstOpenDay":"2026-11-08","lastOpenDay":"2026-12-07",'
      '"openDays":12,"requestCount":1,"lastRequestDay":null,'
      '"requestVersions":[]}',
    );

    final store = await ReviewStore.open(directory);
    expect(store.value.historyLost, isTrue);
    expect(store.value.openDays, 12);
    // The state is written down, so it is still blocked the next day.
    await store.recordOpen(CivilDate(2026, 12, 8));
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.historyLost, isTrue);
  });

  test('a damaged file leaves an empty state and does not break the app', () async {
    await stateFile().parent.create(recursive: true);
    const damaged = '{"version":1,"openDays":';
    await stateFile().writeAsString(damaged);

    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    expect(store.recoveredFromCorruption, isTrue);
    expect(store.isReadOnly, isFalse);
    expect(store.value.openDays, 0);
    expect(store.value.requestCount, 0);

    final backup = store.corruptionBackup!;
    expect(backup.path, startsWith('${stateFile().path}.corrupt-'));
    expect(await backup.readAsString(), damaged);

    // The store keeps working: the app is not broken by the damaged file.
    await store.recordOpen(CivilDate(2026, 12, 8));
    expect(store.value.openDays, 1);
  });

  test('a damaged file loses the history of requests', () async {
    await stateFile().parent.create(recursive: true);
    await stateFile().writeAsString('{"version":1,"openDays":');

    final store = await ReviewStore.open(directory);
    expect(store.value.historyLost, isTrue);

    // The state is written down, so it is still blocked the next day.
    await store.recordOpen(CivilDate(2026, 12, 8));
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    addTearDown(reopened.dispose);
    expect(reopened.value.historyLost, isTrue);
  });

  test('the quarantine still blocks requests if saving historyLost fails', () async {
    final file = stateFile();
    await file.parent.create();
    await file.writeAsString('{"version":1,"openDays":');

    final store = await IOOverrides.runWithIOOverrides(
      () => ReviewStore.open(directory),
      _RejectAtomicWrite(),
    );
    expect(store.isReadOnly, isTrue);
    expect(store.loadError, isA<FileSystemException>());
    expect(store.value.historyLost, isTrue);
    expect(await file.exists(), isFalse);
    expect(
      await file.parent.list().map((entry) => entry.path).toList(),
      [startsWith('${file.path}.corrupt-')],
    );
    store.dispose();

    final reopened = await ReviewStore.open(directory);
    expect(reopened.isReadOnly, isFalse);
    expect(reopened.value.historyLost, isTrue);
    expect(await file.exists(), isTrue);
    reopened.dispose();
  });

  test('a damaged day leaves an empty state', () async {
    await stateFile().parent.create(recursive: true);
    await stateFile().writeAsString(
      '{"version":1,"firstOpenDay":"ayer","lastOpenDay":null,'
      '"openDays":3,"requestCount":0,"lastRequestDay":null,'
      '"requestVersions":[]}',
    );

    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    expect(store.recoveredFromCorruption, isTrue);
    expect(store.value.openDays, 0);
    expect(store.value.firstOpenDay, isNull);
  });

  test('a future schema opens read-only without replacing its file', () async {
    await stateFile().parent.create(recursive: true);
    const future = '{"version":42,"futureData":true}';
    await stateFile().writeAsString(future);

    final store = await ReviewStore.open(directory);
    addTearDown(store.dispose);
    expect(store.isReadOnly, isTrue);
    expect(store.unsupportedSchemaVersion, 42);
    expect(store.value.openDays, 0);
    await expectLater(
      store.recordOpen(CivilDate(2026, 12, 8)),
      throwsStateError,
    );
    expect(await stateFile().readAsString(), future);
  });
}

final class _RejectAtomicWrite extends IOOverrides {
  @override
  File createFile(String path) =>
      path.endsWith('${Platform.pathSeparator}pending')
          ? _UnwritableFile(path)
          : super.createFile(path);
}

final class _UnwritableFile implements File {
  _UnwritableFile(this.path);

  @override
  final String path;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async => throw FileSystemException('Review write failed', path);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}
