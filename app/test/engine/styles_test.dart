import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/malla.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';

void main() {
  test('style IDs, versions, prefixes and generators agree', () {
    expect(styles.keys, [
      'malla',
      'papel',
      'modulo',
      'relieve',
      'vidrio',
      'tinta',
      'seda',
      'capas',
      'dunas',
      'composicion',
      'bloques',
      'organico',
      'cantos',
      'prisma',
      'terrazo',
    ]);
    expect(
      styles.values.map((style) => style.codePrefix).toSet(),
      hasLength(15),
    );
    const size = (width: 357.5, height: 800.0);
    for (final MapEntry(key: id, value: style) in styles.entries) {
      final generator = style.generator;
      expect(style.available, isTrue, reason: id);
      expect(generator.id, id);
      expect(generator.engineVersion, 1);
      expect(generator.shaderAsset, 'shaders/$id.frag');
      expect(styleFor(id, engineVersion: 1), same(style));
      expect(styleForCodePrefix('${style.codePrefix}1'), same(style));

      final recipe = Recipe(seed: 42, style: id);
      final uniforms = generator.uniformsFor(recipe, size);
      expect(uniforms.take(2), [size.width, size.height]);
      expect(uniforms.every((value) => value.isFinite), isTrue);
      if (id == 'malla') {
        expect(uniforms, [
          size.width,
          size.height,
          ...fromRecipe(recipe).uniforms.skip(2),
        ]);
      }
    }
    expect(styleFor('malla', engineVersion: 2), isNull);
    expect(styleForCodePrefix('zz1'), isNull);
  });

  test('unpublished v2 codes are no longer registered', () {
    for (final (id, prefix) in [
      ('modulo', 'mo'),
      ('relieve', 're'),
      ('tinta', 'ti'),
      ('seda', 'se'),
      ('bloques', 'bl'),
      ('composicion', 'co'),
    ]) {
      expect(styleFor(id, engineVersion: 2), isNull);
      expect(styleForCodePrefix('${prefix}2'), isNull);
      expect(
        () => Recipe.fromCode('${prefix}2-0000002a-d'),
        throwsFormatException,
      );
    }
  });

  test('all styles paint with their effective pigments for seeds 1–24', () {
    const size = (width: 270.0, height: 600.0);
    for (final MapEntry(key: id, value: style) in styles.entries) {
      for (var seed = 1; seed <= 24; seed++) {
        final recipe = Recipe(seed: seed, style: id);
        final reason = '$id, seed $seed';
        final earthy = switch (id) {
          'organico' => true,
          'capas' => seed % 9 == 0,
          'dunas' => const [2, 5, 8, 12].contains((seed - 1) % 12 + 1),
          'composicion' => const [1, 3, 6, 10].contains((seed - 1) % 12 + 1),
          _ => false,
        };
        expect(
          recipe.effectivePaletteFamily,
          earthy ? PaletteFamily.terrosa : PaletteFamily.pastel,
          reason: reason,
        );
        final palette = recipe.effectivePalette;
        final lab = palette.map((color) => color.toLab()).toList();
        final actual = style.generator.uniformsFor(recipe, size);
        final pinned = style.generator.uniformsFor(
          recipe.copyWith(paletteOverride: palette),
          size,
        );
        final lightest = lab.reduce((a, b) => a.l >= b.l ? a : b);
        switch (id) {
          case 'capas':
            // Band colors interpolate the same ramp. Default recipes also
            // lighten yellows after interpolation.
            expect(actual.take(44), pinned.take(44), reason: reason);
            for (var i = 44; i < actual.length; i += 3) {
              expect(
                actual.sublist(i + 1, i + 3),
                pinned.sublist(i + 1, i + 3),
              );
              expect(
                actual[i],
                inInclusiveRange(pinned[i], pinned[i].clamp(.925, 1)),
              );
            }
          case 'modulo':
            // The first slot is a lighter, more muted ground.
            expect(actual.sublist(4, 7), [
              lightest.l.clamp(.94, 1),
              lightest.a * .75,
              lightest.b * .75,
            ], reason: reason);
            final end = 4 + palette.length * 3;
            expect(
              actual.sublist(7, end),
              pinned.sublist(7, end),
              reason: reason,
            );
          case 'tinta':
            // The three ink slots follow the paper color.
            expect(actual.skip(7), pinned.skip(7), reason: reason);
          case 'organico':
            expect(_uniformColor(actual, 7).distanceSquared(lightest), 0);
            final inks = [
              ...lab,
              recipe.effectiveOrganicoAccent!.color.toLab(),
            ];
            for (var i = 0; i < actual[6]; i++) {
              final ink = _uniformColor(actual, 182 + i * 3);
              expect(
                inks.any((base) => base.distanceSquared(ink) == 0),
                isTrue,
                reason: reason,
              );
            }
          case 'composicion':
            expect(
              [10, 13].any(
                (i) => _uniformColor(actual, i).distanceSquared(lightest) == 0,
              ),
              isTrue,
              reason: reason,
            );
            final tones = [
              ...palette,
              TerrosaTone.marron.color,
              TerrosaTone.marino.color,
            ];
            final offsets = [
              10,
              13,
              for (var i = 0; i < actual[5]; i++) 58 + i * 3,
              79,
            ];
            for (final offset in offsets) {
              // Contrast inks can change lightness and chroma but keep a hue.
              final ink = _uniformColor(actual, offset).toLch();
              expect(
                tones.any(
                  (tone) => ((tone.h - ink.h + 180) % 360 - 180).abs() < 1e-8,
                ),
                isTrue,
                reason: '$reason, ink at $offset',
              );
            }
          default:
            expect(actual, pinned, reason: reason);
        }
      }
    }
  });

  test('an unknown style ID is not registered and fails', () {
    expect(styles['nube'], isNull);
    expect(styleFor('nube'), isNull);
    expect(() => Recipe(seed: 1, style: 'nube'), throwsArgumentError);
    expect(() => Recipe.fromCode('zz1-00000001-d'), throwsFormatException);
  });
}

OkLab _uniformColor(List<double> values, int offset) =>
    OkLab(values[offset], values[offset + 1], values[offset + 2]);
