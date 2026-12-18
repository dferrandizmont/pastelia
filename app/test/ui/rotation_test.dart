import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';
import 'package:pastelia/rotation/rotation_queue.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/screens/rotation_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';
import 'package:pastelia/ui/widgets/icons.dart';
import 'package:pastelia/ui/widgets/thumbnail_tile.dart';

import 'harness.dart';

Future<Harness> openRotation(
  WidgetTester tester, {
  AppSettings Function(AppSettings)? settings,
  Iterable<Recipe> favorites = const [],
  double textScale = 1,
  Future<bool> Function()? openWallpaperPicker,
  Future<RotationWallpaperState> Function()? getWallpaperState,
  Future<List<RecentRotationRecipe>> Function()? getRecentRecipes,
  RotationPngRenderer? rotationRenderer,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(
    tester,
    settings: settings,
    favorites: favorites,
    rotationRenderer: rotationRenderer,
  );
  await tester.pumpWidget(
    TestApp(
      harness: harness,
      home: RotationScreen(
        openWallpaperPicker: openWallpaperPicker ?? () async => true,
        getWallpaperState:
            getWallpaperState ?? () async => RotationWallpaperState.none,
        getRecentRecipes: getRecentRecipes ?? () async => const [],
      ),
    ),
  );
  if (rotationRenderer == null) {
    await tester.pumpAndSettle();
  } else {
    // While the first queue is being prepared the button shows a spinner that
    // never stops on its own, so there is nothing to settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }
  return harness;
}

Future<Uint8List> renderRotationPng(
  Recipe recipe,
  int width,
  int height,
) async => Uint8List(1);

Future<void> waitForQueue(WidgetTester tester, Harness harness) async {
  final controller = harness.services.rotation!;
  await tester.runAsync(
    () => controller.pending.timeout(const Duration(seconds: 30)),
  );
  await tester.pumpAndSettle();
  expect(controller.firstQueuePublished.value, isTrue);
}

void main() {
  setUpAll(loadBricolage);

  testWidgets('explains the feature and how to switch it on', (tester) async {
    await openRotation(tester);
    expect(find.text('A wallpaper that changes by itself'), findsOneWidget);
    expect(
      find.textContaining('animated wallpaper for Android'),
      findsOneWidget,
    );
    expect(find.textContaining('Choose below when it changes'), findsOneWidget);
    expect(
      find.textContaining("Set Pastelia's animated wallpaper"),
      findsOneWidget,
    );
    expect(find.text('Rotation is off'), findsOneWidget);
    expect(find.text('When it changes'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);
    expect(find.text('Every day'), findsOneWidget);
    expect(find.text('Every unlock'), findsOneWidget);
    expect(find.text('Where the backgrounds come from'), findsOneWidget);
    expect(find.text('My favorites'), findsOneWidget);
    expect(
      find.textContaining('With 1 or 2, it adds other versions'),
      findsOneWidget,
    );
    expect(find.text('Surprise with your filters'), findsOneWidget);
    expect(find.textContaining('14 new backgrounds'), findsOneWidget);
  });

  testWidgets('Surprise says which gallery filters it follows', (tester) async {
    await openRotation(tester);
    expect(
      find.textContaining('Right now: all styles and colors'),
      findsOneWidget,
    );

    await openRotation(
      tester,
      settings: (s) => s.copyWith(
        galleryPosition: (
          index: 0,
          style: 'seda',
          family: ColorFamily.mint,
          code: null,
          excluded: '',
        ),
      ),
    );
    expect(find.textContaining('Right now: Silk · Mint'), findsOneWidget);

    // The styles left out of the gallery are left out of Surprise too.
    await openRotation(
      tester,
      settings: (s) => s.copyWith(
        excludedStyles: ['terrazo', 'prisma'],
        galleryPosition: (
          index: 0,
          style: null,
          family: ColorFamily.mint,
          code: null,
          excluded: 'prisma,terrazo',
        ),
      ),
    );
    expect(
      find.textContaining('Right now: All but 2 · Mint'),
      findsOneWidget,
    );

    // One style left out is named.
    await openRotation(
      tester,
      settings: (s) => s.copyWith(excludedStyles: ['terrazo']),
    );
    expect(find.textContaining('Right now: All but Terrazzo'), findsOneWidget);

    // With a style fixed there is nothing left out.
    await openRotation(
      tester,
      settings: (s) => s.copyWith(
        excludedStyles: ['terrazo'],
        galleryPosition: (
          index: 0,
          style: 'seda',
          family: null,
          code: null,
          excluded: '',
        ),
      ),
    );
    expect(find.textContaining('Right now: Silk'), findsOneWidget);
    expect(find.textContaining('All but'), findsNothing);
  });

  testWidgets('the summary counts the backgrounds of each source', (
    tester,
  ) async {
    Future<void> check(
      String text, {
      required int favorites,
      RotationSource source = RotationSource.favorites,
    }) async {
      await openRotation(
        tester,
        favorites: [for (var i = 0; i < favorites; i++) Recipe(seed: i + 1)],
        getWallpaperState: () async => RotationWallpaperState.home,
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: source,
        ),
      );
      expect(find.text('Rotation is on'), findsOneWidget);
      expect(find.text('Every day · $text'), findsOneWidget);
    }

    await check(
      '14 new backgrounds from Surprise, since you have no favorites yet',
      favorites: 0,
    );
    await check(
      'Up to 3 backgrounds: your favorites and other versions of them',
      favorites: 2,
    );
    await check('5 backgrounds from your favorites', favorites: 5);
    await check(
      '14 new backgrounds from Surprise',
      favorites: 5,
      source: RotationSource.surprise,
    );
  });

  testWidgets('mode and source are saved in the settings', (tester) async {
    final harness = await openRotation(
      tester,
      getWallpaperState: () async => RotationWallpaperState.home,
    );
    final settings = harness.services.settings;
    expect(settings.value.rotationMode, RotationMode.never);
    expect(settings.value.rotationSource, RotationSource.favorites);

    await tester.tap(find.text('Every day'));
    await settleIo(
      tester,
      until: () => settings.value.rotationMode == RotationMode.daily,
    );
    await tester.pumpAndSettle();
    expect(settings.value.rotationMode, RotationMode.daily);
    expect(find.text('Rotation is on'), findsOneWidget);
    expect(find.textContaining('Every day · '), findsOneWidget);

    await tester.tap(find.text('Every unlock'));
    await settleIo(
      tester,
      until: () => settings.value.rotationMode == RotationMode.onUnlock,
    );
    expect(settings.value.rotationMode, RotationMode.onUnlock);

    await tester.ensureVisible(find.text('Surprise with your filters'));
    await tester.tap(find.text('Surprise with your filters'));
    await settleIo(
      tester,
      until: () => settings.value.rotationSource == RotationSource.surprise,
    );
    expect(settings.value.rotationSource, RotationSource.surprise);

    await tester.tap(find.text('My favorites'));
    await settleIo(
      tester,
      until: () => settings.value.rotationSource == RotationSource.favorites,
    );
    expect(settings.value.rotationSource, RotationSource.favorites);
  });

  testWidgets('is in Spanish too', (tester) async {
    await openRotation(
      tester,
      settings: (s) => s.copyWith(language: AppLanguage.es),
    );
    expect(find.text('Un fondo que cambia solo'), findsOneWidget);
    expect(find.text('La rotación está desactivada'), findsOneWidget);
    expect(find.text('Sorpresa con tus filtros'), findsOneWidget);
    expect(find.text('Cada desbloqueo'), findsOneWidget);
    expect(find.text('Poner el fondo animado'), findsNothing);
  });

  testWidgets('the pending state is in Spanish too', (tester) async {
    await openRotation(
      tester,
      settings: (s) => s.copyWith(
        language: AppLanguage.es,
        rotationMode: RotationMode.daily,
      ),
    );
    expect(find.text('Falta poner el fondo animado'), findsOneWidget);
    expect(find.textContaining('Cada día. Tu móvil sigue'), findsOneWidget);
    expect(find.text('La rotación está activada'), findsNothing);
  });

  testWidgets('does not say the rotation is on until Android confirms it', (
    tester,
  ) async {
    final answer = Completer<RotationWallpaperState>();
    await openRotation(
      tester,
      settings: (s) => s.copyWith(rotationMode: RotationMode.onUnlock),
      getWallpaperState: () => answer.future,
    );
    expect(find.text('Checking your wallpaper'), findsOneWidget);
    expect(find.text('Rotation is on'), findsNothing);
    expect(find.text('Set the animated wallpaper'), findsOneWidget);

    answer.complete(RotationWallpaperState.none);
    await tester.pumpAndSettle();
    expect(find.text('The animated wallpaper is not set yet'), findsOneWidget);
    expect(find.textContaining('Every unlock.'), findsOneWidget);
    expect(find.text('Rotation is on'), findsNothing);
    expect(find.text('Set the animated wallpaper'), findsOneWidget);
  });

  final unknownResults = <String, Future<RotationWallpaperState> Function()>{
    'an unknown response': () async => RotationWallpaperState.unknown,
    'a query error': () async => throw StateError('unavailable'),
  };
  for (final entry in unknownResults.entries) {
    testWidgets('does not claim the wallpaper is missing after ${entry.key}', (
      tester,
    ) async {
      await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: entry.value,
      );
      expect(find.text('Couldn’t confirm your wallpaper'), findsOneWidget);
      expect(
        find.textContaining('animated wallpaper is still set'),
        findsOneWidget,
      );
      expect(find.text('Checking your wallpaper'), findsNothing);
      expect(find.text('The animated wallpaper is not set yet'), findsNothing);
      expect(find.text('Rotation is on'), findsNothing);
      expect(find.text('Set the animated wallpaper'), findsOneWidget);
    });
  }

  testWidgets('the unconfirmed state is in Spanish too', (tester) async {
    await openRotation(
      tester,
      settings: (s) => s.copyWith(
        language: AppLanguage.es,
        rotationMode: RotationMode.daily,
      ),
      getWallpaperState: () async => RotationWallpaperState.unknown,
    );
    expect(find.text('No se ha podido confirmar el fondo'), findsOneWidget);
    expect(find.textContaining('Mira en Inicio y en Bloqueo'), findsOneWidget);
    expect(find.text('Comprobando tu fondo'), findsNothing);
  });

  for (final state in [
    RotationWallpaperState.home,
    RotationWallpaperState.lock,
    RotationWallpaperState.both,
  ]) {
    testWidgets('shows the active state and frequency for ${state.name}', (
      tester,
    ) async {
      await openRotation(
        tester,
        favorites: [Recipe(seed: 1), Recipe(seed: 2), Recipe(seed: 3)],
        settings: (s) => s.copyWith(rotationMode: RotationMode.onUnlock),
        getWallpaperState: () async => state,
      );
      expect(find.text('Rotation is on'), findsOneWidget);
      expect(
        find.text('Every unlock · 3 backgrounds from your favorites'),
        findsOneWidget,
      );
      expect(find.text('The animated wallpaper is not set yet'), findsNothing);
      expect(find.text('Set the animated wallpaper'), findsNothing);
      expect(
        find.textContaining('Only on the Home screen'),
        state == RotationWallpaperState.home ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('Only on the Lock screen'),
        state == RotationWallpaperState.lock ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('checks again when the app comes back to the foreground', (
    tester,
  ) async {
    var wallpaper = RotationWallpaperState.none;
    await openRotation(
      tester,
      settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
      getWallpaperState: () async => wallpaper,
    );
    expect(find.text('The animated wallpaper is not set yet'), findsOneWidget);

    wallpaper = RotationWallpaperState.lock;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Rotation is on'), findsOneWidget);
    expect(find.text('The animated wallpaper is not set yet'), findsNothing);
  });

  group('coming back from the detail of a recent background', () {
    List<RecentRotationRecipe> recents() => [
      (recipe: Recipe(seed: 1), pngPath: null),
      (recipe: Recipe(seed: 2), pngPath: null),
    ];

    Future<void> openDetailAndBack(
      WidgetTester tester, {
      VoidCallback? whileOpen,
    }) async {
      await tester.tap(find.byType(ThumbnailTile).first);
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      whileOpen?.call();
      Navigator.of(tester.element(find.byType(DetailScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
    }

    testWidgets('asks again: a still wallpaper replaced both screens', (
      tester,
    ) async {
      var wallpaper = RotationWallpaperState.both;
      var asked = 0;
      await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () async {
          asked++;
          return wallpaper;
        },
        getRecentRecipes: () async => recents(),
      );
      expect(asked, 1);
      expect(find.text('Rotation is on'), findsOneWidget);

      await openDetailAndBack(
        tester,
        whileOpen: () => wallpaper = RotationWallpaperState.none,
      );
      expect(asked, 2);
      expect(find.text('Rotation is on'), findsNothing);
      expect(find.text('The animated wallpaper is not set yet'), findsOneWidget);
      expect(find.text('Set the animated wallpaper'), findsOneWidget);
    });

    testWidgets('asks again: a still wallpaper replaced the lock screen', (
      tester,
    ) async {
      var wallpaper = RotationWallpaperState.both;
      await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () async => wallpaper,
        getRecentRecipes: () async => recents(),
      );
      expect(find.textContaining('Only on the'), findsNothing);

      await openDetailAndBack(
        tester,
        whileOpen: () => wallpaper = RotationWallpaperState.home,
      );
      // The animated wallpaper stays on the home screen only.
      expect(find.textContaining('Only on the Home screen'), findsOneWidget);

      await openDetailAndBack(
        tester,
        whileOpen: () => wallpaper = RotationWallpaperState.lock,
      );
      expect(find.textContaining('Only on the Lock screen'), findsOneWidget);
      expect(find.textContaining('Only on the Home screen'), findsNothing);
    });

    testWidgets('an older answer never overrides a newer one', (tester) async {
      final answers = <Completer<RotationWallpaperState>>[];
      var gate = false;
      await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () {
          if (!gate) return Future.value(RotationWallpaperState.both);
          final answer = Completer<RotationWallpaperState>();
          answers.add(answer);
          return answer.future;
        },
        getRecentRecipes: () async => recents(),
      );
      expect(find.text('Rotation is on'), findsOneWidget);

      // The app resumes: the question is slow to be answered.
      gate = true;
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
      await tester.pump();
      expect(answers, hasLength(1));

      // Meanwhile the person leaves for the detail and comes back: a newer
      // question, answered at once.
      await tester.tap(find.byType(ThumbnailTile).first);
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(DetailScreen))).pop();
      await tester.pumpAndSettle();
      expect(answers, hasLength(2));
      answers[1].complete(RotationWallpaperState.lock);
      await tester.pumpAndSettle();
      expect(find.textContaining('Only on the Lock screen'), findsOneWidget);

      // The older answer arrives last and says something stale.
      answers[0].complete(RotationWallpaperState.none);
      await tester.pumpAndSettle();
      expect(find.textContaining('Only on the Lock screen'), findsOneWidget);
      expect(find.text('The animated wallpaper is not set yet'), findsNothing);
    });
  });

  testWidgets(
    'never asks Android on iOS',
    (tester) async {
      var calls = 0;
      await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () async {
          calls++;
          return RotationWallpaperState.home;
        },
      );
      expect(calls, 0);
      expect(find.text('Rotation is on'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('the wallpaper picker button only shows when rotation is on', (
    tester,
  ) async {
    final harness = await openRotation(tester);
    final settings = harness.services.settings;
    expect(find.text('Set the animated wallpaper'), findsNothing);

    await tester.tap(find.text('Every day'));
    await settleIo(
      tester,
      until: () => settings.value.rotationMode == RotationMode.daily,
    );
    await tester.pumpAndSettle();
    expect(find.text('Set the animated wallpaper'), findsOneWidget);

    await tester.tap(find.text('Every unlock'));
    await settleIo(
      tester,
      until: () => settings.value.rotationMode == RotationMode.onUnlock,
    );
    await tester.pumpAndSettle();
    expect(find.text('Set the animated wallpaper'), findsOneWidget);

    await tester.tap(find.text('Never'));
    await settleIo(
      tester,
      until: () => settings.value.rotationMode == RotationMode.never,
    );
    await tester.pumpAndSettle();
    expect(find.text('Set the animated wallpaper'), findsNothing);
  });

  testWidgets('the wallpaper picker button waits for the first queue', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var calls = 0;
    final rendering = (await tester.runAsync(
      () async => Completer<Uint8List>(),
    ))!;
    final harness = await openRotation(
      tester,
      favorites: [Recipe(seed: 3)],
      settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
      rotationRenderer: (_, _, _) => rendering.future,
      openWallpaperPicker: () async {
        calls++;
        return true;
      },
    );
    final preparing = find.text('Preparing your first backgrounds…');
    final button = find.ancestor(of: preparing, matching: find.byType(PButton));
    expect(preparing, findsOneWidget);
    expect(find.text('Set the animated wallpaper'), findsNothing);
    expect(tester.widget<PButton>(button).busy, isTrue);
    expect(tester.widget<PButton>(button).onPressed, isNull);
    expect(
      find.descendant(
        of: button,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    // The state is also spoken: a disabled button that names what it waits for.
    final announced = tester.getSemantics(
      find.bySemanticsLabel('Preparing your first backgrounds…'),
    );
    expect(announced.flagsCollection.isButton, isTrue);
    expect(announced.flagsCollection.isEnabled, Tristate.isFalse);
    semantics.dispose();
    await tester.tap(preparing);
    expect(calls, 0);

    rendering.complete(Uint8List(1));
    await waitForQueue(tester, harness);
    final label = find.text('Set the animated wallpaper');
    final ready = find.ancestor(of: label, matching: find.byType(PButton));
    expect(preparing, findsNothing);
    expect(tester.widget<PButton>(ready).busy, isFalse);
    expect(tester.widget<PButton>(ready).onPressed, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the preparing state is in Spanish too', (tester) async {
    final rendering = (await tester.runAsync(
      () async => Completer<Uint8List>(),
    ))!;
    final harness = await openRotation(
      tester,
      favorites: [Recipe(seed: 3)],
      settings: (s) => s.copyWith(
        language: AppLanguage.es,
        rotationMode: RotationMode.daily,
      ),
      rotationRenderer: (_, _, _) => rendering.future,
    );
    expect(find.text('Preparando tus primeros fondos…'), findsOneWidget);
    expect(find.text('Poner el fondo animado'), findsNothing);

    rendering.complete(Uint8List(1));
    await waitForQueue(tester, harness);
    expect(find.text('Preparando tus primeros fondos…'), findsNothing);
    expect(find.text('Poner el fondo animado'), findsOneWidget);
  });

  testWidgets('shows a SnackBar when the wallpaper picker cannot open', (
    tester,
  ) async {
    var calls = 0;
    final harness = await openRotation(
      tester,
      settings: (s) => s.copyWith(rotationMode: RotationMode.onUnlock),
      rotationRenderer: renderRotationPng,
      openWallpaperPicker: () async {
        calls++;
        return false;
      },
    );
    await waitForQueue(tester, harness);
    await tester.tap(find.text('Set the animated wallpaper'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, 1);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Could not open the wallpaper picker'), findsOneWidget);
  });

  testWidgets('shows the Spanish button and SnackBar when the picker fails', (
    tester,
  ) async {
    final harness = await openRotation(
      tester,
      settings: (s) => s.copyWith(
        language: AppLanguage.es,
        rotationMode: RotationMode.daily,
      ),
      rotationRenderer: renderRotationPng,
      openWallpaperPicker: () async => throw StateError('unavailable'),
    );
    await waitForQueue(tester, harness);
    expect(find.text('Poner el fondo animado'), findsOneWidget);
    await tester.tap(find.text('Poner el fondo animado'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      find.text('No se ha podido abrir el selector de fondos'),
      findsOneWidget,
    );
  });

  group('number of backgrounds', () {
    final slider = find.byType(Slider);

    testWidgets('the slider saves the count and Surprise says it', (
      tester,
    ) async {
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationSource: RotationSource.surprise),
      );
      final settings = harness.services.settings;
      expect(find.text('Number of backgrounds'), findsOneWidget);
      expect(tester.widget<Slider>(slider).value, 14);
      expect(tester.widget<Slider>(slider).min, minRotationCount);
      expect(tester.widget<Slider>(slider).max, maxRotationCount);
      expect(
        find.textContaining('14 new backgrounds from the gallery'),
        findsOneWidget,
      );

      await tester.ensureVisible(slider);
      await tester.drag(slider, const Offset(-1000, 0));
      await tester.pump();
      // While it moves the screen follows it, and nothing is saved yet.
      expect(
        find.textContaining('5 new backgrounds from the gallery'),
        findsOneWidget,
      );
      await settleIo(tester, until: () => settings.value.rotationCount == 5);
      expect(settings.value.rotationCount, 5);
      expect(
        find.textContaining('5 new backgrounds from the gallery'),
        findsOneWidget,
      );
      expect(find.textContaining('14 new backgrounds'), findsNothing);

      await tester.drag(slider, const Offset(1000, 0));
      await settleIo(tester, until: () => settings.value.rotationCount == 50);
      expect(settings.value.rotationCount, 50);
      expect(
        find.textContaining('50 new backgrounds from the gallery'),
        findsOneWidget,
      );
    });

    testWidgets('a step from a screen reader is saved after a pause', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(rotationSource: RotationSource.surprise),
      );
      final settings = harness.services.settings;
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      tester.semantics.increase(
        find.semantics.byAction(SemanticsAction.increase),
      );
      await tester.pump();
      expect(settings.value.rotationCount, 14);
      await tester.pump(const Duration(milliseconds: 700));
      await settleIo(tester, until: () => settings.value.rotationCount == 15);
      expect(settings.value.rotationCount, 15);
      expect(find.textContaining('15 new backgrounds'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'it follows the source: shown for Surprise, hidden for favorites',
      (tester) async {
        await openRotation(
          tester,
          favorites: [Recipe(seed: 1), Recipe(seed: 2), Recipe(seed: 3)],
        );
        expect(slider, findsNothing);

        await tester.ensureVisible(find.text('Surprise with your filters'));
        await tester.tap(find.text('Surprise with your filters'));
        await tester.pumpAndSettle();
        await settleIo(tester, until: () => slider.evaluate().isNotEmpty);
        expect(slider, findsOneWidget);
      },
    );

    testWidgets('with Favorites and none saved it still applies, and says so', (
      tester,
    ) async {
      await openRotation(tester);
      expect(slider, findsOneWidget);
      expect(
        find.textContaining('Used while you have no favorites.'),
        findsOneWidget,
      );
    });

    testWidgets('is in Spanish too', (tester) async {
      await openRotation(
        tester,
        settings: (s) => s.copyWith(
          language: AppLanguage.es,
          rotationSource: RotationSource.surprise,
          rotationCount: 20,
        ),
      );
      expect(find.text('Número de fondos'), findsOneWidget);
      expect(
        find.textContaining('20 fondos nuevos de la galería'),
        findsOneWidget,
      );
    });
  });

  group('generate new backgrounds', () {
    testWidgets('asks first, and only generates once confirmed', (
      tester,
    ) async {
      var renders = 0;
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
        getWallpaperState: () async => RotationWallpaperState.home,
        rotationRenderer: (_, _, _) async {
          renders++;
          return Uint8List(1);
        },
      );
      await waitForQueue(tester, harness);
      final before = renders;
      expect(before, greaterThan(0));

      final button = find.text('Generate new backgrounds');
      await tester.ensureVisible(button);
      // The controller's futures belong to the zone that asks for them, and
      // its files are read for real: the taps that reach it run there too.
      await tester.runAsync(() => tester.tap(button));
      await tester.pumpAndSettle();
      expect(find.text('Generate new backgrounds?'), findsOneWidget);
      expect(
        find.textContaining('Every background made so far will be discarded'),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => harness.services.rotation!.pending.timeout(
          const Duration(seconds: 30),
        ),
      );
      expect(find.text('Generate new backgrounds?'), findsNothing);
      expect(renders, before);

      await tester.runAsync(() => tester.tap(button));
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('Generate')));
      await tester.pump();
      await tester.runAsync(
        () => harness.services.rotation!.pending.timeout(
          const Duration(seconds: 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(renders, greaterThan(before));
    });

    for (final language in [AppLanguage.en, AppLanguage.es]) {
      testWidgets('says so when making them fails (${language.name})', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        var fail = false;
        final harness = await openRotation(
          tester,
          settings: (s) => s.copyWith(
            language: language,
            rotationMode: RotationMode.daily,
            rotationSource: RotationSource.surprise,
            rotationCount: 5,
          ),
          getWallpaperState: () async => RotationWallpaperState.home,
          rotationRenderer: (_, _, _) async {
            if (fail) throw StateError('no memory');
            return Uint8List(1);
          },
        );
        await waitForQueue(tester, harness);
        final message = language == AppLanguage.en
            ? "Couldn't make the new backgrounds. Try again in a moment."
            : 'No se pudieron crear los fondos nuevos. Prueba otra vez en un '
                  'momento.';
        expect(find.text(message), findsNothing);

        fail = true;
        final button = find.text(
          language == AppLanguage.en
              ? 'Generate new backgrounds'
              : 'Generar fondos nuevos',
        );
        await tester.ensureVisible(button);
        await tester.runAsync(() => tester.tap(button));
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => tester.tap(
            find.text(language == AppLanguage.en ? 'Generate' : 'Generar'),
          ),
        );
        await tester.pump();
        await tester.runAsync(
          () => harness.services.rotation!.pending.timeout(
            const Duration(seconds: 30),
          ),
        );
        await settleIo(
          tester,
          until: () => find.text(message).evaluate().isNotEmpty,
        );
        expect(find.text(message), findsOneWidget);
        // A live region, so a screen reader announces it.
        expect(
          tester.getSemantics(find.text(message)),
          isSemantics(label: message, isLiveRegion: true),
        );
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }

    testWidgets('a regeneration that works says nothing', (tester) async {
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
        getWallpaperState: () async => RotationWallpaperState.home,
        rotationRenderer: renderRotationPng,
      );
      await waitForQueue(tester, harness);
      final button = find.text('Generate new backgrounds');
      await tester.ensureVisible(button);
      await tester.runAsync(() => tester.tap(button));
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('Generate')));
      await tester.pump();
      await tester.runAsync(
        () => harness.services.rotation!.pending.timeout(
          const Duration(seconds: 30),
        ),
      );
      await settleIo(tester);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('is off while the rotation is off', (tester) async {
      await openRotation(tester, rotationRenderer: renderRotationPng);
      final button = find.ancestor(
        of: find.text('Generate new backgrounds'),
        matching: find.byType(PButton),
      );
      await tester.ensureVisible(button);
      expect(tester.widget<PButton>(button).onPressed, isNull);
      expect(
        find.text('Choose when it changes to generate backgrounds.'),
        findsOneWidget,
      );
    });

    testWidgets('is off while a batch is being made', (tester) async {
      final rendering = (await tester.runAsync(
        () async => Completer<Uint8List>(),
      ))!;
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
        rotationRenderer: (_, _, _) => rendering.future,
      );
      await settleIo(
        tester,
        until: () => harness.services.rotation!.progress.value.isGenerating,
      );
      final button = find.ancestor(
        of: find.text('Generate new backgrounds'),
        matching: find.byType(PButton),
      );
      await tester.ensureVisible(button);
      expect(tester.widget<PButton>(button).busy, isTrue);
      expect(tester.widget<PButton>(button).onPressed, isNull);
      rendering.complete(Uint8List(1));
    });

    testWidgets('is in Spanish too', (tester) async {
      await openRotation(
        tester,
        settings: (s) => s.copyWith(language: AppLanguage.es),
        rotationRenderer: renderRotationPng,
      );
      expect(find.text('Generar fondos nuevos'), findsOneWidget);
      expect(
        find.text('Elige cuándo cambia para poder generar fondos.'),
        findsOneWidget,
      );
    });

    testWidgets('is not offered where the app cannot render', (tester) async {
      await openRotation(tester);
      expect(find.text('Generate new backgrounds'), findsNothing);
    });

    testWidgets('with no favorites it still makes a new batch', (tester) async {
      await openRotation(tester, rotationRenderer: renderRotationPng);
      expect(find.text('Generate new backgrounds'), findsOneWidget);
      expect(find.text('Refresh the extra versions'), findsNothing);
      expect(find.text('Change favorites'), findsNothing);
    });

    testWidgets('with one or two favorites it refreshes their versions', (
      tester,
    ) async {
      var renders = 0;
      final harness = await openRotation(
        tester,
        favorites: [Recipe(seed: 3), Recipe(seed: 4)],
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () async => RotationWallpaperState.home,
        rotationRenderer: (_, _, _) async {
          renders++;
          return Uint8List(1);
        },
      );
      await waitForQueue(tester, harness);
      final before = renders;
      expect(find.text('Generate new backgrounds'), findsNothing);
      expect(find.text('Change favorites'), findsNothing);
      expect(
        find.textContaining('Your favorites stay as they are'),
        findsOneWidget,
      );

      final button = find.text('Refresh the extra versions');
      await tester.ensureVisible(button);
      await tester.runAsync(() => tester.tap(button));
      await tester.pumpAndSettle();
      // The question does not say everything is discarded: the favorites stay.
      expect(find.text('Refresh the extra versions?'), findsOneWidget);
      expect(find.textContaining("Your favorites won't change."), findsOneWidget);
      expect(find.textContaining('Every background made so far'), findsNothing);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(renders, before);

      await tester.runAsync(() => tester.tap(button));
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('Refresh')));
      await tester.pump();
      await tester.runAsync(
        () => harness.services.rotation!.pending.timeout(
          const Duration(seconds: 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(renders, greaterThan(before));
    });

    testWidgets('the refresh is off while the rotation is off', (tester) async {
      await openRotation(
        tester,
        favorites: [Recipe(seed: 3)],
        rotationRenderer: renderRotationPng,
      );
      final button = find.ancestor(
        of: find.text('Refresh the extra versions'),
        matching: find.byType(PButton),
      );
      await tester.ensureVisible(button);
      expect(tester.widget<PButton>(button).onPressed, isNull);
      expect(
        find.text('Choose when it changes to generate backgrounds.'),
        findsOneWidget,
      );
    });

    testWidgets('with three or more favorites it explains and offers them', (
      tester,
    ) async {
      var renders = 0;
      final harness = await openRotation(
        tester,
        favorites: [for (var i = 1; i <= 3; i++) Recipe(seed: i)],
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
        getWallpaperState: () async => RotationWallpaperState.home,
        rotationRenderer: (_, _, _) async {
          renders++;
          return Uint8List(1);
        },
      );
      await waitForQueue(tester, harness);
      final before = renders;
      expect(find.text('Generate new backgrounds'), findsNothing);
      expect(find.text('Refresh the extra versions'), findsNothing);
      final explanation = find.textContaining(
        'Rotation uses your favorites exactly as they are',
      );
      await tester.ensureVisible(explanation);
      expect(explanation, findsOneWidget);
      expect(find.textContaining('choose Surprise'), findsOneWidget);

      // Not a dead end: the button leads to Favorites, and nothing is rendered.
      final button = find.text('Change favorites');
      await tester.ensureVisible(button);
      expect(
        tester.widget<PButton>(find.byType(PButton).last).onPressed,
        isNotNull,
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(FavoritesScreen), findsOneWidget);
      expect(renders, before);
    });

    testWidgets('the three-favorites explanation is in Spanish too', (
      tester,
    ) async {
      await openRotation(
        tester,
        favorites: [for (var i = 1; i <= 3; i++) Recipe(seed: i)],
        settings: (s) => s.copyWith(language: AppLanguage.es),
        rotationRenderer: renderRotationPng,
      );
      final text = find.textContaining(
        'La rotación usa tus favoritos tal cual',
      );
      await tester.ensureVisible(text);
      expect(text, findsOneWidget);
      expect(find.text('Cambiar favoritos'), findsOneWidget);
      expect(find.text('Generar fondos nuevos'), findsNothing);
    });

    testWidgets('the button follows the favorites as they change', (
      tester,
    ) async {
      final harness = await openRotation(
        tester,
        favorites: [for (var i = 1; i <= 3; i++) Recipe(seed: i)],
        rotationRenderer: renderRotationPng,
      );
      expect(find.text('Change favorites'), findsOneWidget);
      await tester.runAsync(
        () => harness.services.favorites.remove(Recipe(seed: 3)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Change favorites'), findsNothing);
      expect(find.text('Refresh the extra versions'), findsOneWidget);
    });
  });

  group('recent backgrounds', () {
    List<RecentRotationRecipe> recents(int count) => [
      for (var i = 1; i <= count; i++) (recipe: Recipe(seed: i), pngPath: null),
    ];
    AppSettings on(AppSettings s) =>
        s.copyWith(rotationMode: RotationMode.daily);

    testWidgets('show up to six thumbnails, newest first', (tester) async {
      await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async => recents(8),
      );
      expect(find.text('Recent'), findsOneWidget);
      expect(
        find.textContaining('The latest backgrounds your phone showed'),
        findsOneWidget,
      );
      final tiles = find.byType(ThumbnailTile, skipOffstage: false);
      expect(tiles, findsNWidgets(6));
      final seeds = [
        for (final tile in tester.widgetList<ThumbnailTile>(tiles))
          tile.recipe.seed,
      ];
      expect(seeds, [1, 2, 3, 4, 5, 6]);
    });

    testWidgets('a tile opens its detail, where it can be saved', (
      tester,
    ) async {
      await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async => recents(3),
      );
      await tester.tap(find.byType(ThumbnailTile).at(1));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      expect(find.text('Seed 2'), findsOneWidget);
    });

    testWidgets('mark the ones already in favorites', (tester) async {
      final semantics = tester.ensureSemantics();
      final harness = await openRotation(
        tester,
        settings: on,
        favorites: [Recipe(seed: 2)],
        getRecentRecipes: () async => recents(3),
      );
      expect(
        find.bySemanticsLabel(RegExp(r'seed 2, already in your favorites')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Open wallpaper .*, seed 1$')),
        findsOneWidget,
      );
      expect(find.byType(PIcon), findsWidgets);
      // Saving one from its detail updates the mark when back.
      await tester.runAsync(
        () => harness.services.favorites.add(Recipe(seed: 1)),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'seed 1, already in your favorites')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('are hidden while the rotation is off', (tester) async {
      await openRotation(tester, getRecentRecipes: () async => recents(3));
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(ThumbnailTile), findsNothing);
    });

    testWidgets('are hidden when there are none', (tester) async {
      await openRotation(tester, settings: on);
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(ThumbnailTile), findsNothing);
    });

    testWidgets('are hidden if Android cannot answer', (tester) async {
      await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async => throw StateError('no channel'),
      );
      expect(find.text('Recent'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('are asked for again when the app resumes', (tester) async {
      var list = recents(1);
      var asked = 0;
      await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async {
          asked++;
          return list;
        },
      );
      expect(find.byType(ThumbnailTile), findsOneWidget);
      expect(asked, 1);
      list = recents(3);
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
      expect(asked, 2);
      expect(find.byType(ThumbnailTile), findsNWidgets(3));
    });

    Future<void> switchTo(
      WidgetTester tester,
      String label,
      RotationMode mode,
      Harness harness,
    ) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await settleIo(
        tester,
        until: () => harness.services.settings.value.rotationMode == mode,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('do not come back when the rotation is switched off and on', (
      tester,
    ) async {
      var list = recents(3);
      final harness = await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async => list,
        rotationRenderer: renderRotationPng,
      );
      expect(find.byType(ThumbnailTile), findsNWidgets(3));

      await switchTo(tester, 'Never', RotationMode.never, harness);
      expect(find.text('Recent'), findsNothing);
      // The service deleted its list when the rotation was switched off.
      list = const [];

      await switchTo(tester, 'Every day', RotationMode.daily, harness);
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(ThumbnailTile), findsNothing);
    });

    testWidgets('an answer that arrives late does not bring them back', (
      tester,
    ) async {
      final answers = <Completer<List<RecentRotationRecipe>>>[];
      var list = recents(3);
      var gate = false;
      final harness = await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () {
          if (!gate) return Future.value(list);
          final answer = Completer<List<RecentRotationRecipe>>();
          answers.add(answer);
          return answer.future;
        },
      );
      expect(find.byType(ThumbnailTile), findsNWidgets(3));

      // The app resumes and asks again, but the answer takes its time.
      gate = true;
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
      await tester.pump();
      expect(answers, hasLength(1));

      await switchTo(tester, 'Never', RotationMode.never, harness);
      list = const [];
      gate = false;
      await switchTo(tester, 'Every day', RotationMode.daily, harness);
      expect(find.byType(ThumbnailTile), findsNothing);

      // What the service said before it was switched off arrives now.
      answers.single.complete(recents(3));
      await tester.pumpAndSettle();
      expect(find.text('Recent'), findsNothing);
      expect(find.byType(ThumbnailTile), findsNothing);
    });

    testWidgets('a rotation that is off is not asked for them', (tester) async {
      var asked = 0;
      await openRotation(
        tester,
        getRecentRecipes: () async {
          asked++;
          return recents(3);
        },
      );
      final atOpen = asked;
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
      expect(asked, atOpen);
      expect(find.byType(ThumbnailTile), findsNothing);
    });

    testWidgets('two versions of the same seed have different labels', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final base = Recipe(seed: 7);
      final version = base.nextVersion(changePalette: false)!;
      final colored = Recipe(
        seed: 7,
        paletteOverride: Recipe(seed: 40).effectivePalette,
      );
      await openRotation(
        tester,
        settings: on,
        favorites: [base],
        getRecentRecipes: () async => [
          (recipe: base, pngPath: null),
          (recipe: version, pngPath: null),
          (recipe: colored, pngPath: null),
          (recipe: Recipe(seed: 8), pngPath: null),
        ],
      );
      final labels = [
        for (final tile in tester.widgetList<ThumbnailTile>(
          find.byType(ThumbnailTile),
        ))
          tile.semanticsLabel,
      ];
      expect(labels.toSet(), hasLength(4));
      // A favorite is still announced as one, with where it is in the list.
      expect(
        labels[0],
        'Open wallpaper Mesh, seed 7, 1 of 4, already in your favorites',
      );
      expect(labels[1], 'Open wallpaper Mesh, seed 7, version 1, 2 of 4');
      expect(labels[2], 'Open wallpaper Mesh, seed 7, own colors, 3 of 4');
      // What is not ambiguous stays short.
      expect(labels[3], 'Open wallpaper Mesh, seed 8');
      expect(
        find.bySemanticsLabel('Open wallpaper Mesh, seed 7, version 1, 2 of 4'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('the labels of the versions are in Spanish too', (
      tester,
    ) async {
      final base = Recipe(seed: 7);
      await openRotation(
        tester,
        settings: (s) => s.copyWith(
          language: AppLanguage.es,
          rotationMode: RotationMode.daily,
        ),
        favorites: [base],
        getRecentRecipes: () async => [
          (recipe: base, pngPath: null),
          (recipe: base.nextVersion(changePalette: false)!, pngPath: null),
        ],
      );
      final labels = [
        for (final tile in tester.widgetList<ThumbnailTile>(
          find.byType(ThumbnailTile),
        ))
          tile.semanticsLabel,
      ];
      expect(labels, [
        'Abrir fondo Malla, semilla 7, 1 de 2, ya en tus favoritos',
        'Abrir fondo Malla, semilla 7, versión 1, 2 de 2',
      ]);
    });

    testWidgets('saving one from its detail heart marks it when back', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final recipe = Recipe(
        seed: 9,
        style: 'seda',
        softness: .3,
        variant: 2,
        paletteOverride: Recipe(seed: 40).effectivePalette,
      );
      final harness = await openRotation(
        tester,
        settings: on,
        getRecentRecipes: () async => [
          (recipe: Recipe(seed: 1), pngPath: null),
          (recipe: recipe, pngPath: null),
        ],
      );
      await tester.tap(find.byType(ThumbnailTile).last);
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);

      final favorites = harness.services.favorites;
      await tester.tap(find.bySemanticsLabel('Add to favorites'));
      await settleIo(tester, until: () => favorites.value.isNotEmpty);
      expect(favorites.value, hasLength(1));
      expect(favorites.value.single.recipe.toCode(), recipe.toCode());

      Navigator.of(tester.element(find.byType(DetailScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
      // The same recipe, the whole code, now carries the favorite's mark.
      final tile = tester.widget<ThumbnailTile>(
        find.byType(ThumbnailTile).last,
      );
      expect(tile.recipe.toCode(), recipe.toCode());
      expect(tile.semanticsLabel, contains('already in your favorites'));
      expect(
        tester
            .widget<ThumbnailTile>(find.byType(ThumbnailTile).first)
            .semanticsLabel,
        isNot(contains('already in your favorites')),
      );
      semantics.dispose();
    });

    testWidgets('are in Spanish too', (tester) async {
      await openRotation(
        tester,
        settings: (s) => s.copyWith(
          language: AppLanguage.es,
          rotationMode: RotationMode.daily,
        ),
        getRecentRecipes: () async => recents(2),
      );
      expect(find.text('Recientes'), findsOneWidget);
      expect(
        find.textContaining('Los últimos fondos que ha mostrado el móvil'),
        findsOneWidget,
      );
    });

    for (final dark in [false, true]) {
      testWidgets(
        'fit at 200% in Spanish, ${dark ? 'dark' : 'light'}, with 48 dp targets',
        (tester) async {
          if (dark) {
            tester.platformDispatcher.platformBrightnessTestValue =
                Brightness.dark;
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );
          }
          await openRotation(
            tester,
            textScale: 2,
            favorites: [Recipe(seed: 1)],
            settings: (s) => s.copyWith(
              language: AppLanguage.es,
              rotationMode: RotationMode.daily,
            ),
            getRecentRecipes: () async => recents(6),
          );
          expect(find.text('Recientes'), findsOneWidget);
          final size = tester.getSize(find.byType(ThumbnailTile).first);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('progress', () {
    testWidgets('shows N of M while a batch is made and hides when done', (
      tester,
    ) async {
      final gates = <Completer<Uint8List>>[];
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
        rotationRenderer: (_, _, _) {
          final gate = Completer<Uint8List>();
          gates.add(gate);
          return gate.future;
        },
      );
      final controller = harness.services.rotation!;
      await settleIo(tester, until: () => gates.isNotEmpty);
      expect(find.text('Making your backgrounds'), findsOneWidget);
      expect(find.text('0 of 5'), findsOneWidget);
      var bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0);
      // The button of the first setup is still there, with its spinner.
      expect(find.text('Preparing your first backgrounds…'), findsOneWidget);

      gates.removeAt(0).complete(Uint8List(1));
      await settleIo(tester, until: () => controller.progress.value.done == 1);
      expect(find.text('1 of 5'), findsOneWidget);
      bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, closeTo(0.2, 0.001));

      // The rest, one at a time as the queue asks for them.
      for (var done = 2; done <= 5; done++) {
        await settleIo(tester, until: () => gates.isNotEmpty);
        gates.removeAt(0).complete(Uint8List(1));
        await settleIo(
          tester,
          until: () =>
              controller.progress.value.done == done ||
              !controller.progress.value.isGenerating,
        );
      }
      await waitForQueue(tester, harness);
      expect(find.text('Making your backgrounds'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('is in Spanish too', (tester) async {
      final gates = <Completer<Uint8List>>[];
      final harness = await openRotation(
        tester,
        settings: (s) => s.copyWith(
          language: AppLanguage.es,
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
        rotationRenderer: (_, _, _) {
          final gate = Completer<Uint8List>();
          gates.add(gate);
          return gate.future;
        },
      );
      await settleIo(tester, until: () => gates.isNotEmpty);
      expect(find.text('Preparando tus fondos'), findsOneWidget);
      expect(find.text('0 de 5'), findsOneWidget);
      // Let the queue finish so nothing is left rendering at the end.
      while (!harness.services.rotation!.firstQueuePublished.value) {
        for (final gate in gates.toList()) {
          gates.remove(gate);
          gate.complete(Uint8List(1));
        }
        await settleIo(tester, until: () => gates.isNotEmpty);
        if (gates.isEmpty) break;
      }
    });
  });

  for (final dark in [false, true]) {
    testWidgets(
      'the count and generate rows at 200% in Spanish fit, ${dark ? 'dark' : 'light'}',
      (tester) async {
        if (dark) {
          tester.platformDispatcher.platformBrightnessTestValue =
              Brightness.dark;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
        }
        await openRotation(
          tester,
          textScale: 2,
          settings: (s) => s.copyWith(
            language: AppLanguage.es,
            rotationMode: RotationMode.daily,
            rotationSource: RotationSource.surprise,
          ),
          rotationRenderer: renderRotationPng,
        );
        await tester.scrollUntilVisible(
          find.text('Generar fondos nuevos'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(Slider), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets('text at 200% fits in ${dark ? 'dark' : 'light'} mode', (
      tester,
    ) async {
      if (dark) {
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      }
      await openRotation(
        tester,
        textScale: 2,
        favorites: [Recipe(seed: 3), Recipe(seed: 4)],
        settings: (s) => s.copyWith(
          rotationMode: RotationMode.onUnlock,
          galleryPosition: (
            index: 0,
            style: 'composicion',
            family: ColorFamily.terrosa,
            code: null,
            excluded: '',
          ),
        ),
      );
      final context = tester.element(find.byType(RotationScreen));
      expect(
        Theme.of(context).brightness,
        dark ? Brightness.dark : Brightness.light,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.textContaining('Right now: Composition'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
