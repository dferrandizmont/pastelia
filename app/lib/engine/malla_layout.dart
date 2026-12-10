import 'rng.dart';

Rng mallaCompositionRng(int seed) => Rng(seed ^ 0xA5433731);

/// The color and cell order shared by palette validation and composition.
final class MallaLayout {
  MallaLayout(Rng rng, int colorCount)
    : colors = _shuffle(List.generate(colorCount, (i) => i), rng),
      // Any prefix of at least five sites includes all four corners.
      cells = [
        ..._shuffle([0, 2, 6, 8], rng),
        ..._shuffle([1, 3, 4, 5, 7], rng),
      ];

  final List<int> colors;
  final List<int> cells;

  int colorAt(int site) => colors[site % colors.length];

  bool areAdjacent(int first, int second) {
    final a = cells[first];
    final b = cells[second];
    return (a ~/ 3 - b ~/ 3).abs() + (a % 3 - b % 3).abs() == 1;
  }
}

List<int> _shuffle(List<int> values, Rng rng) {
  final shuffled = [...values];
  for (var i = shuffled.length - 1; i > 0; i--) {
    final j = rng.range(0, i + 1.0).floor();
    final value = shuffled[i];
    shuffled[i] = shuffled[j];
    shuffled[j] = value;
  }
  return shuffled;
}
