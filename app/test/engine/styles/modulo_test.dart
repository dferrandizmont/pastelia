import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';

import 'style_uniforms.dart';

void main() {
  testStyleUniforms('modulo', 'mo', 4, 1);

  test(
    'reserves background cells and places large squares and tall pieces',
    () {
      final generator = styles['modulo']!.generator;
      for (var seed = 0; seed < 100; seed++) {
        for (final amount in [0.0, .5, .99, 1.0]) {
          final recipe = Recipe(seed: seed, style: 'modulo', amount: amount);
          final uniforms = generator.uniformsFor(recipe, (
            width: 270,
            height: 600,
          ));
          final occupied = <(int, int)>{};
          var squares = 0;
          var tall = 0;
          for (var i = 31; i < 79; i += 4) {
            final [x, y, width, height] = uniforms
                .sublist(i, i + 4)
                .map((value) => value.toInt())
                .toList();
            if (width == 0) continue;
            if (width == 2 && height == 2) squares++;
            if (width == 1 && height == 2) tall++;
            for (var dy = 0; dy < height; dy++) {
              for (var dx = 0; dx < width; dx++) {
                expect(x + dx, inInclusiveRange(0, 3));
                expect(y + dy, inInclusiveRange(0, 8));
                expect(occupied.add((x + dx, y + dy)), isTrue);
              }
            }
          }
          expect(squares, inInclusiveRange(2, 3));
          expect(tall, greaterThanOrEqualTo(2));
          expect(occupied.length, inInclusiveRange(18, amount == 1 ? 25 : 23));
        }
      }
    },
  );
}
