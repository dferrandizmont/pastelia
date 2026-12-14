import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';

import '../support/fake_wallpaper_applier.dart';
import 'harness.dart';

Future<Harness> openFavorites(
  WidgetTester tester, {
  Iterable<Recipe> favorites = const [],
  bool readOnly = false,
  String? corrupt,
  double textScale = 1,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(
    tester,
    favorites: favorites,
    readOnly: readOnly,
    corruptFavorites: corrupt,
  );
  await tester.pumpWidget(
    TestApp(harness: harness, home: const SizedBox.shrink()),
  );
  // Pushed like the app does, so «back» has somewhere to go.
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(MaterialPageRoute<void>(builder: (_) => const FavoritesScreen()));
  await tester.pumpAndSettle();
  return harness;
}

List<int> seeds(Harness harness) => [
  for (final favorite in harness.services.favorites.value) favorite.recipe.seed,
];

void main() {
  setUpAll(loadBricolage);

  testWidgets('empty state follows the mockup and goes back to the gallery', (
    tester,
  ) async {
    await openFavorites(tester);
    expect(find.text('No favorites yet'), findsOneWidget);
    expect(
      find.textContaining('Tap the heart on any wallpaper'),
      findsOneWidget,
    );
    expect(find.byType(ThumbnailTile), findsNothing);
    expect(find.text('Edit'), findsNothing);
    await tester.tap(find.text('Go to the gallery'));
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesScreen), findsNothing);
  });

  testWidgets('a full list shows a grid of tiles in saved order', (
    tester,
  ) async {
    await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 2)],
    );
    final tiles = tester.widgetList<ThumbnailTile>(find.byType(ThumbnailTile));
    expect([for (final tile in tiles) tile.recipe.seed], [12, 17, 2]);
    expect(
      find.text('Pastelia saves your favorites on your device.'),
      findsOneWidget,
    );
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('default rotation visibility on ${platform.name}', (
      tester,
    ) async {
      usePhone(tester);
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('favorites-rotation-'),
      ))!;
      addTearDown(() => directory.deleteSync(recursive: true));
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      const wallpaperChannel = MethodChannel('es.pastelia.app/wallpaper');
      final messenger = tester.binding.defaultBinaryMessenger;
      var supportRequests = 0;
      var wallpaperRequests = 0;
      var wallpaper = 'both';
      messenger.setMockMethodCallHandler(wallpaperChannel, (call) async {
        expect(call.method, 'isRotationWallpaperActive');
        wallpaperRequests++;
        return wallpaper;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(wallpaperChannel, null),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getApplicationDocumentsDirectory':
            return directory.path;
          case 'getApplicationSupportDirectory':
            supportRequests++;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final services = (await tester.runAsync(() async {
        final settings = await SettingsStore.open(directory);
        await settings.update(
          (s) => s.copyWith(rotationMode: RotationMode.daily),
        );
        settings.dispose();
        return AppServices.load(
          wallpaperApplier: FakeWallpaperApplier(),
          platform: platform,
        );
      }))!;
      addTearDown(services.dispose);
      expect(services.settings.value.rotationMode, RotationMode.daily);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            localizationsDelegates: AppL10n.localizationsDelegates,
            supportedLocales: AppL10n.supportedLocales,
            locale: const Locale('en'),
            theme: buildTheme(Brightness.light),
            home: const FavoritesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await settleIo(tester);

      final android = platform == TargetPlatform.android;
      expect(find.text('Rotation'), android ? findsOneWidget : findsNothing);
      expect(
        find.text('Every day · 14 backgrounds'),
        android ? findsOneWidget : findsNothing,
      );
      expect(supportRequests, android ? greaterThan(0) : 0);
      if (android) {
        for (final (state, label) in [
          ('none', 'The animated wallpaper is not set yet'),
          ('unknown', 'Couldn’t confirm your wallpaper'),
        ]) {
          wallpaper = state;
          for (final lifecycle in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            tester.binding.handleAppLifecycleStateChanged(lifecycle);
          }
          await tester.pumpAndSettle();
          expect(find.text(label), findsOneWidget);
          expect(find.text('Every day · 14 backgrounds'), findsNothing);
        }
        wallpaper = 'both';
        await tester.tap(find.text('Rotation'));
        await tester.pumpAndSettle();
        expect(find.text('A wallpaper that changes by itself'), findsOneWidget);
        wallpaper = 'home';
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        expect(find.text('Every day · 14 backgrounds'), findsOneWidget);
      } else {
        expect(wallpaperRequests, 0);
      }
    });
  }

  testWidgets('a tile opens its detail', (tester) async {
    await openFavorites(tester, favorites: [Recipe(seed: 12)]);
    await tester.tap(find.byType(ThumbnailTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(DetailScreen), findsOneWidget);
    expect(find.text('Seed 12'), findsOneWidget);
  });

  testWidgets('edit mode removes a favorite', (tester) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).length == 1);
    await tester.pumpAndSettle();
    expect(seeds(harness), [17]);
    expect(find.byType(ThumbnailTile), findsOneWidget);
    semantics.dispose();

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('removing a favorite offers Undo that restores its place', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 23)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 17, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).length == 2);
    await tester.pumpAndSettle();
    expect(seeds(harness), [12, 23]);
    expect(find.text('Removed from favorites'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await settleIo(tester, until: () => seeds(harness).join() == '121723');
    await tester.pumpAndSettle();
    expect(seeds(harness), [12, 17, 23]);
    semantics.dispose();
  });

  testWidgets('Undo brings back the only favorite and the grid', (
    tester,
  ) async {
    final harness = await openFavorites(tester, favorites: [Recipe(seed: 12)]);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).isEmpty);
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleIo(tester, until: () => seeds(harness).length == 1);
    await tester.pumpAndSettle();
    expect(seeds(harness), [12]);
    expect(find.byType(ThumbnailTile), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the removal SnackBar closes within five seconds', (
    tester,
  ) async {
    final harness = await openFavorites(tester, favorites: [Recipe(seed: 12)]);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).isEmpty);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final toDetail in [false, true]) {
    testWidgets(
      'the removal SnackBar hides when opening ${toDetail ? 'Detail' : 'the gallery'}',
      (tester) async {
        final harness = await openFavorites(
          tester,
          favorites: [Recipe(seed: 12), Recipe(seed: 17)],
        );
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.bySemanticsLabel(
            'Remove wallpaper Mesh, seed 12, from favorites',
          ),
        );
        await settleIo(tester, until: () => seeds(harness).length == 1);
        await tester.pumpAndSettle();
        expect(find.text('Undo'), findsOneWidget);

        if (toDetail) {
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(ThumbnailTile));
        } else {
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
        }
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
      },
    );
  }

  testWidgets('Undo goes away when another edit follows the removal', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 23)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 17, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).length == 2);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    // Another edit, from anywhere: move 23 in front of 12.
    unawaited(harness.services.favorites.move(1, 0));
    await settleIo(tester, until: () => seeds(harness).first == 23);
    await tester.pumpAndSettle();
    expect(seeds(harness), [23, 12]);
    expect(find.text('Undo'), findsNothing);

    semantics.dispose();
  });

  testWidgets('Undo during a reorder write does not restore the removal', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 2)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 17, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).length == 2);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    semantics.dispose();

    final from = tester.getCenter(find.byType(ThumbnailTile).at(0));
    final to = tester.getCenter(find.byType(ThumbnailTile).at(1));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(to, timeStamp: const Duration(milliseconds: 700));
    await tester.pump();
    await gesture.moveTo(to + const Offset(2, 2));
    await tester.pump();
    await gesture.up();
    // The old action is still visible during the exit animation, and the
    // store still has the order left by the removal.
    expect(seeds(harness), [12, 2]);
    await tester.tap(find.text('Undo'));
    await settleIo(tester, until: () => seeds(harness).first != 12);
    await tester.pumpAndSettle();
    expect(seeds(harness), [2, 12]);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets(
    'three rapid removals replace the notice and undo only the last',
    (tester) async {
      final harness = await openFavorites(
        tester,
        favorites: [
          for (final seed in [12, 17, 23, 2]) Recipe(seed: seed),
        ],
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();

      Future<void> remove(int seed) async {
        await tester.tap(
          find.bySemanticsLabel(
            'Remove wallpaper Mesh, seed $seed, from favorites',
          ),
        );
        await settleIo(
          tester,
          until: () => !seeds(harness).contains(seed),
          animation: Duration.zero,
        );
        expect(seeds(harness), isNot(contains(seed)));
      }

      await remove(12);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Undo'), findsOneWidget);
      await remove(17);
      await remove(23);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(seeds(harness), [2]);
      expect(find.text('Removed from favorites'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settleIo(tester, until: () => seeds(harness).length == 2);
      await tester.pumpAndSettle();
      expect(seeds(harness), [23, 2]);
      expect(find.text('Undo'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('two quick taps on Remove make one removal and one notice', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    final remove = find.bySemanticsLabel(
      'Remove wallpaper Mesh, seed 12, from favorites',
    );
    await tester.tap(remove);
    await tester.tap(remove);
    await settleIo(tester, until: () => seeds(harness).length == 1);
    await tester.pumpAndSettle();
    expect(seeds(harness), [17]);
    expect(find.text('Removed from favorites'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleIo(tester, until: () => seeds(harness).length == 2);
    await tester.pumpAndSettle();
    expect(seeds(harness), [12, 17]);
    semantics.dispose();
  });

  testWidgets('the margin of Remove removes without opening the wallpaper', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final target = tester.getRect(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    expect(target.width, closeTo(48, 0.01));
    expect(target.height, closeTo(48, 0.01));
    await tester.tapAt(target.topLeft + const Offset(4, 4));
    await settleIo(tester, until: () => seeds(harness).length == 1);
    await tester.pumpAndSettle();

    expect(find.byType(DetailScreen), findsNothing);
    expect(seeds(harness), [17]);
  });

  testWidgets('Remove acts on the recipe of its tile, not on a position', (
    tester,
  ) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 23)],
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    // Both taps arrive before the grid is redrawn: the last tile must not go
    // looking for a position that no longer exists.
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 23, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).length == 1);
    await tester.pumpAndSettle();
    expect(seeds(harness), [17]);
    expect(tester.takeException(), isNull);
    // Only the last removal can be undone.
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settleIo(tester, until: () => seeds(harness).length == 2);
    await tester.pumpAndSettle();
    expect(seeds(harness), [17, 23]);
    semantics.dispose();
  });

  testWidgets('removing the last favorite shows the empty state', (
    tester,
  ) async {
    final harness = await openFavorites(tester, favorites: [Recipe(seed: 12)]);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    await tester.tap(
      find.bySemanticsLabel('Remove wallpaper Mesh, seed 12, from favorites'),
    );
    await settleIo(tester, until: () => seeds(harness).isEmpty);
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('long press and drag reorders the grid', (tester) async {
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17), Recipe(seed: 2)],
    );
    final first = tester.getCenter(find.byType(ThumbnailTile).at(0));
    final third = tester.getCenter(find.byType(ThumbnailTile).at(2));

    final gesture = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(third, timeStamp: const Duration(milliseconds: 700));
    await tester.pump();
    await gesture.moveTo(third + const Offset(2, 2));
    await tester.pump();
    await gesture.up();
    await settleIo(tester, until: () => seeds(harness).first != 12);
    await tester.pumpAndSettle();

    expect(seeds(harness), [17, 2, 12]);
    final tiles = tester.widgetList<ThumbnailTile>(find.byType(ThumbnailTile));
    expect([for (final tile in tiles) tile.recipe.seed], [17, 2, 12]);
  });

  testWidgets('screen readers can move a favorite without dragging', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final harness = await openFavorites(
      tester,
      favorites: [Recipe(seed: 12), Recipe(seed: 17)],
    );
    final node = tester.getSemantics(
      find.bySemanticsLabel('Open wallpaper Mesh, seed 12'),
    );
    expect(node.getSemanticsData().customSemanticsActionIds, isNotEmpty);
    handle.dispose();
    expect(seeds(harness), [12, 17]);
  });

  testWidgets('a read-only store is announced calmly', (tester) async {
    await openFavorites(tester, readOnly: true);
    expect(
      find.textContaining("Pastelia can't save data on this device"),
      findsOneWidget,
    );
    expect(find.text('No favorites yet'), findsOneWidget);
  });

  testWidgets('a recovered favorites file is explained', (tester) async {
    final harness = await openFavorites(tester, corrupt: '{"version":1,');
    expect(harness.services.favorites.recoveredFromCorruption, isTrue);
    expect(
      find.textContaining('The favorites file was damaged'),
      findsOneWidget,
    );
  });

  testWidgets('large text does not cut the favorites screen', (tester) async {
    await openFavorites(
      tester,
      textScale: 1.3,
      favorites: [Recipe(seed: 12), Recipe(seed: 17)],
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme keeps the grid readable', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await openFavorites(tester, favorites: [Recipe(seed: 12)]);
    final context = tester.element(find.byType(FavoritesScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
