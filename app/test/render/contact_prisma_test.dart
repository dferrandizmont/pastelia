import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/style_renderer.dart';

import 'a3_contact.dart';

void main() {
  contactSheetTest(
    'prisma',
    userRecipes: [
      Recipe(
        style: 'prisma',
        seed: 3,
        amount: 0,
        grain: 0,
        paletteOverride: const [OkLch(.85, .064, 299)],
      ),
      Recipe(
        style: 'prisma',
        seed: 7,
        amount: 1,
        softness: 0,
        paletteOverride: const [OkLch(.85, .052, 170), OkLch(.87, .051, 164)],
      ),
      Recipe(
        style: 'prisma',
        seed: 15,
        variant: 7,
        paletteOverride: [
          // A photo palette of blue hydrangeas against their foliage.
          for (final rgb in [0xcad3ec, 0x94bbda, 0xb69bc4, 0x879b79])
            _fromHex(rgb),
        ],
      ),
      Recipe(
        style: 'prisma',
        seed: 19,
        softness: 1,
        paletteOverride: [
          TerrosaTone.terracota.color,
          TerrosaTone.crema.color,
          TerrosaTone.salvia.color,
          TerrosaTone.mostaza.color,
        ],
      ),
      Recipe(
        style: 'prisma',
        seed: 23,
        variant: 3,
        grain: 1,
        paletteOverride: const [
          OkLch(.86, .084, 25),
          OkLch(.91, .073, 95),
          OkLch(.79, .082, 205),
        ],
      ),
      Recipe(
        style: 'prisma',
        seed: 17,
        amount: .75,
        paletteOverride: [
          // Light petals, terracotta and the deep blue of a ceramic pot.
          for (final rgb in [0xf8ddd5, 0xe7a88e, 0x97add4, 0x536982])
            _fromHex(rgb),
        ],
      ),
    ],
  );

  test('the densest flutes disappear at the native strip tile size', () async {
    const width = 42;
    const height = 88;
    final recipe = Recipe(
      style: 'prisma',
      seed: 7,
      amount: 1,
      softness: 0,
      grain: 0,
      paletteOverride: const [OkLch(.85, .064, 299)],
    );
    final renderer = await StyleRenderer.load('prisma', allowUnavailable: true);
    final image = await renderer.renderImage(recipe, width, height);
    addTearDown(image.dispose);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final row = width * (height ~/ 2) * 4;
    for (var x = 1; x < width; x++) {
      for (var channel = 0; channel < 3; channel++) {
        final offset = row + x * 4 + channel;
        final change = bytes.getUint8(offset) - bytes.getUint8(offset - 4);
        expect(change.abs(), lessThanOrEqualTo(2));
      }
    }
    // Published since 1.4.0: the public loader serves it.
    expect(await StyleRenderer.load('prisma'), isA<StyleRenderer>());
  });
}

OkLch _fromHex(int rgb) => OkLab.fromSrgb((
  r: (rgb >> 16) / 255,
  g: ((rgb >> 8) & 255) / 255,
  b: (rgb & 255) / 255,
)).toLch();
