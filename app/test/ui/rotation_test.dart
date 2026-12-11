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
import 'package:pastelia/ui/screens/rotation_screen.dart';
import 'package:pastelia/ui/widgets/controls.dart';

import 'harness.dart';

Future<Harness> openRotation(
  WidgetTester tester, {
  AppSettings Function(AppSettings)? settings,
  Iterable<Recipe> favorites = const [],
  double textScale = 1,
  Future<bool> Function()? openWallpaperPicker,
  Future<RotationWallpaperState> Function()? getWallpaperState,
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
        ),
      ),
    );
    expect(find.textContaining('Right now: Silk · Mint'), findsOneWidget);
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
        favorites: [Recipe(seed: 3)],
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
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
        favorites: [Recipe(seed: 3)],
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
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
