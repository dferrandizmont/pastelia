import 'dart:math';

/// A random source that exposes each bound and lets the test choose an index.
final class IndexRandom implements Random {
  IndexRandom(this.pick);

  final int Function(int bound) pick;

  @override
  int nextInt(int max) =>
      RangeError.checkValueInInterval(pick(max), 0, max - 1);

  @override
  bool nextBool() => throw UnsupportedError('Expected an index draw');

  @override
  double nextDouble() => throw UnsupportedError('Expected an index draw');
}
