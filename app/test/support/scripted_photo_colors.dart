import 'dart:async';
import 'dart:ui' as ui;

import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/platform/photo_color_source.dart';

/// A photo source for the UI tests that records what it is asked: hands out [image] once and reads one fixed color.
final class ScriptedPhotoColors implements PhotoColorSource {
  ScriptedPhotoColors({
    this.image,
    this.color,
    this.error,
    this.dominant = const [],
    this.sampler,
  });

  /// What [pickPhoto] returns; null means the user cancelled.
  ui.Image? image;
  OkLch? color;
  Object? error;

  /// What [dominantColors] answers.
  List<OkLch> dominant;

  /// When set, [sampleColor] answers with it instead of the fixed [color]: a
  /// different color for each place of the photo.
  OkLch Function(double x, double y)? sampler;
  var picks = 0;

  /// When set, the picker waits for it, like a photo that is slow to load.
  Completer<void>? gate;
  final samples = <({double x, double y})>[];

  @override
  Future<void> recoverLostSelection() async {}

  @override
  Future<ui.Image?> pickPhoto() async {
    picks++;
    await gate?.future;
    if (error case final error?) throw error;
    final next = image;
    image = null;
    return next;
  }

  @override
  List<OkLch> dominantColors(ui.Image image, {int count = 8}) =>
      dominant.take(count).toList();

  @override
  OkLch sampleColor(ui.Image image, double x, double y, {int radius = 6}) {
    samples.add((x: x, y: y));
    if (sampler case final sampler?) return sampler(x, y);
    return color ?? fromRgb(79, 179, 193);
  }
}
