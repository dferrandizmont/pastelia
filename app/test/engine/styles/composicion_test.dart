import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/detmath.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/composicion.dart';
import 'package:pastelia/engine/styles/style_generator.dart';

import 'a3_generator_cases.dart';

void main() {
  const generator = ComposicionGenerator();
  generatorTests(generator, 'co', 10, extraSeeds: [7, 11, 13, 18, 19]);

  test('keeps the poster hierarchy and adds up to two figures', () {
    final protagonists = <int>{};
    final darkPigments = [
      TerrosaTone.marino.color.toLab(),
      TerrosaTone.marron.color.toLab(),
    ];
    var darkDiscs = 0;
    for (var seed = 0; seed < 256; seed++) {
      final recipe = Recipe(style: 'composicion', seed: seed);
      for (final dimensions in [size, (width: 800.0, height: 1080.0)]) {
        final baseline = generator.uniformsFor(
          recipe.copyWith(amount: 0),
          dimensions,
        );
        expect(baseline[5], 5);
        for (final amount in [.5, 1.0]) {
          final params = generator.uniformsFor(
            recipe.copyWith(amount: amount),
            dimensions,
          );
          expect(params[5], inInclusiveRange(5, 7), reason: 'seed $seed');
          expect(params.sublist(6, 16), baseline.sublist(6, 16));
          expect(params.sublist(16, 36), baseline.sublist(16, 36));
          expect(params.sublist(44, 54), baseline.sublist(44, 54));
          expect(params.sublist(58, 73), baseline.sublist(58, 73));
          final kind = params[44].toInt();
          protagonists.add(kind);
          final aspect = params[9];
          final splitAtHero =
              (params[16] - .5) * params[6] +
              (params[17] - aspect / 2) * params[7] -
              params[8];
          expect(splitAtHero, closeTo(0, 1e-12));
          expect(_protagonistWidth(params), inInclusiveRange(.3499, .60));
          expect(params[46], 1);
          expect(2 * params[22], inInclusiveRange(.27, .30));
          expect(params[48], 3);
          expect(2 * params[26] * params[49], inInclusiveRange(.12, .22));
          expect(params[50], 1);
          expect(2 * params[30], inInclusiveRange(.13, .19));
          expect(params[52], 1);
          expect(params[34], lessThan(params[30]));
          if (params[5] > 5) {
            expect(params[54], 3);
            expect(2 * params[38] * params[55], inInclusiveRange(.12, .22));
          }
          if (params[5] > 6) {
            expect(params[56], anyOf(4, 7));
            expect(params[40], anyOf(0, 1));
            expect(params[41], anyOf(0, aspect));
            expect(params[42], greaterThan(.05));
          }
        }
      }
      final params = generator.uniformsFor(recipe, size);
      final ink = OkLab(params[70], params[71], params[72]);
      if (darkPigments.any((color) => ink.distanceSquared(color) < 1e-12)) {
        darkDiscs++;
      }
    }
    expect(protagonists, unorderedEquals([2, 5, 6]));
    expect(darkDiscs, inInclusiveRange(1, 38));
  });

  test('equal aspect ratios keep the same figures and pigments', () {
    const thumbnail = (width: 270.0, height: 600.0);
    const detail = (width: 1080.0, height: 2400.0);
    const landscape = (width: 1920.0, height: 1080.0);
    var corners = 0;
    for (var seed = 0; seed < 128; seed++) {
      final recipe = Recipe(
        style: 'composicion',
        seed: seed,
        amount: 1,
        variant: 7,
      );
      final original = generator.uniformsFor(recipe, thumbnail);
      expect(generator.uniformsFor(recipe, detail).skip(2), original.skip(2));
      for (final dimensions in [detail, landscape]) {
        final params = generator.uniformsFor(recipe, dimensions);

        final x = params[32];
        final y = params[33];
        final radius = params[34];
        final (left, top) = _pixelAt(
          dimensions,
          params[9],
          x - radius,
          y + radius,
        );
        final (right, bottom) = _pixelAt(
          dimensions,
          params[9],
          x + radius,
          y - radius,
        );
        expect(right - left, greaterThanOrEqualTo(.05 * dimensions.width));
        expect(
          (bottom - top).abs(),
          greaterThanOrEqualTo(.05 * dimensions.height),
        );
        expect(left, greaterThan(0));
        expect(right, lessThan(dimensions.width));
        expect(top, inExclusiveRange(0, dimensions.height));
        expect(bottom, inExclusiveRange(0, dimensions.height));

        if (params[5] != 7) continue;
        corners++;
        final (cornerX, cornerY) = _pixelAt(
          dimensions,
          params[9],
          params[40],
          params[41],
        );
        expect(cornerX, anyOf(0, dimensions.width));
        expect(cornerY, anyOf(0, dimensions.height));
        final rotation = params[43];
        final edge = params[42];
        // The quarter disk and triangle both have two straight corner legs.
        final (endX1, endY1) = _pixelAt(
          dimensions,
          params[9],
          params[40] + edge * detCos(rotation),
          params[41] + edge * detSin(rotation),
        );
        final (endX2, endY2) = _pixelAt(
          dimensions,
          params[9],
          params[40] - edge * detSin(rotation),
          params[41] + edge * detCos(rotation),
        );
        final legs = [
          (endX1 - cornerX, endY1 - cornerY),
          (endX2 - cornerX, endY2 - cornerY),
        ];
        final (dx, _) = legs.singleWhere((leg) => leg.$2.abs() < .01);
        final (_, dy) = legs.singleWhere((leg) => leg.$1.abs() < .01);
        expect(cornerX + dx, inExclusiveRange(0, dimensions.width));
        expect(cornerY + dy, inExclusiveRange(0, dimensions.height));
        expect(dx.abs(), greaterThan(.05 * dimensions.width));
        expect(dy.abs(), greaterThan(.05 * dimensions.height));
      }
    }
    expect(corners, greaterThan(0));
  });

  test('the hero chord and its split stay at least 25° from horizontal', () {
    final minSlope = detSin(25 * detPi / 180) / detCos(25 * detPi / 180);
    for (var seed = 1; seed <= 500; seed++) {
      for (final variant in [0, 7]) {
        final recipe = Recipe(
          style: 'composicion',
          seed: seed,
          variant: variant,
        );
        for (final dimensions in [
          size,
          (width: 800.0, height: 1080.0),
          (width: 1080.0, height: 1080.0),
          (width: 1920.0, height: 1080.0),
        ]) {
          final params = generator.uniformsFor(recipe, dimensions);
          final aspect = params[9];
          final (x, y) = _pixelAt(dimensions, aspect, 0, 0);
          final rotation = params[19];
          for (final (dx, dy) in [
            (params[7], -params[6]),
            (detCos(rotation), detSin(rotation)),
          ]) {
            final (endX, endY) = _pixelAt(dimensions, aspect, dx, dy);
            expect(
              (endY - y).abs(),
              greaterThanOrEqualTo(minSlope * (endX - x).abs()),
              reason: 'seed $seed, variant $variant, canvas $dimensions',
            );
          }
        }
      }
    }
  });

  test('figures contrast at the split, including custom pigments', () {
    const minimum = .070 * .070 - 1e-12;
    for (var seed = 0; seed < 128; seed++) {
      final recipe = Recipe(style: 'composicion', seed: seed, amount: 1);
      for (final original in [
        recipe,
        recipe.copyWith(paletteOverride: const [customTone]),
      ]) {
        final params = generator.uniformsFor(original, size);
        OkLab color(int i) => OkLab(params[i], params[i + 1], params[i + 2]);
        final a = color(10);
        final b = color(13);
        expect(a.distanceSquared(b), greaterThanOrEqualTo(minimum));
        for (var i = 0; i < params[5]; i++) {
          final p = 16 + i * 4;
          final kind = params[44 + i * 2];
          final d =
              (params[p] - .5) * params[6] +
              (params[p + 1] - params[9] / 2) * params[7] -
              params[8];
          final radius = params[p + 2];
          final (low, high) = switch (kind) {
            3 => (
              -radius *
                  (params[6].abs() * params[45 + i * 2] + params[7].abs()),
              radius * (params[6].abs() * params[45 + i * 2] + params[7].abs()),
            ),
            4 || 7 => _cornerRange(params, p),
            _ => (-radius, radius),
          };
          final c = color(58 + i * 3);
          if (d + low < 0) {
            expect(c.distanceSquared(a), greaterThanOrEqualTo(minimum));
          }
          if (d + high > 0) {
            expect(c.distanceSquared(b), greaterThanOrEqualTo(minimum));
          }
        }
        if (params[44] == 5 || params[44] == 6) {
          final ink = color(79);
          for (final neighbor in [a, b, color(58)]) {
            expect(
              ink.distanceSquared(neighbor),
              greaterThanOrEqualTo(minimum),
            );
          }
        }
      }
    }
  });
}

