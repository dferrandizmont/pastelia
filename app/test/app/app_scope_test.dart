import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/data/versioned_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/thumbnail_service.dart';

import '../support/fake_wallpaper_applier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the catalog loads while photo recovery is pending and may fail',
    () async {
      final original = ImagePickerPlatform.instance;
      final picker = _RecoveringPicker();
      ImagePickerPlatform.instance = picker;
      addTearDown(() => ImagePickerPlatform.instance = original);

      final services = await AppServices.load(
        wallpaperApplier: FakeWallpaperApplier(),
      );
      addTearDown(services.dispose);
      expect(picker.started, isTrue);
      expect(services.catalog.recipeAt(0).seed, 1);

      picker.result.completeError(
        PlatformException(code: 'picker-unavailable'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(services.catalog.recipeAt(0).seed, 1);
    },
  );

  test('document directory failure leaves both stores read-only', () async {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getApplicationDocumentsDirectory') {
        throw PlatformException(code: 'unavailable');
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final services = await AppServices.load(
      wallpaperApplier: FakeWallpaperApplier(),
    );
    addTearDown(services.dispose);
    expect(services.catalog.recipeAt(0).seed, 1);
    expect(services.settings.value.theme, AppTheme.system);
    expect(services.favorites.value, isEmpty);
    for (final store in <VersionedStore<Object?>>[
      services.settings,
      services.favorites,
    ]) {
      expect(store.isReadOnly, isTrue);
      expect(store.loadError, isA<PlatformException>());
    }
    await expectLater(
      services.settings.update((value) => value),
      throwsStateError,
    );
    await expectLater(
      services.favorites.add(Recipe(seed: 1)),
      throwsStateError,
    );
  });

  test('a review directory creation failure leaves the app running', () async {
    final directory = await Directory.systemTemp.createTemp('scope-load-');
    addTearDown(() => directory.delete(recursive: true));
    final obstruction = File.fromUri(directory.uri.resolve('device-state'));
    await obstruction.writeAsString('occupied');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final services = await AppServices.load(
      wallpaperApplier: FakeWallpaperApplier(),
    );
    addTearDown(services.dispose);
    expect(services.catalog.recipeAt(0).seed, 1);
    expect(services.settings.isReadOnly, isFalse);
    expect(services.favorites.isReadOnly, isFalse);
    expect(services.review.enabled, isFalse);
    expect(services.review.store.isReadOnly, isTrue);
    expect(services.review.store.loadError, isA<FileSystemException>());
    await services.review.recordOpen();
    expect(await obstruction.readAsString(), 'occupied');
  });

  for (final damaged in ['favorites', 'settings']) {
    test('load recovers damaged $damaged independently', () async {
      final directory = await Directory.systemTemp.createTemp('scope-load-');
      addTearDown(() => directory.delete(recursive: true));
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final recipe = Recipe(seed: 37);
      if (damaged == 'favorites') {
        final settings = await SettingsStore.open(directory);
        await settings.update((state) => state.copyWith(theme: AppTheme.dark));
        settings.dispose();
      } else {
        final favorites = await FavoritesStore.open(directory);
        await favorites.add(recipe);
        favorites.dispose();
      }
      final file = File.fromUri(directory.uri.resolve('$damaged.json'));
      const truncated = '{"version":1,';
      await file.writeAsString(truncated);

      final services = await AppServices.load(
        wallpaperApplier: FakeWallpaperApplier(),
      );
      addTearDown(services.dispose);
      expect(services.catalog.recipeAt(0).seed, 1);
      expect(await file.exists(), isFalse);
      final VersionedStore<Object?> recovered = damaged == 'favorites'
          ? services.favorites
          : services.settings;
      expect(recovered.recoveredFromCorruption, isTrue);
      expect(recovered.isReadOnly, isFalse);
      final backup = recovered.corruptionBackup!;
      expect(
        backup.resolveSymbolicLinksSync(),
        startsWith(
          '${directory.resolveSymbolicLinksSync()}${Platform.pathSeparator}$damaged.json.corrupt-',
        ),
      );
      expect(await backup.readAsString(), truncated);
      if (damaged == 'favorites') {
        expect(services.favorites.value, isEmpty);
        expect(services.settings.value.theme, AppTheme.dark);
        expect(services.settings.recoveredFromCorruption, isFalse);
        await services.favorites.add(recipe);
      } else {
        expect(services.settings.value.theme, AppTheme.system);
        expect(services.favorites.contains(recipe), isTrue);
        expect(services.favorites.recoveredFromCorruption, isFalse);
        await services.settings.update(
          (state) => state.copyWith(theme: AppTheme.dark),
        );
      }
      expect(await file.exists(), isTrue);
      expect(await backup.readAsString(), truncated);
    });
  }

  testWidgets('scope exposes shared services and relays local data changes', (
    tester,
  ) async {
    final directory = await tester.runAsync(
      () => Directory.systemTemp.createTemp('scope-'),
    );
    addTearDown(() => directory!.delete(recursive: true));
    final applier = FakeWallpaperApplier();
    final services = (await tester.runAsync(
      () async => AppServices(
        catalog: Catalog(),
        thumbnails: ThumbnailService(cacheDirectory: () async => directory!),
        favorites: await FavoritesStore.open(directory!),
        settings: await SettingsStore.open(directory),
        wallpaperApplier: applier,
      ),
    ))!;
    addTearDown(services.dispose);
    final recipe = Recipe(seed: 37);
    final values = <bool>[];
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: Builder(
          builder: (context) {
            final scope = AppScope.of(context);
            expect(scope, same(services));
            expect(scope.wallpaperApplier, same(applier));
            values.add(scope.favorites.contains(recipe));
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.runAsync(() => services.favorites.add(recipe));
    await tester.pump();
    expect(values, [false, true]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reviews are eligible only while the app is resumed', (
    tester,
  ) async {
    final services = AppServices(
      catalog: Catalog(),
      thumbnails: ThumbnailService(),
      favorites: FavoritesStore.unavailable(StateError('No documents')),
      settings: SettingsStore.unavailable(StateError('No documents')),
      wallpaperApplier: FakeWallpaperApplier(),
    );
    addTearDown(services.dispose);
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(services.review.inForeground, isTrue);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(services.review.inForeground, isFalse);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(services.review.inForeground, isTrue);
  });
}

final class _RecoveringPicker extends ImagePickerAndroid {
  final result = Completer<LostDataResponse>();
  bool started = false;

  @override
  Future<LostDataResponse> getLostData() {
    started = true;
    return result.future;
  }
}
