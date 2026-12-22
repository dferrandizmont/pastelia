import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';
import 'package:pastelia/render/malla_renderer.dart';
import 'package:pastelia/render/thumbnail_service.dart';
import 'package:pastelia/review/review_service.dart';
import 'package:pastelia/rotation/rotation_controller.dart';
import 'package:pastelia/rotation/rotation_queue.dart';
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/ui/app.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/controls.dart';

import '../support/scripted_photo_colors.dart';
import '../support/fake_wallpaper_applier.dart';

/// Loads Bricolage Grotesque so text measures like it does on a phone. Call
/// from setUpAll.
Future<void> loadBricolage() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final loader = FontLoader('Bricolage Grotesque')
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque.ttf'));
  await loader.load();
}

/// The icon button named [label].
Finder iconButton(String label) => find.byWidgetPredicate(
  (widget) => widget is PIconButton && widget.label == label,
);

/// An applier whose result the test scripts.
final class ScriptedApplier implements WallpaperApplier {
  ScriptedApplier({
    this.outcome = WallpaperOutcome.applied,
    this.error,
    this.gate,
  });

  WallpaperOutcome outcome;
  Object? error;

  /// When set, apply waits for it, like a slow system call.
  Completer<void>? gate;
  var calls = 0;
  final applied = <({Recipe recipe, WallpaperTarget target})>[];
  final saved = <Recipe>[];

  @override
  bool get supportsDirectApply => true;

  @override
  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    ui.FlutterView? view,
  }) async {
    calls++;
    await gate?.future;
    if (error case final error?) throw error;
    applied.add((recipe: recipe, target: target));
    return outcome;
  }

  @override
  Future<void> save(Recipe recipe, {ui.FlutterView? view}) async {
    if (error case final error?) throw error;
    saved.add(recipe);
  }
}

typedef RenderCall = ({Recipe recipe, int width, int height});

final class Harness {
  Harness(this.services, this.directory, this.renders, this.photos);

  final AppServices services;
  final Directory directory;
  final List<RenderCall> renders;
  final ScriptedPhotoColors photos;
}

/// A 40 × 30 photo that is one flat color, for the color picker.
Future<ui.Image> makePhoto(WidgetTester tester) async {
  late ui.Image image;
  await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFF4FB3C1), ui.BlendMode.src);
    final picture = recorder.endRecording();
    image = await picture.toImage(40, 30);
    picture.dispose();
  });
  return image;
}

/// Phone-sized view: 390 × 844 logical pixels at 3x.
void usePhone(WidgetTester tester, {double textScale = 1}) {
  tester.view.physicalSize = const ui.Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

/// A view of [logical] size at 3x, with the given system text scale.
void useViewport(
  WidgetTester tester,
  ui.Size logical, {
  double textScale = 1,
  double pixelRatio = 3,
}) {
  tester.view.physicalSize = logical * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

/// Real stores in a temp directory, fake thumbnails and a scripted applier.
Future<Harness> openHarness(
  WidgetTester tester, {
  WallpaperApplier? applier,
  bool welcomeSeen = true,
  Iterable<Recipe> favorites = const [],
  Iterable<Recipe> featured = const [],
  AppSettings Function(AppSettings)? settings,
  String? initialSettingsJson,
  String? corruptFavorites,
  bool readOnly = false,
  ScriptedPhotoColors? photos,
  Future<ReviewService> Function(Directory)? openReview,
  ReviewService? review,
  RotationPngRenderer? rotationRenderer,
  bool showRotationSettings = false,
}) async {
  late Directory directory;
  late SettingsStore settingsStore;
  late FavoritesStore favoritesStore;
  late ui.Image base;
  await tester.runAsync(() async {
    await MallaRenderer.load();
    directory = await Directory.systemTemp.createTemp('pastelia-ui-');
    review ??= await openReview?.call(directory);
    if (corruptFavorites != null) {
      await File.fromUri(
        directory.uri.resolve('favorites.json'),
      ).writeAsString(corruptFavorites);
    }
    if (readOnly) {
      final error = StateError('read-only for the test');
      settingsStore = SettingsStore.unavailable(error);
      favoritesStore = FavoritesStore.unavailable(error);
    } else {
      if (initialSettingsJson != null) {
        await File.fromUri(directory.uri.resolve('settings.json'))
            .writeAsString(initialSettingsJson);
      }
      settingsStore = await SettingsStore.open(directory);
      if (initialSettingsJson == null || settings != null) {
        await settingsStore.update(
          (s) => (settings?.call(s) ?? s).copyWith(welcomeSeen: welcomeSeen),
        );
      }
      favoritesStore = await FavoritesStore.open(directory);
      for (final recipe in favorites) {
        await favoritesStore.add(recipe);
      }
    }
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFF6CBB7), ui.BlendMode.src);
    final picture = recorder.endRecording();
    base = await picture.toImage(4, 4);
    picture.dispose();
  });
  final renders = <RenderCall>[];
  final photoSource = photos ?? ScriptedPhotoColors();
  final catalog = Catalog(featured: featured);
  AppServices createServices() {
    final services = AppServices(
      catalog: catalog,
      thumbnails: ThumbnailService(
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) async {
          renders.add((recipe: recipe, width: width, height: height));
          return base.clone();
        },
      ),
      favorites: favoritesStore,
      settings: settingsStore,
      wallpaperApplier: applier ?? FakeWallpaperApplier(),
      review: review,
      photoColors: photoSource,
      showRotationSettings: showRotationSettings,
      rotation: rotationRenderer == null
          ? null
          : RotationController(
              catalog,
              settingsStore,
              favoritesStore,
              supportDirectory: () async => directory,
              createQueue: (files, catalog) =>
                  RotationQueue(files, catalog, rotationRenderer),
            ),
    );
    // Tests start with no lifecycle state, which the services read as hidden.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    return services;
  }

  // The rotation queue uses real timers and file streams between images.
  final services = rotationRenderer == null
      ? createServices()
      : (await tester.runAsync(() async => createServices()))!;
  addTearDown(() {
    services.dispose();
    base.dispose();
    try {
      directory.deleteSync(recursive: true);
    } on FileSystemException {
      // A last write can still hold the folder on Windows.
    }
  });
  return Harness(services, directory, renders, photoSource);
}

Future<void> pumpApp(WidgetTester tester, Harness harness) async {
  await tester.pumpWidget(PasteliaApp(services: harness.services));
  await tester.pumpAndSettle();
}

/// Lets a store write reach the disk, then delivers its result to the UI.
Future<void> settleIo(
  WidgetTester tester, {
  bool Function()? until,
  Duration animation = const Duration(milliseconds: 300),
}) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    if (until == null || until()) break;
  }
  await tester.pump(animation);
}

/// Runs [body] with a platform override and always restores it.
Future<void> withPlatform(
  TargetPlatform platform,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = platform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

/// The real app shell around one screen, with the same theme and l10n.
class TestApp extends StatelessWidget {
  const TestApp({super.key, required this.harness, required this.home});

  final Harness harness;
  final Widget home;

  @override
  Widget build(BuildContext context) => AppScope(
    services: harness.services,
    child: ListenableBuilder(
      listenable: harness.services.settings,
      builder: (context, _) => MaterialApp(
        localizationsDelegates: const [
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppL10n.supportedLocales,
        locale: switch (harness.services.settings.value.language) {
          AppLanguage.system => const Locale('en'),
          AppLanguage.es => const Locale('es'),
          AppLanguage.en => const Locale('en'),
        },
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: home,
      ),
    ),
  );
}
