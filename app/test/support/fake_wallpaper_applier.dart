import 'dart:ui' show FlutterView;

import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';

final class FakeWallpaperApplier implements WallpaperApplier {
  FakeWallpaperApplier({this.supportsDirectApply = true});

  @override
  final bool supportsDirectApply;
  final applied = <({Recipe recipe, WallpaperTarget target})>[];
  final saved = <Recipe>[];

  @override
  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    FlutterView? view,
  }) async {
    if (!supportsDirectApply) {
      await save(recipe, view: view);
      return WallpaperOutcome.saved;
    }
    applied.add((recipe: recipe, target: target));
    return WallpaperOutcome.applied;
  }

  @override
  Future<void> save(Recipe recipe, {FlutterView? view}) async =>
      saved.add(recipe);
}
