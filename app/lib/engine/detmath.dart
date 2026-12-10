import 'dart:math' show sqrt;

const detPi = 3.141592653589793;
const _halfPi = detPi / 2;
// The high part has 25 significant bits, so small integer multiples are exact.
const _halfPiHigh = 1.570796310901641845703125;
const _halfPiLow = 1.58932547735281966916e-8;

double detSqrt(double x) => sqrt(x);

/// Computes exp(-x) for nonnegative distances in Gaussian weights.
double detExpNeg(double x) {
  if (x >= 40) return 0;
  const ln2 = 0.6931471805599453;
  final exponent = (x / ln2).floor();
  final remainder = exponent * ln2 - x;
  var term = 1.0;
  var sum = term;
  for (var n = 1; n <= 12; n++) {
    term *= remainder / n;
    sum += term;
  }
  // Two shifts keep each intermediate within the unsigned 32-bit range.
  return sum / (1 << (exponent ~/ 2)) / (1 << (exponent - exponent ~/ 2));
}

// Zero returns itself so -0.0 keeps its sign.
double detSin(double radians) =>
    radians == 0 ? radians : _trig(radians, cosine: false);

double detCos(double radians) => _trig(radians, cosine: true);

// Cody–Waite reduction followed by Taylor polynomials on [-pi/4, pi/4].
// The engine passes angles within one turn. The split also keeps the absolute
// error below 1e-12 for |radians| up to 2^20.
double _trig(double radians, {required bool cosine}) {
  if (radians != radians || radians > 1048576 || radians < -1048576) {
    return double.nan;
  }
  var x = radians < 0 ? -radians : radians;
  const turn = 2 * detPi;
  if (x > turn) {
    // Find the whole turns with comparisons and powers of two, then subtract
    // their high and low parts from the original argument.
    var step = 1.0;
    while (step * (2 * turn) <= x) {
      step *= 2;
    }
    var remainder = x;
    var turns = 0.0;
    while (step >= 1) {
      final chunk = step * turn;
      if (chunk <= remainder) {
        remainder -= chunk;
        turns += step;
      }
      step /= 2;
    }
    x = (x - turns * (4 * _halfPiHigh)) - turns * (4 * _halfPiLow);
  }
  var quadrant = 0;
  while (x > (quadrant + 0.5) * _halfPi) {
    quadrant++;
  }
  final reduced = (x - quadrant * _halfPiHigh) - quadrant * _halfPiLow;
  final phase = quadrant + (cosine ? 1 : 0);
  final value = switch (phase) {
    0 || 4 => _sinReduced(reduced),
    1 || 5 => _cosReduced(reduced),
    2 => -_sinReduced(reduced),
    _ => -_cosReduced(reduced),
  };
  return radians < 0 && !cosine ? -value : value;
}

double _sinReduced(double x) {
  final xx = x * x;
  var term = x;
  var sum = x;
  for (var n = 2; n <= 14; n += 2) {
    term *= -xx / (n * (n + 1));
    sum += term;
  }
  return sum;
}

double _cosReduced(double x) {
  final xx = x * x;
  var term = 1.0;
  var sum = term;
  for (var n = 2; n <= 14; n += 2) {
    term *= -xx / (n * (n - 1));
    sum += term;
  }
  return sum;
}

double detAtan2(double y, double x) {
  if (x != x || y != y) return double.nan;
  final negativeX = x < 0 || (x == 0 && 1 / x < 0);
  final negativeY = y < 0 || (y == 0 && 1 / y < 0);
  if (y == 0) return negativeX ? (negativeY ? -detPi : detPi) : y;
  final ax = negativeX ? -x : x;
  final ay = negativeY ? -y : y;
  final steep = ay > ax;
  final ratio = ax == ay ? 1.0 : (steep ? ax / ay : ay / ax);
  // Reduce the Taylor argument to |t| <= tan(pi/8).
  final diagonal = ratio > 0.41421356237309505;
  final t = diagonal ? (ratio - 1) / (ratio + 1) : ratio;
  final tt = t * t;
  var term = t;
  var angle = t;
  for (var n = 3; n <= 33; n += 2) {
    term *= -tt;
    angle += term / n;
  }
  if (diagonal) angle += detPi / 4;
  if (steep) angle = _halfPi - angle;
  if (negativeX) angle = detPi - angle;
  return negativeY ? -angle : angle;
}

double detCbrt(double x) {
  if (x == 0 || x == double.infinity || x == double.negativeInfinity) return x;
  if (x < 0) return -detCbrt(-x);
  var scaled = x;
  var factor = 1.0;
  while (scaled < 1) {
    scaled *= 8;
    factor /= 2;
  }
  while (scaled >= 8) {
    scaled /= 8;
    factor *= 2;
  }
  // With scaled in [1, 8), Newton's method always starts at 2.
  var root = 2.0;
  for (var i = 0; i < 8; i++) {
    root = (2 * root + scaled / (root * root)) / 3;
  }
  return root * factor;
}

/// Fifth root for the sRGB exponent 12/5.
double detFifthRoot(double x) {
  if (x == 0 || x == double.infinity || x == double.negativeInfinity) return x;
  if (x < 0) return -detFifthRoot(-x);
  var scaled = x;
  var factor = 1.0;
  while (scaled < 1) {
    scaled *= 32;
    factor /= 2;
  }
  while (scaled >= 32) {
    scaled /= 32;
    factor *= 2;
  }
  var root = 2.0;
  for (var i = 0; i < 10; i++) {
    final square = root * root;
    root = (4 * root + scaled / (square * square)) / 5;
  }
  return root * factor;
}
