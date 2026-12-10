import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../engine/recipe.dart';
import 'style_renderer.dart';

final class PngExporter {
  const PngExporter();

  static (int width, int height) screenDimensions([ui.FlutterView? view]) {
    final dispatcher = ui.PlatformDispatcher.instance;
    view ??= dispatcher.implicitView ?? dispatcher.views.first;
    final screen = view.display.size;
    final size = screen.isEmpty ? view.physicalSize : screen;
    final portrait = size.width <= size.height;
    return (
      (portrait ? size.width : size.height).round(),
      (portrait ? size.height : size.width).round(),
    );
  }

  /// Provides a unique temporary PNG while the platform consumes it.
  Future<void> withScreenPng(
    Recipe recipe,
    Future<void> Function(String path) use, {
    ui.FlutterView? view,
  }) async {
    final (width, height) = screenDimensions(view);
    final cache = await getApplicationCacheDirectory();
    final directory = await cache.createTemp('wallpaper-');
    final file = File.fromUri(
      directory.uri.resolve(PngExporter.screenPngName(recipe)),
    );
    try {
      final result = await _renderPng(recipe, width, height);
      await file.writeAsBytes(result.png, flush: true);
      await use(file.path);
    } finally {
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        // A temporary cache file can be reclaimed by the system.
      }
    }
  }

  /// Renders a PNG at the resolution captured for a background export batch.
  Future<Uint8List> renderPng(Recipe recipe, int width, int height) async =>
      (await _renderPng(recipe, width, height)).png;

  /// Exports a contact sheet of wallpaper recipes for visual review.
  Future<String> exportContactSheet(
    List<Recipe> recipes, {
    required void Function(int completed) onProgress,
  }) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = await Directory.fromUri(documents.uri.resolve('contact/'))
        .create(recursive: true);
    const width = 1080;
    const height = 2400;
    final entries = <Map<String, Object>>[];
    for (final recipe in recipes) {
      final code = recipe.toCode();
      final filename = _pngName(code, recipe.seed);
      final result = await _renderPng(recipe, width, height, hashRgba: true);
      await File.fromUri(directory.uri.resolve(filename))
          .writeAsBytes(result.png, flush: true);
      entries.add({
        'code': code,
        'filename': filename,
        'sha256': result.rgbaSha256!,
        'ms': result.milliseconds,
      });
      onProgress(entries.length);
    }
    final index = File.fromUri(directory.uri.resolve('index.json'));
    await index.writeAsString(
      const JsonEncoder.withIndent('  ')
          .convert({'width': width, 'height': height, 'recipes': entries}),
      flush: true,
    );
    return index.path;
  }

  Future<({Uint8List png, double milliseconds, String? rgbaSha256})> _renderPng(
    Recipe recipe,
    int width,
    int height, {
    bool hashRgba = false,
  }) async {
    final stopwatch = Stopwatch()..start();
    final renderer = await StyleRenderer.load(
      recipe.style,
      engineVersion: recipe.engineVersion,
    );
    final image = await renderer.renderImage(recipe, width, height);
    try {
      final png = await encodePng(image);
      stopwatch.stop();
      return (
        png: png,
        milliseconds: stopwatch.elapsedMicroseconds / 1000,
        rgbaSha256: hashRgba
            ? sha256.convert(await readRgba(image)).toString()
            : null,
      );
    } finally {
      image.dispose();
    }
  }

  /// A compact, deterministic file name for the complete recipe.
  static String screenPngName(Recipe recipe) {
    final digest = sha256.convert(utf8.encode(recipe.toCode())).toString();
    return 'pastelia-${recipe.style.toLowerCase()}-${recipe.seed}-${digest.substring(0, 8)}.png';
  }

  static String _pngName(String code, int seed) {
    if (code.length <= 240) return '$code.png';
    final prefix = code.substring(0, code.indexOf('-'));
    final digest = sha256.convert(ascii.encode(code));
    return '$prefix-${seed.toRadixString(16)}-$digest.png';
  }
}

Future<Uint8List> encodePng(ui.Image image) async {
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  if (png == null) throw StateError('No se pudo codificar el PNG');
  return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
}

Future<Uint8List> readRgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) throw StateError('No se pudieron leer los píxeles RGBA');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
