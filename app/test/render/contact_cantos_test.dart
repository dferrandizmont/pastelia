import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/user_color.dart';

import 'contact_sheet.dart';

void main() {
  contactSheetTest('cantos');
  testUserContactSheet('cantos', [
    // Dusty rose, with the light and shadows providing all the separation.
    Recipe(
      style: 'cantos',
      seed: 3,
      paletteOverride: const [OkLch(.85, .075, 4)],
    ),
    // Two close seafoam swatches, with fully softened edges and light.
    Recipe(
      style: 'cantos',
      seed: 5,
      softness: 1,
      paletteOverride: const [OkLch(.87, .060, 169), OkLch(.88, .056, 173)],
    ),
    // Swatches sampled from the Grace Hopper portrait shipped with Matplotlib.
    Recipe(
      style: 'cantos',
      seed: 21,
      variant: 7,
      paletteOverride: paletteFromUserColors([
        fromRgb(249, 192, 163),
        fromRgb(110, 145, 203),
        fromRgb(197, 159, 116),
        fromRgb(121, 81, 123),
      ]),
    ),
    Recipe(
      style: 'cantos',
      seed: 12,
      amount: 1,
      paletteOverride: paletteForSeed(12, family: PaletteFamily.terrosa),
    ),
    // Three pale swatches with the widest spread of contact contrast.
    Recipe(
      style: 'cantos',
      seed: 8,
      softness: 0,
      grain: 0,
      amount: 0,
      paletteOverride: const [
        OkLch(.92, .051, 88),
        OkLch(.86, .068, 298),
        OkLch(.89, .054, 23),
      ],
    ),
    Recipe(
      style: 'cantos',
      seed: 19,
      grain: 1,
      paletteOverride: const [
        OkLch(.62, .076, 288),
        OkLch(.77, .069, 312),
        OkLch(.87, .069, 20),
        OkLch(.94, .036, 68),
      ],
    ),
  ]);
}