(double, double) _pixelAt(Size size, double aspect, double x, double y) =>
    size.width > size.height
    ? ((1 - y / aspect) * size.width, x * size.height)
    : (x * size.width, y / aspect * size.height);

(double, double) _cornerRange(List<double> params, int p) {
  final dx = (params[p] == 0 ? 1 : -1) * params[p + 2] * params[6];
  final dy = (params[p + 1] == 0 ? 1 : -1) * params[p + 2] * params[7];
  return (
    (dx < 0 ? dx : 0) + (dy < 0 ? dy : 0),
    (dx > 0 ? dx : 0) + (dy > 0 ? dy : 0),
  );
}

double _protagonistWidth(List<double> params) {
  final arcs = switch (params[44]) {
    5 => 2,
    6 => 3,
    _ => 1,
  };
  final radius = params[18];
  final rotation = params[19];
  final step = radius * (2 - params[45]);
  var left = double.infinity;
  var right = double.negativeInfinity;
  for (var arc = 0; arc < arcs; arc++) {
    final center = (arc - (arcs - 1) / 2) * step * detCos(rotation);
    for (var point = 0; point <= 180; point++) {
      final angle = rotation + (arc.isOdd ? -1 : 1) * point * detPi / 180;
      final x = center + radius * detCos(angle);
      if (x < left) left = x;
      if (x > right) right = x;
    }
  }
  return right - left;
}
