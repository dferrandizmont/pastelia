import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/detmath.dart';

void main() {
  test('engine imports only the allowed dart:math functions', () {
    final directives = RegExp(
      r'''\b(?:import|export)\s+(['"])dart:math\1([^;]*);''',
    );
    final allowed = RegExp(
      r'^\s*show\s+(?:sqrt|min|max)(?:\s*,\s*(?:sqrt|min|max))*\s*$',
    );
    for (final entity in Directory('lib/engine').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      for (final match in directives.allMatches(entity.readAsStringSync())) {
        expect(match[2], matches(allowed), reason: entity.path);
      }
    }
  });

  test('deterministic trig agrees with the reference within 1e-12', () {
    for (final range in [2 * detPi, 1048576.0]) {
      for (var i = -512; i <= 512; i++) {
        final angle = range * i / 512;
        expect(detSin(angle), closeTo(math.sin(angle), 1e-12));
        expect(detCos(angle), closeTo(math.cos(angle), 1e-12));
      }
    }
    for (final x in [-1.0, -0.0, 0.0, 1.0]) {
      for (var i = -512; i <= 512; i++) {
        final y = i / 256;
        expect(detAtan2(y, x), closeTo(math.atan2(y, x), 1e-12));
      }
    }
  });

  test('deterministic roots agree with the reference on color channels', () {
    for (var i = -1024; i <= 1024; i++) {
      final x = i / 1024;
      final magnitude = x.abs();
      expect(detCbrt(x), closeTo(x.sign * math.pow(magnitude, 1 / 3), 1e-12));
      expect(
        detFifthRoot(x),
        closeTo(x.sign * math.pow(magnitude, 1 / 5), 1e-12),
      );
      expect(detSqrt(magnitude), math.sqrt(magnitude));
    }
    expect(detCbrt(1e-300), closeTo(1e-100, 1e-115));
    expect(detCbrt(-1e300), closeTo(-1e100, 1e85));
  });
}
