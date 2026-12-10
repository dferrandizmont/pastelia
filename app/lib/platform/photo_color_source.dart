import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:path_provider/path_provider.dart';

import '../engine/oklab.dart';
import 'dominant_colors.dart' as dominant;

/// Whether [error] says the photo lives in iCloud and could not be fetched.
/// The iOS picker reports a failed load as `invalid_image` and puts the error
/// domain of the system in `details`: the cloud photo library or, with no
/// connection, the URL loading system. A photo that could not be decoded or
/// saved has no domain and stays a generic error.
bool isCloudPhotoError(Object error) =>
    error is PlatformException &&
    error.code == 'invalid_image' &&
    switch (error.details) {
      final String domain =>
        domain.startsWith('CloudPhotoLibrary') ||
            domain.startsWith('NSURLErrorDomain'),
      _ => false,
    };

abstract interface class PhotoColorSource {
  /// Discards any temporary selection left by a previous Android activity.
  Future<void> recoverLostSelection();

  /// Opens the system picker. Dispose the returned image when finished.
  Future<ui.Image?> pickPhoto();

  /// Samples a disc in the picked image. Coordinates span the displayed image
  /// from 0 to 1, and the radius is in decoded pixels.
  OkLch sampleColor(ui.Image image, double x, double y, {int radius = 6});

  /// The main colors of the picked image, the most frequent first and each
  /// clearly different from the others. At most [count].
  List<OkLch> dominantColors(ui.Image image, {int count = 8});
}

const _defaultSource = ImagePickerPhotoColorSource();

Future<ui.Image?> pickPhoto() => _defaultSource.pickPhoto();

OkLch sampleColor(ui.Image image, double x, double y, {int radius = 6}) =>
    _defaultSource.sampleColor(image, x, y, radius: radius);

final class ImagePickerPhotoColorSource implements PhotoColorSource {
  const ImagePickerPhotoColorSource();

  static const _maxSide = 1024;
  static final _pickerDirectory = RegExp(
    r'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/$',
    caseSensitive: false,
  );
  // Read back pixels once. Weak keys tie the byte data to each image handle,
  // so sampling can stay synchronous while the user moves the eyedropper.
  static final _pixels = Expando<ByteData>();
  // The main colors, found once off the UI thread when the photo is picked.
  static final _dominant = Expando<List<OkLch>>();
  static const _swatchesMax = 8;

  @override
  Future<void> recoverLostSelection() async {
    if (ImagePickerPlatform.instance is! ImagePickerAndroid) return;
    final response = await ImagePicker().retrieveLostData();
    for (final picked in response.files ?? [?response.file]) {
      await _deleteTemporaryFile(picked);
    }
    if (response.exception case final error?) throw error;
  }

  @override
  Future<ui.Image?> pickPhoto() async {
    final platform = ImagePickerPlatform.instance;
    final isAndroid = platform is ImagePickerAndroid;
    if (isAndroid) platform.useAndroidPhotoPicker = true;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (picked == null) return null;

    ui.Image? image;
    try {
      try {
        image = await _decode(picked.path);
      } finally {
        // On mobile the plugin returns an app-private temporary copy.
        if (isAndroid || Platform.isIOS) await _deleteTemporaryFile(picked);
      }
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (pixels == null) {
        throw StateError('The photo pixels could not be read.');
      }
      _pixels[image] = pixels;
      // Dart only, on plain bytes: it runs in another isolate, so reading a
      // big photo never stops the screen.
      final width = image.width;
      final height = image.height;
      _dominant[image] = await Isolate.run(
        () =>
            dominant.dominantColors(pixels, width, height, count: _swatchesMax),
      );
      return image;
    } catch (_) {
      image?.dispose();
      rethrow;
    }
  }

  static Future<void> _deleteTemporaryFile(XFile picked) async {
    final file = File(picked.path);
    try {
      await file.delete();
    } on PathNotFoundException {
      // The copy may have already been removed from the cache.
    } on FileSystemException catch (error, stackTrace) {
      developer.log(
        'Could not delete the temporary photo.',
        error: error.osError,
        stackTrace: stackTrace,
      );
    }

    final parent = file.parent.absolute;
    if (!_pickerDirectory.hasMatch(parent.uri.path)) return;
    try {
      final cache = await getApplicationCacheDirectory();
      if (parent.parent.uri.normalizePath() !=
          cache.absolute.uri.normalizePath()) {
        return;
      }
      final type = await FileSystemEntity.type(parent.path, followLinks: false);
      if (type == FileSystemEntityType.directory &&
          await parent.list(followLinks: false).isEmpty) {
        await parent.delete();
      }
    } on PathNotFoundException {
      // The directory may have already been removed from the cache.
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Could not delete the temporary photo directory.',
        error: error is FileSystemException ? error.osError : error.runtimeType,
        stackTrace: stackTrace,
      );
    }
  }

  static Future<ui.Image> _decode(String path) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final width = descriptor.width;
        final height = descriptor.height;
        final longest = width >= height ? width : height;
        final codec = await descriptor.instantiateCodec(
          targetWidth: longest > _maxSide
              ? (width * _maxSide / longest).round().clamp(1, _maxSide)
              : width,
          targetHeight: longest > _maxSide
              ? (height * _maxSide / longest).round().clamp(1, _maxSide)
              : height,
        );
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  @override
  List<OkLch> dominantColors(ui.Image image, {int count = 8}) {
    final colors = _dominant[image];
    if (colors == null) {
      throw ArgumentError('Use the image returned by pickPhoto.');
    }
    // The list is ordered and greedy: the first few are the answer for a
    // smaller count.
    return colors.take(count).toList();
  }

  @override
  OkLch sampleColor(ui.Image image, double x, double y, {int radius = 6}) {
    if (!(x >= 0 && x <= 1)) throw RangeError.range(x, 0, 1, 'x');
    if (!(y >= 0 && y <= 1)) throw RangeError.range(y, 0, 1, 'y');
    RangeError.checkNotNegative(radius, 'radius');
    final pixels = _pixels[image];
    if (pixels == null) {
      throw ArgumentError('Use the image returned by pickPhoto.');
    }

    final centerX = (x * (image.width - 1)).round();
    final centerY = (y * (image.height - 1)).round();
    final reach = radius.clamp(0, image.width + image.height);
    final left = (centerX - reach).clamp(0, image.width - 1);
    final right = (centerX + reach).clamp(0, image.width - 1);
    final top = (centerY - reach).clamp(0, image.height - 1);
    final bottom = (centerY + reach).clamp(0, image.height - 1);
    final radiusSquared = reach * reach;
    var lightness = 0.0;
    var a = 0.0;
    var b = 0.0;
    var count = 0;
    for (var row = top; row <= bottom; row++) {
      final dy = row - centerY;
      for (var column = left; column <= right; column++) {
        final dx = column - centerX;
        if (dx * dx + dy * dy > radiusSquared) continue;
        final offset = (row * image.width + column) * 4;
        if (pixels.getUint8(offset + 3) == 0) continue;
        final lab = OkLab.fromSrgb((
          r: pixels.getUint8(offset) / 255,
          g: pixels.getUint8(offset + 1) / 255,
          b: pixels.getUint8(offset + 2) / 255,
        ));
        lightness += lab.l;
        a += lab.a;
        b += lab.b;
        count++;
      }
    }
    if (count == 0) return const OkLch(0, 0, 0);
    final average = OkLab(lightness / count, a / count, b / count).toLch();
    return average.c < 1e-7 ? OkLch(average.l, 0, 0) : average;
  }
}
