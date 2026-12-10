import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';

Rng layoutRng(Recipe recipe, int salt) {
  final variant = recipe.variant;
  final bits = ((variant << 13) | (variant >>> 19)) & uint32Mask;
  return Rng(recipe.seed ^ salt ^ bits);
}

void shuffle<T>(List<T> items, Rng rng) {
  for (var i = items.length - 1; i > 0; i--) {
    final j = rng.range(0, i + 1.0).floor();
    final item = items[i];
    items[i] = items[j];
    items[j] = item;
  }
}

List<double> labUniform(OkLab color) => [color.l, color.a, color.b];

List<OkLch> lightestFirst(List<OkLch> palette) {
  final order = palette.indexed.toList()
    ..sort((a, b) {
      final byLightness = b.$2.l.compareTo(a.$2.l);
      return byLightness == 0 ? a.$1.compareTo(b.$1) : byLightness;
    });
  return [for (final entry in order) entry.$2];
}

double distanceSquared(double dx, double dy) => dx * dx + dy * dy;
