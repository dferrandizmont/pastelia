import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/thumbnail_service.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';

import '../support/fake_wallpaper_applier.dart';

Future<ui.Image> _solidImage(WidgetTester tester) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFF6CBB7), ui.BlendMode.src);
    final picture = recorder.endRecording();
    image = await picture.toImage(4, 4);
    picture.dispose();
  });
  return image;
}

AppServices _servicesFor(WidgetTester tester, ThumbnailService thumbnails) {
  final services = AppServices(
    catalog: Catalog(),
    thumbnails: thumbnails,
    favorites: FavoritesStore.unavailable(StateError('unused')),
    settings: SettingsStore.unavailable(StateError('unused')),
    wallpaperApplier: FakeWallpaperApplier(),
  );
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  addTearDown(services.dispose);
  return services;
}

void main() {
  testWidgets(
    'a visible tile retries and renders once capacity returns after queue eviction',
    (tester) async {
      final base = await _solidImage(tester);
      addTearDown(base.dispose);

      final blockerStarted = Completer<void>();
      final blocker = Completer<ui.Image>();
      final renderedSeeds = <int>[];
      final thumbnails = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 1,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) async {
          renderedSeeds.add(recipe.seed);
          if (recipe.seed == 100) {
            blockerStarted.complete();
            return blocker.future;
          }
          return base.clone();
        },
      );
      await tester.runAsync(() => thumbnails.ready);
      final services = _servicesFor(tester, thumbnails);

      // Occupy the single render slot before the visible tile asks for seed 1.
      final blocked = thumbnails.request(
        Recipe(seed: 100),
        const ui.Size(42, 88),
        pixelRatio: 1,
      );
      await tester.runAsync(() => blockerStarted.future);
      expect(thumbnails.runningCount, 1);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 42,
                  height: 88,
                  child: ThumbnailTile(
                    recipe: Recipe(seed: 1),
                    semanticsLabel: 'Tile 1',
                    radius: 4,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(thumbnails.queuedCount, 1);
      expect(find.byType(RawImage), findsNothing);

      // Evict the visible tile's queued request while the tile stays mounted.
      final burst = thumbnails.request(
        Recipe(seed: 101),
        const ui.Size(42, 88),
        pixelRatio: 1,
      );
      await tester.pump();
      expect(thumbnails.queuedCount, 1);
      expect(renderedSeeds, [100]);
      expect(find.byType(RawImage), findsNothing);

      // Once the blocked render finishes, capacity opens and the visible tile
      // automatically retries without recreating the widget or resuming the app.
      blocker.complete(base.clone());
      await tester.pumpAndSettle();
      (await blocked.image)?.dispose();
      (await burst.image)?.dispose();

      expect(renderedSeeds, [100, 101, 1]);
      expect(find.byType(RawImage), findsOneWidget);
    },
  );

  testWidgets(
    'multiple visible tiles recover when they outnumber the render queue',
    (tester) async {
      final base = await _solidImage(tester);
      addTearDown(base.dispose);

      final firstGate = Completer<ui.Image>();
      final renderedSeeds = <int>[];
      final thumbnails = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 1,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) async {
          renderedSeeds.add(recipe.seed);
          if (recipe.seed == 1) return firstGate.future;
          return base.clone();
        },
      );
      await tester.runAsync(() => thumbnails.ready);
      final services = _servicesFor(tester, thumbnails);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Row(
                children: [
                  for (final seed in [1, 2, 3, 4])
                    SizedBox(
                      width: 42,
                      height: 88,
                      child: ThumbnailTile(
                        recipe: Recipe(seed: seed),
                        semanticsLabel: 'Tile $seed',
                        radius: 4,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(thumbnails.runningCount, 1);
      expect(thumbnails.queuedCount, 1);
      expect(find.byType(RawImage), findsNothing);

      firstGate.complete(base.clone());
      await tester.pumpAndSettle();

      expect(renderedSeeds, unorderedEquals([1, 2, 3, 4]));
      expect(find.byType(RawImage), findsNWidgets(4));
    },
  );
}
