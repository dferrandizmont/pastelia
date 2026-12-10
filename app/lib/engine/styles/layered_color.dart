import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';

Rng layoutRng(Recipe recipe, int styleSalt) {
  final seed = recipe.seed ^ styleSalt;
  if (recipe.variant == 0) return Rng(seed);
  final offset = Rng(recipe.variant).nextUint32();
  return Rng(seed ^ (offset == 0 ? recipe.variant : offset));
}

Iterable<double> labUniforms(OkLab color) => [color.l, color.a, color.b];

List<OkLab> styleColors(Recipe recipe) => [
  for (final color in recipe.effectivePalette) color.toLab(),
];

int lightestColorIndex(List<OkLab> colors) {
  var lightest = 0;
  for (var i = 1; i < colors.length; i++) {
    if (colors[i].l > colors[lightest].l) lightest = i;
  }
  return lightest;
}

// Keep nearby colors together along a ramp. This reduces cancellation between
// opposing hues when the shader blends adjacent colors in OKLab.
List<OkLab> colorPath(List<OkLab> colors) {
  final remaining = [...colors];
  final path = [remaining.removeAt(lightestColorIndex(remaining))];
  while (remaining.isNotEmpty) {
    var closest = 0;
    for (var i = 1; i < remaining.length; i++) {
      if (path.last.distanceSquared(remaining[i]) <
          path.last.distanceSquared(remaining[closest])) {
        closest = i;
      }
    }
    path.add(remaining.removeAt(closest));
  }
  return path;
}

// Route wide hue gaps through an intermediate OKLab color so a long ramp
// does not run through gray. This matches mixRamp in a1_color.glsl.
OkLab mixRamp(OkLab a, OkLab b, double weight) {
  final ca = detSqrt(a.a * a.a + a.b * a.b);
  final cb = detSqrt(b.a * b.a + b.b * b.b);
  if (ca > .018 && cb > .018 && (a.a * b.a + a.b * b.b) < .25 * ca * cb) {
    var x = a.a / ca + b.a / cb;
    var y = a.b / ca + b.b / cb;
    var length = detSqrt(x * x + y * y);
    if (length < .02) {
      x = -a.b / ca;
      y = a.a / ca;
      length = 1;
    }
    final middle = OkLab(
      (a.l + b.l) * .5,
      (ca + cb) * .5 * x / length,
      (ca + cb) * .5 * y / length,
    );
    return weight < .5
        ? _mix(a, middle, weight * 2)
        : _mix(middle, b, weight * 2 - 1);
  }
  return _mix(a, b, weight);
}

OkLab _mix(OkLab a, OkLab b, double weight) => OkLab(
  a.l + (b.l - a.l) * weight,
  a.a + (b.a - a.a) * weight,
  a.b + (b.b - a.b) * weight,
);
