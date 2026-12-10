import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../catalog/catalog.dart';
import '../catalog/color_family.dart';
import '../data/atomic_file.dart';
import '../data/favorites_store.dart';
import '../data/settings_store.dart';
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
  }) {
    _options = _readOptions();
    _settings.addListener(_settingsChanged);
    _favorites.addListener(_favoritesChanged);
  }

  final Catalog _catalog;
  final SettingsStore _settings;
  final FavoritesStore _favorites;
  final RotationQueue Function(Directory, Catalog) _createQueue;
  late _Options _options;
  RotationMode? _writtenMode;
  bool _foreground = false;
  int _revision = 0;
  Future<void> _pending = Future.value();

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
        (next.mode != RotationMode.never &&
            (next.source != previous.source ||
                (filtersChanged &&
                    (next.source == RotationSource.surprise ||
                        _favorites.value.isEmpty))))) {
      _schedule();
    }
  }

  void _favoritesChanged() {
    if (_foreground && _options.mode != RotationMode.never) _schedule();
  }

  void _schedule() {
    final revision = ++_revision;
    final options = _options;
    bool cancelled() => revision != _revision;
    _pending = _pending.then((_) async {
      if (cancelled()) return;
      try {
        final files = await getApplicationSupportDirectory();
        if (cancelled()) return;
        if (_writtenMode != options.mode) {
          final mode = File.fromUri(files.uri.resolve('rotation-mode'));
          await writeAtomically(mode, options.mode.name.codeUnits);
          _writtenMode = options.mode;
        }
        if (cancelled() || !_foreground || options.mode == RotationMode.never) {
          return;
        }
        final (width, height) = PngExporter.screenDimensions();
        if (width <= 0 || height <= 0) return;
        await _createQueue(files, _catalog).rebuild(
          source: options.source,
          favorites: _favorites.value
              .take(30)
              .map((favorite) => favorite.recipe)
              .toList(),
          style: options.style,
          family: options.family,
          width: width,
          height: height,
          cancelled: () => cancelled() || !_foreground,
        );
      } catch (error, stackTrace) {
        developer.log(
          'Could not refresh the wallpaper rotation queue.',
          error: error.runtimeType,
          stackTrace: stackTrace,
        );
      }
    });
  }

  void dispose() {
    _revision++;
    _settings.removeListener(_settingsChanged);
    _favorites.removeListener(_favoritesChanged);
  }
}
