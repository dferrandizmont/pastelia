import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/rng.dart';

void main() {
  test('xoshiro128** first eight words for three seeds', () {
    const expected = <int, List<int>>{
      0x0: [
        0x6ab03720,
        0x02ae349e,
        0x96495024,
        0xe5671339,
        0x43d97292,
        0x2ca867b9,
        0x71383cfe,
        0x76ec2c7f,
      ],
      0x1: [
        0x177119d4,
        0x81962de5,
        0xe3609ab3,
        0x7cbcc17a,
        0x6f2c548e,
        0x81e3835f,
        0xbf2cf5be,
        0xaa5f01ad,
      ],
      0xffffffff: [
        0xf4a11677,
        0x6cd45b57,
        0x44ad51ec,
        0x90b14815,
        0xdba6db56,
        0x244fe47a,
        0xf80e1c24,
        0x5994487a,
      ],
    };
    for (final MapEntry(key: seed, value: words) in expected.entries) {
      final rng = Rng(seed);
      expect(
        List.generate(8, (_) => rng.nextUint32()),
        words,
        reason: 'seed $seed',
      );
    }
  });

  test('nextDouble uses the top 24 bits', () {
    final words = Rng(42);
    final fractions = Rng(42);
    for (var i = 0; i < 16; i++) {
      expect(fractions.nextDouble(), (words.nextUint32() >>> 8) / 0x1000000);
    }
  });
}
