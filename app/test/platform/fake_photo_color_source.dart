import 'dart:ui' as ui;

import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/platform/photo_color_source.dart';

final class FakePhotoColorSource implements PhotoColorSource {
  const FakePhotoColorSource({
    this.photo,
    this.color = const OkLch(0.86, 0.06, 330),
    this.dominant = const [],
  });

  final ui.Image? photo;
  final OkLch color;
  final List<OkLch> dominant;

  @override
  Future<void> recoverLostSelection() async {}

  @override
  Future<ui.Image?> pickPhoto() async => photo?.clone();

  @override
  List<OkLch> dominantColors(ui.Image image, {int count = 8}) =>
      dominant.take(count).toList();

  @override
  OkLch sampleColor(ui.Image image, double x, double y, {int radius = 6}) =>
      color;
}
