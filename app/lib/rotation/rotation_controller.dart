import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../catalog/catalog.dart';
import '../catalog/color_family.dart';
import '../data/atomic_file.dart';
import '../data/favorites_store.dart';
import '../data/settings_store.dart';
import '../engine/recipe.dart';
import '../render/png_export.dart';
import 'rotation_queue.dart';

typedef _Options = ({
  RotationMode mode,
  RotationSource source,
  String? style,
  ColorFamily? family,
});

/// Keeps the Android service's mode and queue in sync with the app's stores.
final class RotationController {
  RotationController(
    this._catalog,
    this._settings,
    this._favorites, {
    this._createQueue = _createDefaultQueue,
    this._supportDirectory = getApplicationSupportDirectory,
  }) {
    _options = _readOptions();
    _settings.addListener(_settingsChanged);
    _favorites.addListener(_favoritesChanged);
    _favorites.publishRemoval = _publishFavoriteRemoval;
  }

  final Catalog _catalog;
  final SettingsStore _settings;
  final FavoritesStore _favorites;
  final RotationQueue Function(Directory, Catalog) _createQueue;
  final Future<Directory> Function() _supportDirectory;
  late _Options _options;
  RotationMode? _writtenMode;
  bool _foreground = false;
  int _revision = 0;
  Directory? _files;
  RotationQueue? _queue;
  Future<void> _synchronizing = Future.value();
  Future<void> _pending = Future.value();
  final _firstQueuePublished = ValueNotifier(false);

  /// Whether a queue with a usable first entry has been published on disk.
  ValueListenable<bool> get firstQueuePublished => _firstQueuePublished;

  @visibleForTesting
  Future<void> get pending => _pending;

  static RotationQueue _createDefaultQueue(Directory files, Catalog catalog) =>
      RotationQueue(files, catalog, const PngExporter().renderPng);

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _schedule();
    }
  }

  _Options _readOptions() {
    final settings = _settings.value;
    final gallery = settings.galleryPosition;
    return (
      mode: settings.rotationMode,
      source: settings.rotationSource,
      style: Catalog.styles.contains(gallery.style) ? gallery.style : null,
      family: gallery.family,
    );
  }

  void _settingsChanged() {
    final next = _readOptions();
    final previous = _options;
    _options = next;
    final filtersChanged =
        next.style != previous.style || next.family != previous.family;
    if (next.mode != previous.mode ||
        next.source != previous.source ||
        (next.mode != RotationMode.never &&
            filtersChanged &&
            (next.source == RotationSource.surprise ||
                _favorites.value.isEmpty))) {
      _schedule();
    }
  }

  void _favoritesChanged() {
    if (_options.source == RotationSource.favorites ||
        (_foreground && _options.mode != RotationMode.never)) {
      _schedule();
    }
  }

  Future<void> _publishFavoriteRemoval(
    String code,
    Iterable<Favorite> remaining,
    Future<void> Function() publish,
  ) {
    final source = _options.source;
    // Cancel stale rendering and hold synchronization until both files have
    // been published, so a settings or lifecycle event sees the new favorites.
    _revision++;
    final removal = _synchronizing.then((_) async {
      final files = _files ??= await _supportDirectory();
      final queue = _queue ??= _createQueue(files, _catalog);
      await queue.prune(
        source: source,
        favorites: remaining
            .take(30)
            .map((favorite) => favorite.recipe)
            .toList(),
        removedCode: source == RotationSource.favorites ? code : null,
        cancelled: () => false,
      );
      await publish();
    });
    _synchronizing = removal.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return removal;
  }

  void _schedule() {
    final revision = ++_revision;
    final options = _options;
    late final List<Recipe> favorites;
    bool cancelled() => revision != _revision;

    // Keep the manifest in sync even if a render is still unwinding or the
    // app has gone into the background. Only rendering waits for the old job.
    final synchronized = _synchronizing.then<RotationQueue?>((_) async {
      if (cancelled()) return null;
      favorites = _favorites.value
          .take(30)
          .map((favorite) => favorite.recipe)
          .toList();
      try {
        final files = _files ??= await _supportDirectory();
        if (cancelled()) return null;
        final queue = _queue ??= _createQueue(files, _catalog);
        await queue.prune(
          source: options.source,
          favorites: favorites,
          cancelled: cancelled,
        );
        if (cancelled()) return null;
        if (_writtenMode != options.mode) {
          final mode = File.fromUri(files.uri.resolve('rotation-mode'));
          final written = await writeAtomically(
            mode,
            options.mode.name.codeUnits,
            canPublish: () => !cancelled(),
          );
          if (written) _writtenMode = options.mode;
        }
        final ready = await queue.hasPublishedEntries();
        if (cancelled()) return null;
        _firstQueuePublished.value = ready;
        return queue;
      } catch (error, stackTrace) {
        _logRefreshError(error, stackTrace);
        return null;
      }
    });
    _synchronizing = synchronized.then((_) {});
    _pending = _pending.then((_) async {
      final queue = await synchronized;
      if (queue == null ||
          cancelled() ||
          !_foreground ||
          options.mode == RotationMode.never) {
        return;
      }
      try {
        final (width, height) = PngExporter.screenDimensions();
        if (width <= 0 || height <= 0) return;
        await queue.rebuild(
          source: options.source,
          favorites: favorites,
          style: options.style,
          family: options.family,
          width: width,
          height: height,
          cancelled: () => cancelled() || !_foreground,
          onPublished: () {
            if (!cancelled()) _firstQueuePublished.value = true;
          },
        );
      } catch (error, stackTrace) {
        _logRefreshError(error, stackTrace);
      }
    });
  }

  void _logRefreshError(Object error, StackTrace stackTrace) {
    developer.log(
      'Could not refresh the wallpaper rotation queue.',
      error: error.runtimeType,
      stackTrace: stackTrace,
    );
  }

  void dispose() {
    _revision++;
    _settings.removeListener(_settingsChanged);
    _favorites.removeListener(_favoritesChanged);
    if (_favorites.publishRemoval == _publishFavoriteRemoval) {
      _favorites.publishRemoval = null;
    }
    _firstQueuePublished.dispose();
  }
}
