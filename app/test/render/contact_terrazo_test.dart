// The software rasterizer of the tests needs more than 30 s per sheet.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/style_renderer.dart';

import 'a3_contact.dart';

void main() {
  final mono = Recipe(
    style: 'terrazo',
    seed: 3,
    amount: 0,
    grain: 0,
    paletteOverride: const [OkLch(.88, .055, 318)],
  );
  contactSheetTest(
    'terrazo',
    userRecipes: [
      mono,
      Recipe(
        style: 'terrazo',
        seed: 7,
        amount: 1,
        softness: 0,
        paletteOverride: const [OkLch(.88, .045, 174), OkLch(.865, .046, 171)],
      ),
      Recipe(
        style: 'terrazo',
        seed: 15,
        variant: 7,
        paletteOverride: [
          // Hydrangea petals and foliage.
          for (final rgb in [0xe3dae9, 0x9ebdd6, 0xc3a5cd, 0x9aab85])
            _fromHex(rgb),
        ],
      ),
      Recipe(
        style: 'terrazo',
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
        style: 'terrazo',
        seed: 23,
        variant: 3,
        grain: 1,
        paletteOverride: const [
          OkLch(.92, .075, 96),
          OkLch(.86, .075, 25),
          OkLch(.81, .068, 211),
        ],
      ),
      Recipe(
        style: 'terrazo',
        seed: 17,
        amount: .75,
        paletteOverride: [
          // Shell, sand, foam and blue ceramic.
          for (final rgb in [0xedd0c5, 0xd7b995, 0xe9e9dc, 0x66869a])
            _fromHex(rgb),
        ],
      ),
    ],
  );

  test(
    'renders phone-size crops of terrazo',
    () async {
      final renderer = await StyleRenderer.load(
        'terrazo',
        allowUnavailable: true,
      );
      final folder = await Directory('build/contact/terrazo')
          .create(recursive: true);
      for (final seed in [1, 2, 5]) {
        final image = await renderer.renderImage(
          Recipe(seed: seed, style: 'terrazo'),
          1080,
          2400,
        );
        try {
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('${folder.path}/full_$seed.png').writeAsBytes(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          );
        } finally {
          image.dispose();
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
    skip: Platform.environment['PASTELIA_CONTACT'] != '1',
  );

  test('monochrome chips and ground remain visible at strip size', () async {
    const width = 42;
    const height = 88;
    final renderer = await StyleRenderer.load(
      'terrazo',
      allowUnavailable: true,
    );
    final image = await renderer.renderImage(mono, width, height);
    addTearDown(image.dispose);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final ground = (mono.effectivePalette.single.toLab().toSrgb().r * 255)
        .round();
    // The matrix varies a little in tone and carries the mean of the
    // unresolved dust; the pieces still stand out from it.
    var groundPixels = 0;
    var chipPixels = 0;
    var jumps = 0;
    for (var i = 0; i < bytes.lengthInBytes; i += 4) {
      final red = bytes.getUint8(i);
      if ((red - ground).abs() <= 6) groundPixels++;
      if (red < ground - 10) chipPixels++;
      if (i % (width * 4) != 0) {
        jumps += (red - bytes.getUint8(i - 4)).abs();
      }
    }
    expect(groundPixels, greaterThan(width * height * .50));
    expect(chipPixels, greaterThan(width * height * .08));
    // No sparkle: on average neighbors differ by a few levels at most.
    expect(jumps / ((width - 1) * height), lessThan(4));
    // Published since 1.4.0: the public loader serves it.
    expect(await StyleRenderer.load('terrazo'), isA<StyleRenderer>());
  });
}

OkLch _fromHex(int rgb) => OkLab.fromSrgb((
  r: (rgb >> 16) / 255,
  g: ((rgb >> 8) & 255) / 255,
  b: (rgb & 255) / 255,
)).toLch();
