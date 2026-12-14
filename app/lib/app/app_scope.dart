import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../catalog/catalog.dart';
import '../data/favorites_store.dart';
import '../data/review_store.dart';
import '../data/settings_store.dart';
import '../platform/photo_color_source.dart';
import '../platform/wallpaper_applier.dart';
import '../render/png_export.dart';
import '../render/style_renderer.dart';
import '../render/thumbnail_service.dart';
import '../review/review_service.dart';
import '../rotation/rotation_controller.dart';
import '../ui/config.dart';

final class AppServices {
  AppServices({
    required this.catalog,
    required this.thumbnails,
    required this.favorites,
    required this.settings,
    required this.wallpaperApplier,
    this.showRotationSettings = false,
    ReviewService? review,
    PhotoColorSource? photoColors,
    this.rotation,
  }) : photoColors = photoColors ?? const ImagePickerPhotoColorSource(),
       review = review ?? ReviewService.disabled() {
    _lifecycle = AppLifecycleListener(onStateChange: _onStateChange);
    _onStateChange(WidgetsBinding.instance.lifecycleState);
  }

  final Catalog catalog;
  final ThumbnailService thumbnails;
  final FavoritesStore favorites;
  final SettingsStore settings;
  final WallpaperApplier wallpaperApplier;
  final bool showRotationSettings;
  final RotationController? rotation;

  /// Asks the store for a review, when the person has used Pastelia enough
  /// and a wallpaper was just applied or saved.
  final ReviewService review;

  /// Where «Desde una foto» gets its photo and its colors. The screens never
  /// call a picker plugin themselves.
  final PhotoColorSource photoColors;
  bool get supportsSystemWallpaperColors => Platform.isAndroid;
  late final Listenable _changes = Listenable.merge([
    favorites,
    settings,
    rotation?.firstQueuePublished,
    rotation?.favoriteVariantExclusions,
  ]);
  late final AppLifecycleListener _lifecycle;

  static Future<AppServices> load({
    WallpaperApplier? wallpaperApplier,
    PhotoColorSource? photoColors,
    bool rotationEnabled = kRotationEnabled,
    TargetPlatform? platform,
  }) async {
    WidgetsFlutterBinding.ensureInitialized();
    unawaited(_recoverLostPhotoSelection());
    final catalog = Catalog.fromFeaturedJson(
      await rootBundle.loadString('assets/featured.json'),
    );
    Directory? documents;
    Object? documentsError;
    try {
      documents = await getApplicationDocumentsDirectory();
    } on Exception catch (error) {
      documentsError = error;
    }
    final settings = documents == null
        ? SettingsStore.unavailable(documentsError!)
        : await SettingsStore.open(documents);
    final favorites = documents == null
        ? FavoritesStore.unavailable(documentsError!)
        : await FavoritesStore.open(documents);
    final reviewStore = documents == null
        ? ReviewStore.unavailable(documentsError!)
        : await ReviewStore.open(documents);
    final review = ReviewService(
      store: reviewStore,
      platform: const PluginStoreReviewPlatform(),
      enabled: !reviewStore.isReadOnly,
      // During the welcome nobody is asked for anything.
      inWelcome: () => !settings.value.welcomeSeen,
    );
    // An import of a backup means the person is checking their data: no
    // review is asked in this session, even if the backup added nothing.
    favorites.onImported = review.quietAfterImport;
    final applier = wallpaperApplier ?? await _platformApplier(settings);
    final thumbnails = ThumbnailService();
    await thumbnails.ready;
    final isAndroid = platform == null
        ? Platform.isAndroid
        : platform == TargetPlatform.android;
    return AppServices(
      catalog: catalog,
      thumbnails: thumbnails,
      favorites: favorites,
      settings: settings,
      wallpaperApplier: applier,
      review: review,
      photoColors: photoColors,
      showRotationSettings: isAndroid && rotationEnabled,
      rotation: isAndroid && (kDebugMode || rotationEnabled)
          ? RotationController(catalog, settings, favorites)
          : null,
    );
  }

  static Future<void> _recoverLostPhotoSelection() async {
    try {
      await const ImagePickerPhotoColorSource().recoverLostSelection();
    } catch (error, stackTrace) {
      developer.log(
        'Could not recover the previous photo selection.',
        error: error is PlatformException ? error.code : error.runtimeType,
        stackTrace: stackTrace,
      );
    }
  }

  static Future<WallpaperApplier> _platformApplier(
    SettingsStore settings,
  ) async {
    await StyleRenderer.load('malla');
    const exporter = PngExporter();
    if (Platform.isAndroid) {
      return AndroidWallpaperApplier(
        exporter.withScreenPng,
        onApplied: settings.recordApplied,
      );
    }
    if (Platform.isIOS) return IosWallpaperApplier(exporter.withScreenPng);
    throw UnsupportedError('Wallpaper application requires Android or iOS');
  }

  void _onStateChange(AppLifecycleState? state) {
    final resumed = state == AppLifecycleState.resumed;
    final foreground = resumed || state == AppLifecycleState.inactive;
    thumbnails.setForeground(foreground);
    rotation?.setForeground(resumed);
    review.inForeground = resumed;
    if (resumed) {
      // A day the app was opened: the review policy counts them.
      unawaited(review.recordOpen());
    }
  }

  /// Called by the owner after removing the scope from the widget tree.
  void dispose() {
    _lifecycle.dispose();
    rotation?.dispose();
    thumbnails.dispose();
    favorites.dispose();
    settings.dispose();
    review.dispose();
  }
}

/// Exposes the services and rebuilds dependents when local data changes.
final class AppScope extends InheritedNotifier<Listenable> {
  AppScope({required this.services, required super.child, super.key})
    : super(notifier: services._changes);

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    if (scope == null) throw StateError('No AppScope found in this context');
    return scope.services;
  }
}
