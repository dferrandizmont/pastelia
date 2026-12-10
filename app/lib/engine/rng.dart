const uint32Mask = 0xFFFFFFFF;

/// xoshiro128** (Blackman and Vigna), with four SplitMix32 seed words.
///
/// SplitMix32 adds the golden-ratio increment and uses the Wellons 32-bit
/// mixer. All state operations wrap to 32 bits. The mixer multiplies in
/// 16-bit halves so its intermediates are exact even on a JS number.
final class Rng {
  Rng(int seed) {
    var word = seed & uint32Mask;
    for (var i = 0; i < _state.length; i++) {
      word = (word + 0x9E3779B9) & uint32Mask;
      var mixed = _multiply(word ^ (word >>> 16), 0x21F0AAAD);
      mixed = _multiply(mixed ^ (mixed >>> 15), 0x735A2D97);
      _state[i] = (mixed ^ (mixed >>> 15)) & uint32Mask;
    }
  }

  final _state = List<int>.filled(4, 0);

  static int _multiply(int a, int b) {
    final low = (a & 0xFFFF) * (b & 0xFFFF);
    final high = (a >>> 16) * (b & 0xFFFF) + (a & 0xFFFF) * (b >>> 16);
    return (low + ((high & 0xFFFF) << 16)) & uint32Mask;
  }

  static int _rotateLeft(int word, int bits) =>
      ((word << bits) | (word >>> (32 - bits))) & uint32Mask;

  int nextUint32() {
    final result =
        (_rotateLeft((_state[1] * 5) & uint32Mask, 7) * 9) & uint32Mask;
    final shifted = (_state[1] << 9) & uint32Mask;
    _state[2] ^= _state[0];
    _state[3] ^= _state[1];
    _state[1] ^= _state[2];
    _state[0] ^= _state[3];
    _state[2] ^= shifted;
    _state[3] = _rotateLeft(_state[3], 11);
    return result;
  }

  double nextDouble() => (nextUint32() >>> 8) / 0x1000000;

  double range(double a, double b) => a + (b - a) * nextDouble();

  T pick<T>(List<T> list) => list[range(0, list.length.toDouble()).floor()];
}
