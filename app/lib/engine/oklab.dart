import 'dart:math' show min;

import 'detmath.dart';

typedef Rgb = ({double r, double g, double b});

final class OkLab {
  const OkLab(this.l, this.a, this.b);

  final double l;
  final double a;
  final double b;

  // Björn Ottosson's OKLab matrices for linear sRGB (D65, 2021 update).
  factory OkLab.fromLinearSrgb(Rgb rgb) {
    final (r: r, g: g, b: b) = rgb;
    final x = detCbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    final y = detCbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    final z = detCbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return OkLab(
      0.2104542553 * x + 0.7936177850 * y - 0.0040720468 * z,
      1.9779984951 * x - 2.4285922050 * y + 0.4505937099 * z,
      0.0259040371 * x + 0.7827717662 * y - 0.8086757660 * z,
    );
  }

  factory OkLab.fromSrgb(Rgb rgb) => OkLab.fromLinearSrgb((
    r: srgbToLinear(rgb.r),
    g: srgbToLinear(rgb.g),
    b: srgbToLinear(rgb.b),
  ));

  Rgb toLinearSrgb() {
    final x = _cube(l + 0.3963377774 * a + 0.2158037573 * b);
    final y = _cube(l - 0.1055613458 * a - 0.0638541728 * b);
    final z = _cube(l - 0.0894841775 * a - 1.2914855480 * b);
    return (
      r: 4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z,
      g: -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
      b: -0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z,
    );
  }

  Rgb toSrgb() {
    final (r: r, g: g, b: b) = toLinearSrgb();
    return (r: linearToSrgb(r), g: linearToSrgb(g), b: linearToSrgb(b));
  }

  OkLch toLch() =>
      OkLch(l, detSqrt(a * a + b * b), (detAtan2(b, a) * 180 / detPi) % 360);

  double distanceSquared(OkLab other) {
    final dl = l - other.l;
    final da = a - other.a;
    final db = b - other.b;
    return dl * dl + da * da + db * db;
  }
}

final class OkLch {
  const OkLch(this.l, this.c, this.h);

  final double l;
  final double c;

  /// Hue in degrees.
  final double h;

  OkLab toLab() {
    final angle = (h % 360) * (detPi / 180);
    return OkLab(l, c * detCos(angle), c * detSin(angle));
  }

  OkLch fitSrgb() {
    final unit = OkLch(l, 1, h).toLab();
    bool fits(double chroma) => isInSrgbGamut(
      OkLab(l, unit.a * chroma, unit.b * chroma).toLinearSrgb(),
    );

    if (fits(c)) return this;
    var low = 0.0;
    // All sRGB colors have OKLCH chroma below 1.
    var high = min(c, 1.0);
    for (var i = 0; i < 24; i++) {
      final mid = (low + high) / 2;
      if (fits(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return OkLch(l, low, h);
  }
}

bool isInSrgbGamut(Rgb linearRgb) =>
    _isUnit(linearRgb.r) && _isUnit(linearRgb.g) && _isUnit(linearRgb.b);

bool _isUnit(double channel) => channel >= 0 && channel <= 1;
double _cube(double x) => x * x * x;

double srgbToLinear(double x) {
  if (x <= 0.04045) return x / 12.92;
  final base = (x + 0.055) / 1.055;
  final root = detFifthRoot(base);
  return (base * base) * (root * root);
}

double linearToSrgb(double x) {
  if (x <= 0.0031308) return 12.92 * x;
  // The exponent 5/12 is the fifth power of the twelfth root.
  final root = detSqrt(detSqrt(detCbrt(x)));
  final square = root * root;
  return 1.055 * (square * square * root) - 0.055;
}
