import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/png_export.dart';

void main() {
  test('file name contains style, decimal seed and hash of the full code', () {
    final recipes = [
      Recipe(seed: 42, style: 'malla'),
      Recipe(seed: 4294967295, style: 'organico'),
      Recipe(seed: 42, paletteOverride: [
        for (final hue in [10.0, 20.0, 30.0, 40.0, 50.0, 60.0, 70.0, 80.0])
          OkLch(0.9, 0.06, hue),
      ]),
    ];
    for (final recipe in recipes) {
      final hash = sha256.convert(utf8.encode(recipe.toCode())).toString();
      expect(PngExporter.screenPngName(recipe),
          'pastelia-${recipe.style}-${recipe.seed}-${hash.substring(0, 8)}.png');
      expect(PngExporter.screenPngName(recipe).length, lessThan(60));
    }
    expect(PngExporter.screenPngName(recipes.first),
        isNot(PngExporter.screenPngName(recipes.last)));
  });
}
