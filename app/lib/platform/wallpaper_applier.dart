import 'dart:io';
import 'dart:ui' show FlutterView;

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

import '../engine/recipe.dart';
import 'wallpaper_target.dart';

export 'wallpaper_target.dart';

enum WallpaperOutcome { applied, appliedButNotRecorded, saved }

enum RotationWallpaperState {
  none,
  home,
  lock,
  both,
  unknown;

  bool get isApplied => switch (this) {
    home || lock || both => true,
    none || unknown => false,
  };
}

enum WallpaperError {
  invalidArguments,
  unsupported,
  denied,
  io,
  unavailable,
  unknown,
}

final class WallpaperException implements Exception {
  const WallpaperException(this.code, [this.cause]);

  final WallpaperError code;
  final Object? cause;

  @override
  String toString() => 'WallpaperException(${code.name}, $cause)';
}

typedef WithScreenPng = Future<void> Function(
  Recipe recipe,
  Future<void> Function(String path) use, {
  FlutterView? view,
});

abstract interface class WallpaperApplier {
  bool get supportsDirectApply;

  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    FlutterView? view,
  });

  Future<void> save(Recipe recipe, {FlutterView? view});
}

abstract class _PngWallpaperApplier implements WallpaperApplier {
  const _PngWallpaperApplier(this._withScreenPng);

  final WithScreenPng _withScreenPng;

  Future<void> _export(
    Recipe recipe,
    Future<void> Function(String) use, {
    FlutterView? view,
  }) async {
    try {
      await _withScreenPng(recipe, use, view: view);
    } on PlatformException catch (error) {
      final code = switch (error.code) {
        'INVALID_ARGUMENTS' => WallpaperError.invalidArguments,
        'UNSUPPORTED' => WallpaperError.unsupported,
        'DENIED' => WallpaperError.denied,
        'IO' => WallpaperError.io,
        _ => WallpaperError.unknown,
      };
      throw WallpaperException(code, error);
    } on MissingPluginException catch (error) {
      throw WallpaperException(WallpaperError.unavailable, error);
    } on FileSystemException catch (error) {
      throw WallpaperException(WallpaperError.io, error);
    } on GalException catch (error) {
      final code = switch (error.type) {
        GalExceptionType.accessDenied => WallpaperError.denied,
        GalExceptionType.notEnoughSpace => WallpaperError.io,
        GalExceptionType.notSupportedFormat => WallpaperError.unsupported,
        GalExceptionType.unexpected => WallpaperError.unknown,
      };
      throw WallpaperException(code, error);
    }
  }

  /// Puts the exported PNG in the gallery of the phone.
  Future<void> _putInGallery(String path);

  @override
  Future<void> save(Recipe recipe, {FlutterView? view}) =>
      _export(recipe, _putInGallery, view: view);
}

const _wallpaperChannel = MethodChannel('es.pastelia.app/wallpaper');

typedef RecentRotationRecipe = ({Recipe recipe, String? pngPath});

/// Up to six confirmed rotation backgrounds, newest first. A PNG path may
/// disappear when the native queue is refreshed.
Future<List<RecentRotationRecipe>> recentRotationRecipes({
  MethodChannel channel = _wallpaperChannel,
}) async {
  try {
    final response = await channel.invokeMethod<Object>(
      'recentRotationRecipes',
    );
    if (response is! List<Object?>) return const [];
    final recipes = <RecentRotationRecipe>[];
    for (final item in response) {
      if (item is! Map<Object?, Object?>) continue;
      if (item['recipe'] case final String code) {
        try {
          final recipe = Recipe.fromCode(code);
          final path = item['pngPath'];
          recipes.add((
            recipe: recipe,
            pngPath: path is String && path.isNotEmpty ? path : null,
          ));
        } on FormatException {
          // Ignore unsupported and damaged codes without losing other entries.
        } on ArgumentError {
          // Some malformed recipe parameters are validated by the constructor.
        }
      }
    }
    return recipes;
  } on PlatformException {
    return const [];
  } on MissingPluginException {
    return const [];
  }
}

/// Opens Android's live wallpaper picker for Pastelia's rotation service,
/// falling back to the generic live wallpaper chooser. Returns `false` when
/// the service is absent (such as in release builds) or no picker is available.
Future<bool> openLiveWallpaperPicker({
  MethodChannel channel = _wallpaperChannel,
}) async {
  try {
    return await channel.invokeMethod<bool>('openLiveWallpaperPicker') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Where Android confirms Pastelia's animated wallpaper is applied.
/// Before API 34 Android only reports the home wallpaper.
Future<RotationWallpaperState> getRotationWallpaperState({
  MethodChannel channel = _wallpaperChannel,
}) async {
  try {
    final state = await channel.invokeMethod<Object>(
      'isRotationWallpaperActive',
    );
    return switch (state) {
      'none' => RotationWallpaperState.none,
      'home' => RotationWallpaperState.home,
      'lock' => RotationWallpaperState.lock,
      'both' => RotationWallpaperState.both,
      _ => RotationWallpaperState.unknown,
    };
  } on PlatformException {
    return RotationWallpaperState.unknown;
  } on MissingPluginException {
    return RotationWallpaperState.unknown;
  }
}

final class AndroidWallpaperApplier extends _PngWallpaperApplier {
  const AndroidWallpaperApplier(
    super.withScreenPng, {
    this._channel = _wallpaperChannel,
    this.onApplied,
  });

  final MethodChannel _channel;
  final Future<void> Function(Recipe recipe, WallpaperTarget target)? onApplied;

  /// The album («Pictures/Pastelia/») of the saved images.
  static const album = 'Pastelia';

  @override
  bool get supportsDirectApply => true;

  /// Saved through MediaStore by the native side (minSdk is 29): it needs no
  /// permission, which `Gal` asks for on Android 10 as soon as an album is
  /// named.
  @override
  Future<void> _putInGallery(String path) async {
    final success = await _channel.invokeMethod<bool>('saveImage', {
      'path': path,
      'album': album,
    });
    if (success != true) throw const WallpaperException(WallpaperError.unknown);
  }

  @override
  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    FlutterView? view,
  }) async {
    var outcome = WallpaperOutcome.applied;
    await _export(recipe, (path) async {
      final success = await _channel.invokeMethod<bool>('setWallpaper', {
        'path': path,
        'target': target.name,
      });
      if (success != true) {
        throw const WallpaperException(WallpaperError.unknown);
      }
      try {
        await onApplied?.call(recipe, target);
      } on Exception {
        outcome = WallpaperOutcome.appliedButNotRecorded;
      } on StateError {
        outcome = WallpaperOutcome.appliedButNotRecorded;
      }
    }, view: view);
    return outcome;
  }
}

final class IosWallpaperApplier extends _PngWallpaperApplier {
  const IosWallpaperApplier(super.withScreenPng);

  // No album on iOS: naming one needs full access to the photo library.
  @override
  Future<void> _putInGallery(String path) => Gal.putImage(path);

  @override
  bool get supportsDirectApply => false;

  @override
  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    FlutterView? view,
  }) async {
    await save(recipe, view: view);
    return WallpaperOutcome.saved;
  }
}
