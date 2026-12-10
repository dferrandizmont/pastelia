import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/platform/dominant_colors.dart';

/// A [width] x [height] picture painted by [color], which returns RGBA.
ByteData picture(
  int width,
  int height,
  (int, int, int, int) Function(int x, int y) color,
) {
  final data = ByteData(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (r, g, b, a) = color(x, y);
      final at = (y * width + x) * 4;
      data
        ..setUint8(at, r)
        ..setUint8(at + 1, g)
        ..setUint8(at + 2, b)
        ..setUint8(at + 3, a);
    }
  }
  return data;
}

void main() {
  test('finds the main colors, the most frequent first', () {
    // 60 % red, 30 % blue and 10 % yellow.
    final data = picture(100, 100, (x, y) {
      if (x < 60) return (230, 40, 40, 255);
      if (x < 90) return (40, 60, 230, 255);
      return (240, 220, 40, 255);
    });
    final colors = dominantColors(data, 100, 100);
    expect(colors, hasLength(3));
    expect(toHex(colors[0]), '#E62828');
    expect(toHex(colors[1]), '#283CE6');
    expect(toHex(colors[2]), '#F0DC28');
  });

  test('similar colors count as one and the list has at most count', () {
    // A smooth gradient of blues: nothing is clearly different from its
    // neighbour, so the main colors are still few and apart.
    final data = picture(120, 20, (x, y) => (20, 40 + x, 200 + x ~/ 4, 255));
    final colors = dominantColors(data, 120, 20, count: 4);
    expect(colors.length, inInclusiveRange(1, 4));
    for (var i = 0; i < colors.length; i++) {
      for (var j = i + 1; j < colors.length; j++) {
        final a = colors[i].toLab();
        final b = colors[j].toLab();
        final distance =
            (a.l - b.l) * (a.l - b.l) +
            (a.a - b.a) * (a.a - b.a) +
            (a.b - b.b) * (a.b - b.b);
        expect(distance, greaterThanOrEqualTo(0.07 * 0.07));
      }
    }
    expect(dominantColors(data, 120, 20, count: 1), hasLength(1));
  });

  test('skips transparent pixels and an empty picture has no colors', () {
    final clear = picture(10, 10, (_, _) => (255, 0, 0, 0));
    expect(dominantColors(clear, 10, 10), isEmpty);
    final half = picture(
      10,
      10,
      (x, _) => x < 5 ? (0, 0, 0, 0) : (0, 120, 0, 255),
    );
    final colors = dominantColors(half, 10, 10);
    expect(colors, hasLength(1));
    expect(toHex(colors.single), '#007800');
    expect(dominantColors(ByteData(0), 0, 0), isEmpty);
    expect(dominantColors(half, 10, 10, count: 0), isEmpty);
  });

  test('is deterministic and a big picture is read by sampling', () {
    final data = picture(
      600,
      400,
      (x, y) => (x * 255 ~/ 600, y * 255 ~/ 400, (x + y) % 256, 255),
    );
    final first = dominantColors(data, 600, 400);
    final second = dominantColors(data, 600, 400);
    expect(first.map(toHex).toList(), second.map(toHex).toList());
    expect(first, isNotEmpty);
    expect(first.length, lessThanOrEqualTo(8));
  });
}
