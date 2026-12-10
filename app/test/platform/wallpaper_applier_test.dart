import 'dart:io';
import 'dart:ui' show FlutterView, Size;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';
import 'package:pastelia/render/png_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('es.pastelia.app/wallpaper');
  const galChannel = MethodChannel('gal');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final recipe = Recipe(seed: 40).anotherVersion(2)!;
  const path = '/cache/wallpaper.png';

  Future<void> export(
    Recipe input,
    Future<void> Function(String) use, {
    FlutterView? view,
  }) async {
    expect(input.toCode(), recipe.toCode());
    await use(path);
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(galChannel, null);
    messenger.setMockMethodCallHandler(paths, null);
  });

  test(
    'Android forwards each target and records successful applications',
    () async {
      final calls = <MethodCall>[];
      final savedTargets = <WallpaperTarget>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      final applier = AndroidWallpaperApplier(
        export,
        onApplied: (applied, target) async {
          expect(applied.toCode(), recipe.toCode());
          savedTargets.add(target);
        },
      );
      expect(applier.supportsDirectApply, isTrue);
      for (final target in WallpaperTarget.values) {
        expect(
          await applier.apply(recipe, target: target),
          WallpaperOutcome.applied,
        );
      }
      expect(savedTargets, WallpaperTarget.values);
      expect(calls.map((call) => call.method), List.filled(3, 'setWallpaper'));
      expect(calls.map((call) => call.arguments), [
        for (final target in WallpaperTarget.values)
          {'path': path, 'target': target.name},
      ]);
    },
  );

  test(
    'native success remains applied when history cannot be written',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'applied-history-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final settings = await SettingsStore.open(directory);
      addTearDown(settings.dispose);
      final previous = Recipe(seed: 39);
      await settings.recordApplied(previous, WallpaperTarget.lock);
      final file = File.fromUri(directory.uri.resolve('settings.json'));
      await file.delete();
      await Directory(file.path).create();
      var nativeCalls = 0;
      messenger.setMockMethodCallHandler(channel, (_) async {
        nativeCalls++;
        return true;
      });
      final applier = AndroidWallpaperApplier(
        export,
        onApplied: settings.recordApplied,
      );
      expect(
        await applier.apply(recipe),
        WallpaperOutcome.appliedButNotRecorded,
      );
      expect(nativeCalls, 1);
      expect(settings.value.lastApplied?.recipe, same(previous));
      expect(settings.value.lastApplied?.target, WallpaperTarget.lock);
    },
  );

  testWidgets(
    'native code sees a real view-sized PNG and it is always cleaned',
    (tester) async {
      tester.view.display.size = const Size(40, 24);
      addTearDown(tester.view.display.resetSize);
      await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp('apply-png-');
        try {
          messenger.setMockMethodCallHandler(
            paths,
            (_) async => directory.path,
          );
          const exporter = PngExporter();
          final applier = AndroidWallpaperApplier(exporter.withScreenPng);
          for (final succeeds in [true, false]) {
            File? temporary;
            messenger.setMockMethodCallHandler(channel, (call) async {
              final file = temporary = File(call.arguments['path'] as String);
              expect(await file.exists(), isTrue);
              final png = ByteData.sublistView(await file.readAsBytes());
              expect(png.getUint32(0), 0x89504e47);
              expect(png.getUint32(4), 0x0d0a1a0a);
              expect((png.getUint32(16), png.getUint32(20)), (24, 40));
              if (!succeeds) throw PlatformException(code: 'DENIED');
              return true;
            });
            final result = applier.apply(recipe, view: tester.view);
            if (succeeds) {
              expect(await result, WallpaperOutcome.applied);
            } else {
              await expectLater(result, throwsA(isA<WallpaperException>()));
            }
            expect(temporary, isNotNull);
            expect(await temporary!.exists(), isFalse);
            expect(await temporary!.parent.exists(), isFalse);
          }
        } finally {
          await directory.delete(recursive: true);
        }
      });
    },
  );

  test(
    'typed native failure leaves the recorded wallpaper unchanged',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'DENIED');
      });
      final applier = AndroidWallpaperApplier(
        export,
        onApplied: (_, _) async => fail('Unexpected successful application'),
      );
      await expectLater(
        applier.apply(recipe),
        throwsA(
          isA<WallpaperException>().having(
            (error) => error.code,
            'code',
            WallpaperError.denied,
          ),
        ),
      );
    },
  );

  test('iOS saves the exported PNG to Photos through Gal', () async {
    final methods = <String>[];
    messenger.setMockMethodCallHandler(galChannel, (call) async {
      methods.add(call.method);
      if (call.method == 'requestAccess') {
        expect(call.arguments, {'toAlbum': false});
        return true;
      }
      expect(call.method, 'putImage');
      expect(call.arguments, {'path': path, 'album': null});
      return null;
    });
    final applier = IosWallpaperApplier(export);
    expect(applier.supportsDirectApply, isFalse);
    expect(await applier.apply(recipe), WallpaperOutcome.saved);
    expect(methods, ['requestAccess', 'putImage']);
  });

  test(
    'Android saves into Pictures/Pastelia through the native side',
    () async {
      final calls = <MethodCall>[];
      final galCalls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      messenger.setMockMethodCallHandler(galChannel, (call) async {
        galCalls.add(call.method);
        return true;
      });
      await AndroidWallpaperApplier(export).save(recipe);
      expect(calls.single.method, 'saveImage');
      expect(calls.single.arguments, {'path': path, 'album': 'Pastelia'});
      // Gal asks for storage permission on Android 10: it is not used here.
      expect(galCalls, isEmpty);
    },
  );

  test('Android reports a refused or failed save', () async {
    for (final (code, expected) in [
      ('DENIED', WallpaperError.denied),
      ('IO', WallpaperError.io),
      ('INVALID_ARGUMENTS', WallpaperError.invalidArguments),
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: code);
      });
      await expectLater(
        AndroidWallpaperApplier(export).save(recipe),
        throwsA(
          isA<WallpaperException>().having((e) => e.code, 'code', expected),
        ),
      );
    }
    messenger.setMockMethodCallHandler(channel, (call) async => false);
    await expectLater(
      AndroidWallpaperApplier(export).save(recipe),
      throwsA(
        isA<WallpaperException>().having(
          (e) => e.code,
          'code',
          WallpaperError.unknown,
        ),
      ),
    );
  });

  test('openLiveWallpaperPicker forwards the call and handles failure', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    expect(await openLiveWallpaperPicker(), isTrue);
    expect(calls.single.method, 'openLiveWallpaperPicker');
    expect(calls.single.arguments, isNull);

    messenger.setMockMethodCallHandler(channel, (_) async => false);
    expect(await openLiveWallpaperPicker(), isFalse);

    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await openLiveWallpaperPicker(), isFalse);

    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'UNAVAILABLE');
    });
    expect(await openLiveWallpaperPicker(), isFalse);

    messenger.setMockMethodCallHandler(channel, null);
    expect(await openLiveWallpaperPicker(), isFalse);
  });

  for (final state in RotationWallpaperState.values) {
    test(
      'getRotationWallpaperState reads ${state.name} from Android',
      () async {
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return state.name;
        });
        expect(await getRotationWallpaperState(), state);
        expect(calls.single.method, 'isRotationWallpaperActive');
        expect(calls.single.arguments, isNull);
      },
    );
  }

  test(
    'getRotationWallpaperState reports unknown if the query fails',
    () async {
      for (final reply in [null, 'unrecognized', false]) {
        messenger.setMockMethodCallHandler(channel, (_) async => reply);
        expect(
          await getRotationWallpaperState(),
          RotationWallpaperState.unknown,
        );
      }

      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'UNAVAILABLE');
      });
      expect(await getRotationWallpaperState(), RotationWallpaperState.unknown);

      messenger.setMockMethodCallHandler(channel, null);
      expect(await getRotationWallpaperState(), RotationWallpaperState.unknown);
    },
  );
}
