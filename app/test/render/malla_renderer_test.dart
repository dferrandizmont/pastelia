import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/malla.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/malla_renderer.dart';
import 'package:pastelia/render/png_export.dart';
import 'package:pastelia/render/style_renderer.dart' show StyleRenderer;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('host shader renders an opaque and repeatable field', () async {
    final renderer = await MallaRenderer.load();
    final recipe = Recipe(seed: 1234);
    Future<Uint8List> render({bool measurePng = false}) async {
      final stopwatch = Stopwatch()..start();
      final image = await renderer.renderImage(fromRecipe(recipe), 1080, 2400);
      try {
        if (measurePng) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          debugPrint(
            'Host 1080 × 2400 render + PNG: '
            '${stopwatch.elapsedMilliseconds} ms, ${png?.lengthInBytes} bytes',
          );
          expect(png, isNotNull);
        }
        return await readRgba(image);
      } finally {
        image.dispose();
      }
    }

    final first = await render(measurePng: true);
    final second = await render();
    expect(first, hasLength(1080 * 2400 * 4));
    expect(listEquals(first, second), isTrue);
    final samples = {
      for (var y = 0; y < 2400; y += 180)
        for (var x = 0; x < 1080; x += 100) ...[
          first[(y * 1080 + x) * 4] ~/ 8,
          first[(y * 1080 + x) * 4 + 1] ~/ 8,
        ],
    };
    expect(samples.length, greaterThan(8));
    expect(first[3], 255);
    expect(first.last, 255);
    debugPrint('Host seed 1234 SHA-256 RGBA: ${sha256.convert(first)}');
  });

  test('generic rendering matches the Malla compatibility painter', () async {
    final recipe = Recipe(seed: 42, style: 'malla');
    final renderer = await StyleRenderer.load(recipe.style);
    expect(
      await StyleRenderer.load(recipe.style, engineVersion: 1),
      same(renderer),
    );
    final legacy = await MallaRenderer.load();
    final first = await renderer.renderImage(recipe, 100, 200);
    addTearDown(first.dispose);
    final second = await legacy.renderImage(fromRecipe(recipe), 100, 200);
    addTearDown(second.dispose);
    expect(await readRgba(first), await readRgba(second));
  });

  test('Malla matches reference pixels rendered by 5832381', () async {
    // Sample past the 256 px noise period and use full grain to expose changes
    // to the sampler. Values are packed RGBA, sampled on the Windows host.
    const reference = [
      [0xf7b7bbff, 0xf7b3bfff, 0xfcb1c9ff, 0xfdbad6ff, 0xfac8e3ff, 0xf8d1ebff],
      [0xf0b9b9ff, 0xf3bcc0ff, 0xfcbfc9ff, 0xfbbdceff, 0xf6c1d6ff, 0xf3c8e0ff],
      [0xf1c0bfff, 0xf0c1c3ff, 0xf0bfc5ff, 0xf5c2cdff, 0xf3c6d7ff, 0xf2cadfff],
      [0xeebfc1ff, 0xf4c5c9ff, 0xf3c7ceff, 0xf2c7d4ff, 0xf5cedfff, 0xefcadeff],
      [0xf4c1c5ff, 0xf3bfc4ff, 0xf3c5caff, 0xeec6d0ff, 0xf0cad8ff, 0xf3ced7ff],
      [0xfdc4c9ff, 0xffc9cdff, 0xfecdcfff, 0xfdd5d5ff, 0xffdbdbff, 0xfcd8d6ff],
    ];
    const width = 280;
    final recipe = Recipe(seed: 42, grain: 1, engineVersion: 1);
    final renderer = await StyleRenderer.load(
      recipe.style,
      engineVersion: recipe.engineVersion,
    );
    final image = await renderer.renderImage(recipe, width, 370);
    addTearDown(image.dispose);
    final pixels = await readRgba(image);
    for (var row = 0; row < reference.length; row++) {
      final y = 5 + row * 67;
      for (var column = 0; column < reference[row].length; column++) {
        final x = 4 + column * 53;
        final offset = (y * width + x) * 4;
        for (var channel = 0; channel < 4; channel++) {
          final expected =
              (reference[row][column] >>> (24 - 8 * channel)) & 255;
          expect(
            (pixels[offset + channel] - expected).abs(),
            lessThanOrEqualTo(2),
            reason: 'SPEC §6: pixel ($x, $y), RGBA channel $channel',
          );
        }
      }
    }
  });

  test('grain zero still dithers at a period of 256 physical pixels', () async {
    final renderer = await MallaRenderer.load();
    final recipe = Recipe(
      seed: 1,
      grain: 0,
      paletteOverride: const [OkLch(0.85, 0, 0)],
    );
    final image = await renderer.renderImage(fromRecipe(recipe), 520, 520);
    try {
      final pixels = await readRgba(image);
      int redAt(int x, int y) => pixels[(y * 520 + x) * 4];
      final levels = <int>{};
      for (var y = 0; y < 256; y += 7) {
        for (var x = 0; x < 256; x += 7) {
          final level = redAt(x, y);
          levels.add(level);
          expect(redAt(x + 256, y), level);
          expect(redAt(x, y + 256), level);
        }
      }
      expect(levels.length, inInclusiveRange(2, 3));
    } finally {
      image.dispose();
    }
  });
}
