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
  int count,
  String? style,
  ColorFamily? family,
  List<String> excluded,
});

typedef RotationProgress = ({int done, int total, bool isGenerating});

enum RegenerateKind { newBatch, renewVersions, nothingToRenew }

/// How a requested regeneration ended.
enum RegenerateResult {
  /// The new backgrounds are published.
  done,

  /// There was nothing to renew for the current source and favorites.
  nothingToRenew,

  /// Rendering or writing the queue failed. The request stays pending, so a
  /// later refresh retries it, but the person should be told now.
  failed,

  /// Still pending: the app went to the background or something else
  /// replaced the job. It continues by itself.
  deferred,
}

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
  bool _disablePending = false;
  bool _foreground = false;
  int _pauses = 0;
  int _revision = 0;
  Object? _regeneration;
  Object? _failedRegeneration;
  Object? _resize;
  Directory? _files;
  RotationQueue? _queue;
  Future<void> _synchronizing = Future.value();
  Future<void> _pending = Future.value();
  final _firstQueuePublished = ValueNotifier(false);
  final _variantExclusions = ValueNotifier<Set<String>>(const {});
  final _progress = ValueNotifier<RotationProgress>((
    done: 0,
    total: 0,
    isGenerating: false,
  ));

  /// Whether a queue with a usable first entry has been published on disk.
  ValueListenable<bool> get firstQueuePublished => _firstQueuePublished;

  /// PNGs rendered and needed for the current batch, including renders
  /// retained when the app returns to the foreground.
  ValueListenable<RotationProgress> get progress => _progress;

  /// The codes of removed favorites that must not come back as a version of
  /// another one. The summary and the queue read the same set, so they count
  /// the same backgrounds.
  ValueListenable<Set<String>> get favoriteVariantExclusions =>
      _variantExclusions;

  /// The backgrounds the rotation plays from [favorites], as the queue will
  /// publish them: the favorites plus the versions that fill out a short list,
  /// without the ones removed from the favorites.
  List<Recipe> favoriteRecipesFor(Iterable<Recipe> favorites) =>
      favoriteRotationRecipes(
        favorites,
        excludedVariants: _variantExclusions.value,
      );

  /// What [regenerate] will do for the current source and favorites.
  RegenerateKind get regenerateKind {
    final favorites = _favorites.value;
    if (_options.source == RotationSource.surprise || favorites.isEmpty) {
      return RegenerateKind.newBatch;
    }
    if (favorites.length >= 3) return RegenerateKind.nothingToRenew;
    final recipes = favorites.map((favorite) => favorite.recipe).toList();
    return favoriteRecipesFor(recipes).length > recipes.length
        ? RegenerateKind.renewVersions
        : RegenerateKind.nothingToRenew;
  }

  /// Refreshes Surprise or the versions that fill out a short Favorites queue.
  /// If rendering is deferred or interrupted, the request stays pending; the
  /// result says when it failed, so the screen can tell the person.
  Future<RegenerateResult> regenerate() async {
    if (regenerateKind == RegenerateKind.nothingToRenew) {
      return RegenerateResult.nothingToRenew;
    }
    final request = _regeneration = Object();
    _schedule();
    await _pending;
    if (identical(_failedRegeneration, request)) {
      _failedRegeneration = null;
      return RegenerateResult.failed;
    }
    return identical(_regeneration, request)
        ? RegenerateResult.deferred
        : RegenerateResult.done;
  }

  /// Completes once the manifest and the mode file reflect the settings and
  /// favorites of now, without waiting for any rendering.
  Future<void> get synchronization => _synchronizing;

  @visibleForTesting
  Future<void> get pending => _pending;

  static RotationQueue _createDefaultQueue(Directory files, Catalog catalog) =>
      RotationQueue(files, catalog, const PngExporter().renderPng);

  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (foreground) {
      _schedule();
    } else {
      _pauses++;
      _stopProgress();
    }
  }

  _Options _readOptions() {
    final settings = _settings.value;
    final gallery = settings.galleryPosition;
    final style = Catalog.styles.contains(gallery.style) ? gallery.style : null;
    return (
      mode: settings.rotationMode,
      source: settings.rotationSource,
      count: settings.rotationCount,
      style: style,
      family: gallery.family,
      // A fixed style has nothing to leave out.
      excluded: style == null ? settings.excludedStyles : const [],
    );
  }

  void _settingsChanged() {
    final next = _readOptions();
    final previous = _options;
    _options = next;
    if (next.mode == RotationMode.never && previous.mode != next.mode) {
      _disablePending = true;
    }
    final filtersChanged =
        next.style != previous.style ||
        next.family != previous.family ||
        !listEquals(next.excluded, previous.excluded);
    final drawsFromSurprise =
        next.source == RotationSource.surprise || _favorites.value.isEmpty;
    final countChanged = next.count != previous.count;
    if (drawsFromSurprise && countChanged) _resize = Object();
    if (next.mode != previous.mode ||
        next.source != previous.source ||
        (next.mode != RotationMode.never &&
            drawsFromSurprise &&
            (filtersChanged || countChanged))) {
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
        removedCode: code,
        cancelled: () => false,
      );
      _syncExclusions(queue);
      await publish();
    });
    _synchronizing = removal.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _stopProgress();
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
        final mode = File.fromUri(files.uri.resolve('rotation-mode'));
        final recent = Directory.fromUri(files.uri.resolve('rotation/recent/'));
        if (_disablePending ||
            (options.mode == RotationMode.never &&
                _writtenMode != options.mode)) {
          await writeAtomically(mode, RotationMode.never.name.codeUnits);
          await _removeRecentRecipes(recent);
          _writtenMode = RotationMode.never;
          _disablePending = false;
        }
        if (cancelled()) return null;
        final queue = _queue ??= _createQueue(files, _catalog);
        await queue.prune(
          source: options.source,
          favorites: favorites,
          cancelled: cancelled,
          preserveNonEmpty: _regeneration != null || _resize != null,
        );
        _syncExclusions(queue);
        if (cancelled()) return null;
        if (_writtenMode != options.mode) {
          await recent.create(recursive: true);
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
        _failedRegeneration = _regeneration;
        return null;
      }
    });
    _synchronizing = synchronized.then((_) {});
    _pending = _pending.then((_) async {
      final queue = await synchronized;
      if (queue == null || cancelled() || options.mode == RotationMode.never) {
        return;
      }
      try {
        final (width, height) = PngExporter.screenDimensions();
        if (width <= 0 || height <= 0) return;
        final regeneration = _regeneration;
        final resize = _resize;
        final pauses = _pauses;
        bool paused() => !_foreground || pauses != _pauses;
        await queue.rebuild(
          source: options.source,
          favorites: favorites,
          style: options.style,
          family: options.family,
          excluded: options.excluded,
          width: width,
          height: height,
          count: options.count,
          regeneration: regeneration,
          cancelled: cancelled,
          paused: paused,
          // A pause or a new count keeps the PNGs drawn so far: the next
          // batch starts with the same backgrounds and reuses them.
          retainInterruptedRenders: () => pauses != _pauses || _resize != null,
          onProgress: (done, total) {
            if (!cancelled() && !paused()) {
              _progress.value = (done: done, total: total, isGenerating: true);
            }
          },
          onPublished: () {
            if (identical(regeneration, _regeneration)) _regeneration = null;
            if (identical(resize, _resize)) _resize = null;
            if (!cancelled()) _firstQueuePublished.value = true;
          },
        );
      } catch (error, stackTrace) {
        _logRefreshError(error, stackTrace);
        _failedRegeneration = _regeneration;
      } finally {
        if (!cancelled()) _stopProgress();
      }
    });
    _stopProgress();
  }

  void _syncExclusions(RotationQueue queue) {
    final next = queue.excludedFavoriteVariants;
    final current = _variantExclusions.value;
    if (next.length != current.length || !next.containsAll(current)) {
      _variantExclusions.value = next;
    }
  }

  static Future<void> _removeRecentRecipes(Directory recent) async {
    if (!await recent.exists()) return;
    final detached = await recent.parent.createTemp('.recent-');
    try {
      // Move the entire directory so the service cannot publish a staged list
      // from this session after rotation is enabled again.
      await recent.rename(detached.uri.resolve('recent').toFilePath());
    } finally {
      await detached.delete(recursive: true);
    }
  }

  void _stopProgress() {
    final (:done, :total, :isGenerating) = _progress.value;
    if (isGenerating) {
      _progress.value = (done: done, total: total, isGenerating: false);
    }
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
    _variantExclusions.dispose();
    _progress.dispose();
  }
}
