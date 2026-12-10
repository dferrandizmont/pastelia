import 'dart:typed_data';

import '../engine/oklab.dart';

/// sRGB to linear light for each byte value, computed once: the loop below
/// reads three channels per pixel and the same 256 answers repeat.
final _linear = Float64List.fromList([
  for (var i = 0; i < 256; i++) srgbToLinear(i / 255),
]);

/// The main colors of a picture, for the swatches that stand in for the
/// dropper: the most frequent ones, each clearly different from the rest.
///
/// [rgba] is straight RGBA, four bytes per pixel, [width] x [height]. The
/// result depends only on the pixels: no randomness and no iteration order of
/// hash maps. It has at most [count] colors, the most frequent first, and an
/// empty list when the picture is fully transparent. It is plain Dart on
/// bytes, so it can run in another isolate.
List<OkLch> dominantColors(
  ByteData rgba,
  int width,
  int height, {
  int count = 8,
  double minDistance = 0.07,
}) {
  if (count <= 0 || width <= 0 || height <= 0) return const [];
  // About twenty thousand pixels are enough to find the main colors.
  final pixels = width * height;
  var step = 1;
  while (pixels ~/ (step * step) > 20000) {
    step++;
  }

  // Buckets of the OkLab space: lightness in 12 steps, a and b in steps of
  // 0.05. Each keeps its pixel count and the sum of its colors.
  final buckets = <int, _Bucket>{};
  for (var y = 0; y < height; y += step) {
    for (var x = 0; x < width; x += step) {
      final offset = (y * width + x) * 4;
      if (rgba.getUint8(offset + 3) < 128) continue;
      final lab = OkLab.fromLinearSrgb((
        r: _linear[rgba.getUint8(offset)],
        g: _linear[rgba.getUint8(offset + 1)],
        b: _linear[rgba.getUint8(offset + 2)],
      ));
      final key =
          ((lab.l * 12).floor().clamp(0, 11) * 64 +
                  ((lab.a + 0.4) / 0.05).floor().clamp(0, 31)) *
              64 +
          ((lab.b + 0.4) / 0.05).floor().clamp(0, 31);
      (buckets[key] ??= _Bucket()).add(lab);
    }
  }

  // Most frequent first; the key breaks ties so the order never varies.
  final ordered = buckets.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.count.compareTo(a.value.count);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });

  final chosen = <OkLab>[];
  final limit = minDistance * minDistance;
  for (final entry in ordered) {
    final lab = entry.value.mean;
    final distinct = chosen.every((other) {
      final dl = lab.l - other.l;
      final da = lab.a - other.a;
      final db = lab.b - other.b;
      return dl * dl + da * da + db * db >= limit;
    });
    if (!distinct) continue;
    chosen.add(lab);
    if (chosen.length == count) break;
  }
  return [
    for (final lab in chosen)
      () {
        final lch = lab.toLch();
        return lch.c < 1e-7 ? OkLch(lch.l, 0, 0) : lch;
      }(),
  ];
}

final class _Bucket {
  var count = 0;
  var _l = 0.0;
  var _a = 0.0;
  var _b = 0.0;

  void add(OkLab lab) {
    count++;
    _l += lab.l;
    _a += lab.a;
    _b += lab.b;
  }

  OkLab get mean => OkLab(_l / count, _a / count, _b / count);
}
