import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/platform/favorites_backup_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('es.pastelia.app/favorites_backup');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const files = FavoritesBackupFiles();
  const json = '{"version":1,"favorites":[],"extra":"copia de Lucía"}';

  Matcher fileError(FavoritesBackupFileError code) =>
      isA<FavoritesBackupFileException>().having((e) => e.code, 'code', code);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'save sends UTF-8 bytes and the dated name to the system picker',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'save');
        expect(call.arguments['name'], 'pastelia-favorites-2026-01-02.json');
        expect(call.arguments['bytes'], isA<Uint8List>());
        expect(call.arguments['bytes'], utf8.encode(json));
        return true;
      });

      expect(await files.save(json, date: DateTime(2026, 1, 2)), isTrue);
    },
  );

  test('save uses the base name it is given (the app language)', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments['name'], 'pastelia-favoritos-2026-01-02.json');
      return true;
    });

    expect(
      await files.save(
        json,
        date: DateTime(2026, 1, 2),
        baseName: 'pastelia-favoritos',
      ),
      isTrue,
    );
  });

  test(
    'open requests a bounded read and returns the selected UTF-8 text',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'open');
        expect(call.arguments, {
          'maxBytes': FavoritesBackupFiles.maxBackupBytes,
        });
        return Uint8List.fromList([0xef, 0xbb, 0xbf, ...utf8.encode(json)]);
      });

      expect(await files.open(), json);
    },
  );

  test('canceling either picker returns null', () async {
    final methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      return null;
    });

    expect(await files.save(json), isNull);
    expect(await files.open(), isNull);
    expect(methods, ['save', 'open']);
  });

  test('open accepts exactly 2 MiB and rejects larger responses', () async {
    const limit = FavoritesBackupFiles.maxBackupBytes;
    messenger.setMockMethodCallHandler(channel, (_) async {
      return Uint8List(limit)..fillRange(0, limit, 0x20);
    });
    expect((await files.open())?.length, limit);

    messenger.setMockMethodCallHandler(
      channel,
      (_) async => Uint8List(limit + 1),
    );
    await expectLater(
      files.open(),
      throwsA(fileError(FavoritesBackupFileError.tooLarge)),
    );
  });

  test(
    'a UTF-8 backup round-trips at the limit and fails one byte over',
    () async {
      const limit = FavoritesBackupFiles.maxBackupBytes;
      const prefix = '{"version":1,"favorites":[],"extra":"';
      const suffix = '"}';
      const room = limit - prefix.length - suffix.length;
      final padding = 'é' * (room ~/ 2) + 'x' * (room % 2);
      final backup = '$prefix$padding$suffix';
      final methods = <String>[];
      late Uint8List saved;
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        if (call.method == 'save') {
          saved = call.arguments['bytes'] as Uint8List;
          return true;
        }
        expect(call.method, 'open');
        expect(call.arguments['maxBytes'], limit);
        return saved;
      });

      expect(await files.save(backup), isTrue);
      expect(saved.length, limit);
      expect(await files.open(), backup);
      await expectLater(
        files.save('$prefix${padding}x$suffix'),
        throwsA(fileError(FavoritesBackupFileError.tooLarge)),
      );
      expect(methods, ['save', 'open']);
    },
  );

  test('open rejects invalid UTF-8 and binary data', () async {
    for (final bytes in [
      [0x80, 0xff],
      [0x61, 0x00, 0x62],
    ]) {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => Uint8List.fromList(bytes),
      );
      await expectLater(
        files.open(),
        throwsA(fileError(FavoritesBackupFileError.notText)),
      );
    }
  });

  test('channel errors are available to callers as typed failures', () async {
    for (final (code, expected) in [
      ('TOO_LARGE', FavoritesBackupFileError.tooLarge),
      ('UNAVAILABLE', FavoritesBackupFileError.unavailable),
      ('BUSY', FavoritesBackupFileError.busy),
      ('IO', FavoritesBackupFileError.io),
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: code);
      });
      await expectLater(files.open(), throwsA(fileError(expected)));
    }
    await expectLater(
      files.save(json),
      throwsA(fileError(FavoritesBackupFileError.io)),
    );
  });

  test('a missing channel reports that backup files are unavailable', () async {
    await expectLater(
      files.open(),
      throwsA(fileError(FavoritesBackupFileError.unavailable)),
    );
    await expectLater(
      files.save(json),
      throwsA(fileError(FavoritesBackupFileError.unavailable)),
    );
    await expectLater(
      files.recoverLostSelection(),
      throwsA(fileError(FavoritesBackupFileError.unavailable)),
    );
  });

  test('save reports an IO failure when the native result is false', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);

    await expectLater(
      files.save(json),
      throwsA(fileError(FavoritesBackupFileError.io)),
    );
  });

  test('recovers the text of an Android document selection', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'recoverLostSelection');
      expect(call.arguments, isNull);
      return Uint8List.fromList([0xef, 0xbb, 0xbf, ...utf8.encode(json)]);
    });

    expect(
      await files.recoverLostSelection(),
      isA<RecoveredFavoritesBackupOpen>().having((r) => r.json, 'json', json),
    );
  });

  test(
    'recovers Android save success or null when no result was lost',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => true);
      expect(
        await files.recoverLostSelection(),
        isA<RecoveredFavoritesBackupSave>(),
      );

      messenger.setMockMethodCallHandler(channel, (_) async => null);
      expect(await files.recoverLostSelection(), isNull);
    },
  );

  test(
    'recovery enforces the same limits and errors as open and save',
    () async {
      for (final (value, error) in [
        (
          Uint8List(FavoritesBackupFiles.maxBackupBytes + 1),
          FavoritesBackupFileError.tooLarge,
        ),
        (Uint8List.fromList([0xff]), FavoritesBackupFileError.notText),
        (Uint8List.fromList([0x00]), FavoritesBackupFileError.notText),
        (false, FavoritesBackupFileError.io),
      ]) {
        messenger.setMockMethodCallHandler(channel, (_) async => value);
        await expectLater(
          files.recoverLostSelection(),
          throwsA(fileError(error)),
        );
      }

      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'TOO_LARGE');
      });
      await expectLater(
        files.recoverLostSelection(),
        throwsA(fileError(FavoritesBackupFileError.tooLarge)),
      );
    },
  );
}
