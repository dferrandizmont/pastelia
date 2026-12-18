import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../engine/malla.dart';
import '../engine/recipe.dart';
import '../engine/rng.dart';
import '../engine/styles/malla.dart';
import '../engine/styles/style_generator.dart';
import '../engine/styles/styles.dart';

final class StyleRenderer {
  StyleRenderer._(this._generator, this._program, this._noise);

  static final _loaded = <(String, int), Future<StyleRenderer>>{};
  static final _ready = <(String, int), StyleRenderer>{};
  static Future<ui.Image>? _sharedNoise;

  @visibleForTesting
  static Future<ui.Image> Function() debugCreateNoise = _makeNoise;

  /// The renderer of [id] if it has finished loading, without waiting. The UI
  /// uses it to switch style on the very next frame.
  static StyleRenderer? peek(String id, {int? engineVersion}) {
    final style = styleFor(id, engineVersion: engineVersion);
    return style == null || !style.available
        ? null
        : _ready[(id, style.engineVersion)];
  }

  static Future<StyleRenderer> load(
    String id, {
    int? engineVersion,
    bool allowUnavailable = false,
  }) async {
    final style = styleFor(id, engineVersion: engineVersion);
    if (style == null) throw ArgumentError.value((id, engineVersion), 'style');
    if (!style.available && !allowUnavailable) {
      throw UnimplementedError('Estilo pendiente: $id');
    }

    final key = (id, style.engineVersion);
    return _loaded.putIfAbsent(key, () async {
      try {
        final generator = style.generator;
        final program = await ui.FragmentProgram.fromAsset(
          generator.shaderAsset,
        );
        final noise = await (_sharedNoise ??=
            Future<ui.Image>.sync(debugCreateNoise)
                .onError<Object>((error, stackTrace) {
                  _sharedNoise = null;
                  Error.throwWithStackTrace(error, stackTrace);
                }));
        return _ready[key] = StyleRenderer._(generator, program, noise);
      } catch (_) {
        _loaded.remove(key);
        rethrow;
      }
    });
  }

  final StyleGenerator _generator;
  final ui.FragmentProgram _program;
  final ui.Image _noise;

  /// Draws at the local origin, with shader coordinates in physical pixels.
  void draw(
    ui.Canvas canvas,
    ui.Size size,
    Recipe recipe, {
    required double pixelRatio,
  }) => _draw(
    canvas,
    size,
    (physicalSize) => _uniformsFor(recipe, physicalSize),
    pixelRatio: pixelRatio,
  );

  Future<ui.Image> renderImage(Recipe recipe, int width, int height) =>
      _renderImage(width, height, (size) => _uniformsFor(recipe, size));

  List<double> _uniformsFor(Recipe recipe, Size size) {
    if (recipe.style != _generator.id ||
        recipe.engineVersion != _generator.engineVersion) {
      throw ArgumentError('Recipe style and version must match the renderer');
    }
    return _generator.uniformsFor(recipe, size);
  }

  void _draw(
    ui.Canvas canvas,
    ui.Size size,
    List<double> Function(Size) uniformsFor, {
    required double pixelRatio,
  }) {
    if (size.isEmpty) return;
    final physicalSize = size * pixelRatio;
    final uniforms = uniformsFor((
      width: physicalSize.width,
      height: physicalSize.height,
    ));
    final shader = _program.fragmentShader();
    try {
      for (var i = 0; i < uniforms.length; i++) {
        shader.setFloat(i, uniforms[i]);
      }
      shader.setImageSampler(0, _noise, filterQuality: ui.FilterQuality.none);

      canvas.save();
      try {
        canvas.scale(1 / pixelRatio);
        canvas.drawRect(
          ui.Offset.zero & physicalSize,
          ui.Paint()..shader = shader,
        );
      } finally {
        canvas.restore();
      }
    } finally {
      shader.dispose();
    }
  }

  Future<ui.Image> _renderImage(
    int width,
    int height,
    List<double> Function(Size) uniformsFor,
  ) async {
    final recorder = ui.PictureRecorder();
    final size = ui.Size(width.toDouble(), height.toDouble());
    final canvas = ui.Canvas(recorder, ui.Offset.zero & size);
    ui.Picture? picture;
    try {
      _draw(canvas, size, uniformsFor, pixelRatio: 1);
      picture = recorder.endRecording();
      return await picture.toImage(width, height);
    } finally {
      (picture ?? recorder.endRecording()).dispose();
    }
  }

  static Future<ui.Image> _makeNoise() async {
    const side = 256;
    final random = Rng(0x4D414C4C);
    final pixels = Uint8List(side * side * 4);
    for (var i = 0; i < pixels.length; i += 4) {
      final gray = random.nextUint32() >>> 24;
      pixels[i] = pixels[i + 1] = pixels[i + 2] = gray;
      pixels[i + 3] = 255;
    }

    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    try {
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: side,
        height: side,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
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
}

/// Keeps the existing Malla painter's precomputed parameters.
final class MallaRenderer {
  MallaRenderer._(this._renderer);

  static MallaRenderer? _loaded;

  static Future<MallaRenderer> load() async {
    final renderer = await StyleRenderer.load('malla', engineVersion: 1);
    return _loaded ??= MallaRenderer._(renderer);
  }

  final StyleRenderer _renderer;

  void draw(
    ui.Canvas canvas,
    ui.Size size,
    MallaParams params, {
    required double pixelRatio,
  }) => _renderer._draw(
    canvas,
    size,
    (size) => const MallaGenerator().uniformsAtSize(params, size),
    pixelRatio: pixelRatio,
  );

  Future<ui.Image> renderImage(MallaParams params, int width, int height) =>
      _renderer._renderImage(
        width,
        height,
        (size) => const MallaGenerator().uniformsAtSize(params, size),
      );
}
