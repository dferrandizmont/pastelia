import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/bloques.dart';

import 'style_cases.dart';

void main() {
  const aspect = 600 / 270;
  const columnSlots = 7;
  const blockSlots = 5;
  const blockStart = 4 + columnSlots * 3;
  testStyle(
    id: 'bloques',
    prefix: 'bl1',
    paletteSlots: (uniforms) sync* {
      for (var i = blockStart; i < uniforms.length; i += 4) {
        if (uniforms[i + 3] < aspect + 1) yield* uniforms.getRange(i, i + 3);
      }
    },
  );

  test('columns fit the width without slivers and rows remain ordered', () {
    const generator = BloquesGenerator();
    final denseCounts = <int>{};
    for (var seed = 1; seed <= 96; seed++) {
      for (final amount in [0.0, .5, 1.0]) {
        final recipe = Recipe(style: 'bloques', seed: seed, amount: amount);
        final uniforms = Float32List.fromList(
          generator.uniformsFor(recipe, styleSize),
        );
        var right = 0.0;
        var count = 0;
        for (var i = 0; i < columnSlots; i++) {
          final start = 4 + i * 3;
          final left = uniforms[start];
          if (left > 1) break;
          expect(left, right);
          right = uniforms[start + 1];
          expect(right - left, greaterThanOrEqualTo(.1));
          count++;

          var bottom = uniforms[start + 2];
          expect(bottom, lessThan(0));
          var blocks = 0;
          for (var j = 0; j < blockSlots; j++) {
            final next = uniforms[blockStart + (i * blockSlots + j) * 4 + 3];
            if (next >= aspect + 1) break;
            blocks++;
            expect(next, greaterThan(bottom));
            final visibleHeight =
                next.clamp(0, aspect) - bottom.clamp(0, aspect);
            expect(visibleHeight, greaterThan(.089 * aspect));
            bottom = next;
          }
          expect(blocks, inInclusiveRange(2, 5));
          expect(bottom, greaterThan(aspect));
        }
        expect(count, inInclusiveRange(4, amount == 1 ? 7 : 6));
        if (amount == 1) denseCounts.add(count);
        expect(right, 1);
      }
    }
    expect(denseCounts, contains(7));
  });
}
