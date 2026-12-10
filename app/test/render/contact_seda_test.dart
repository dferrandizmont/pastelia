import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/png_export.dart';
import 'package:pastelia/render/style_renderer.dart';

import 'contact_sheet.dart';

void main() {
  testContactSheet('seda');

  test('opposite hues take the positive half-turn in the shader', () async {
    final renderer = await StyleRenderer.load('seda');
    Future<Uint8List> render(double hue) async {
      final recipe = Recipe(
        style: 'seda',
        seed: 7,
        paletteOverride: [const OkLch(.88, .055, 45), OkLch(.84, .055, hue)],
      );
      final image = await renderer.renderImage(recipe, 48, 96);
      try {
        return await readRgba(image);
      } finally {
        image.dispose();
      }
    }

    // At 224.999°, the shorter arc is positive and outside the tie threshold.
    final positive = await render(224.999);
    for (final hue in [224.9999, 225.0, 225.0001]) {
      final pixels = await render(hue);
      var largestDifference = 0;
      for (var i = 0; i < pixels.length; i++) {
        final difference = (pixels[i] - positive[i]).abs();
        if (difference > largestDifference) largestDifference = difference;
      }
      expect(largestDifference, lessThanOrEqualTo(1), reason: 'hue $hue');
    }
  });
}
