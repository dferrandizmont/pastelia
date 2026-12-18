import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';
import 'package:pastelia/engine/styles/terrazo.dart';

const _generator = TerrazoGenerator();
const _size = (width: 270.0, height: 600.0);
const _slots = TerrazoGenerator.pigmentSlots;
const _layers = TerrazoGenerator.layerCount;
const _dusts = TerrazoGenerator.dustCount;
const _groundOffset = 6;
const _meanOffset = 9;
const _sheenOffset = 12;
const _densityOffset = 16;
const _bigLimitOffset = 20;
const _pigmentOffset = 21;
const _layerOffset = _pigmentOffset + _slots * 4;
const _frameOffset = _layerOffset + _layers * 4;
const _dustOffset = _frameOffset + _layers * 4;
const _dustFrameOffset = _dustOffset + _dusts * 4;
const _length = _dustFrameOffset + _dusts * 4;

void main() {
  test('te1 recipes resolve and Terrazo is published', () {
    final style = styleFor('terrazo', engineVersion: 1)!;
    expect(style.available, isTrue);
    expect(styleForCodePrefix('te1'), same(style));
    expect(styleFor('terrazo', engineVersion: 2), isNull);
    expect(styles['terrazo'], same(style));
    expect(Recipe.supportedStyles, contains('terrazo'));
    final code = Recipe(seed: 7, style: 'terrazo').toCode();
    expect(code, 'te1-00000007-d');
    expect(Recipe.fromCode(code).toCode(), code);
  });

  test('seed and variant determine layout and replay through the code', () {
    final original = Recipe(seed: 23, style: 'terrazo');
    final baseline = _generator.uniformsFor(original, _size);
    expect(_generator.uniformsFor(original.copyWith(), _size), baseline);
    expect(
      _generator.uniformsFor(original.copyWith(seed: 24), _size),
      isNot(baseline),
    );
    final ground = baseline.sublist(_groundOffset, _meanOffset);
    for (final index in [1, 7, 0xffffffff]) {
      final variant = original.anotherVersion(index)!;
      final restored = Recipe.fromCode(variant.toCode());
      final uniforms = _generator.uniformsFor(variant, _size);
      expect(_generator.uniformsFor(restored, _size), uniforms);
      expect(uniforms.sublist(_groundOffset, _meanOffset), ground);
      expect(
        uniforms.sublist(_frameOffset, _length),
        isNot(baseline.sublist(_frameOffset, _length)),
      );
      expect(variant.anotherVersion(0)!.toCode(), original.toCode());
    }

    final recolored = original.nextVersion(changePalette: true)!;
    expect(recolored.variant, 1);
    expect(recolored.paletteOverride, isNotNull);
    final painted = _generator.paintedPigmentsFor(original, _size).map(_lab);
    expect(
      _generator.paintedPigmentsFor(recolored, _size).map(_lab),
      isNot(unorderedEquals(painted)),
    );
  });

  test('grids, pigments and reflections stay in range', () {
    final spreads = <String>{};
    for (final size in [
      _size,
      (width: 42.0, height: 88.0),
      (width: 120.0, height: 120.0),
      (width: 600.0, height: 270.0),
    ]) {
      for (var seed = 1; seed <= 24; seed++) {
        for (final amount in [0.0, .5, 1.0]) {
          final values = _generator.uniformsFor(
            Recipe(
              seed: seed,
              style: 'terrazo',
              amount: amount,
              softness: 1 - amount,
              grain: amount,
            ),
            size,
          );
          expect(values, hasLength(_length));
          expect(values.every((value) => value.isFinite), isTrue);
          expect(values.take(4), [size.width, size.height, 1 - amount, amount]);
          for (final noise in values.sublist(4, 6)) {
            expect(noise, inInclusiveRange(0, 255));
            expect(noise, noise.roundToDouble());
          }

          final [sheenX, sheenY, _, sheen] = values.sublist(
            _sheenOffset,
            _densityOffset,
          );
          expect(sheenX * sheenX + sheenY * sheenY, closeTo(1, 1e-9));
          expect(sheen, inInclusiveRange(0, .02));
          final [densityX, densityY, strength, _] = values.sublist(
            _densityOffset,
            _bigLimitOffset,
          );
          expect(densityX * densityX + densityY * densityY, closeTo(1, 1e-9));
          expect(strength, inInclusiveRange(0, .7));
          spreads.add(strength == 0 ? 'flat' : 'graded');

          // Cumulative weights rise to exactly one, then pad above any hash.
          var previous = 0.0;
          var real = 0;
          for (var i = 0; i < _slots; i++) {
            final weight = values[_pigmentOffset + i * 4 + 3];
            if (weight == 2) continue;
            expect(weight, greaterThan(previous));
            previous = weight;
            real++;
          }
          expect(previous, 1);
          expect(real, inInclusiveRange(4, 7));
          final bigLimit = values[_bigLimitOffset];
          expect(bigLimit, values[_pigmentOffset + (real - 2) * 4 + 3]);
          expect(bigLimit, inExclusiveRange(.8, 1));

          var lastCell = double.infinity;
          for (var i = 0; i < _layers + _dusts; i++) {
            final offset = i < _layers
                ? _layerOffset + i * 4
                : _dustOffset + (i - _layers) * 4;
            final [cell, presence, low, high] = values.sublist(
              offset,
              offset + 4,
            );
            // Each grid is about half the size of the previous one.
            expect(cell, lessThan(lastCell * .62));
            expect(cell, greaterThan(.005));
            lastCell = cell;
            expect(presence, inExclusiveRange(.3, .96));
            expect(low, lessThan(high));
            expect(low, greaterThan(0));
            expect(high, lessThan(i < _layers ? .9 : .3));
            final frame = i < _layers
                ? _frameOffset + i * 4
                : _dustFrameOffset + (i - _layers) * 4;
            final [cos, sin, x, y] = values.sublist(frame, frame + 4);
            expect(cos * cos + sin * sin, closeTo(1, 1e-9));
            expect(x, inInclusiveRange(0, 65));
            expect(y, inInclusiveRange(0, 65));
          }
        }
      }
    }
    expect(spreads, {'flat', 'graded'});
  });

  test('reported pigments match the shader slots for every palette', () {
    const user = [
      OkLch(.90, .049, 170),
      OkLch(.885, .047, 171),
      OkLch(.80, .068, 265),
      OkLch(.76, .081, 33),
    ];
    for (final (family, palette) in [
      (PaletteFamily.pastel, null),
      (PaletteFamily.terrosa, null),
      for (var count = 1; count <= 4; count++)
        (PaletteFamily.terrosa, user.take(count).toList()),
      (PaletteFamily.pastel, const [OkLch(0, 0, 0)]),
      (PaletteFamily.pastel, const [OkLch(1, 0, 0)]),
      (PaletteFamily.pastel, const [OkLch(.5, 0, 0)]),
    ]) {
      final recipe = Recipe(
        seed: 7,
        style: 'terrazo',
        paletteFamily: family,
        paletteOverride: palette,
      );
      final variant = recipe.nextVersion(changePalette: false)!;
      expect(variant.paletteOverride, palette);
      for (final sample in [recipe, variant]) {
        final values = _generator.uniformsFor(sample, _size);
        final pigments = _generator.paintedPigmentsFor(sample, _size).toList();
        final ground = pigments.first;
        final lightest = sample.effectivePalette.reduce(
          (a, b) => a.l >= b.l ? a : b,
        );
        expect(_lab(ground), _lab(lightest.toLab()));
        expect(_uniformLab(values, _groundOffset), _lab(ground));
        final slots = {
          for (var i = 0; i < _slots; i++)
            _uniformLab(values, _pigmentOffset + i * 4),
        };
        expect(pigments.skip(1).map(_lab).toSet(), slots);
        for (final ink in pigments.skip(1)) {
          expect(ink.distanceSquared(ground), greaterThanOrEqualTo(.05 * .05));
          expect(isInSrgbGamut(ink.toLinearSrgb()), isTrue);
        }
        for (final color in sample.effectivePalette) {
          final lab = color.toLab();
          if (lab.distanceSquared(ground) >= .05 * .05) {
            expect(pigments.map(_lab), contains(_lab(lab)));
          }
        }
        // The mean tint lies between the darkest and lightest inks.
        final mean = values[_meanOffset];
        final lightness = pigments.skip(1).map((p) => p.l);
        expect(
          mean,
          inInclusiveRange(
            lightness.reduce((a, b) => a < b ? a : b),
            lightness.reduce((a, b) => a > b ? a : b),
          ),
        );
        if (palette?.length == 1) {
          // Two shades of the color and the two neutral stones.
          expect(pigments, hasLength(5));
          expect(pigments.map(_lab).toSet(), hasLength(5));
        }
      }
    }
  });
}

(double, double, double) _lab(OkLab pigment) =>
    (pigment.l, pigment.a, pigment.b);

(double, double, double) _uniformLab(List<double> values, int start) =>
    (values[start], values[start + 1], values[start + 2]);
