import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'style_generator.dart';

final class BloquesGenerator implements StyleGenerator {
  const BloquesGenerator();

  @override
  String get id => 'bloques';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/bloques.frag';

  // Softness reduces the relief and feathers the seams. Grain controls
  // fine and coarse texture. Amount increases the column and block counts.
  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) {
    final pigments = <OkLab>[];
    _uniformsFor(recipe, size, pigments: pigments);
    return pigments;
  }

  @override
  List<double> uniformsFor(Recipe recipe, Size size) =>
      _uniformsFor(recipe, size);

  List<double> _uniformsFor(Recipe recipe, Size size, {List<OkLab>? pigments}) {
    final layout = Rng((recipe.seed ^ 0x424C4F51) + recipe.variant);
    final palette = recipe.effectivePalette
        .map((color) => color.toLab())
        .toList();
    if (Rng(recipe.seed ^ 0x50414C45).nextDouble() < .5) {
      palette.setAll(0, palette.reversed.toList());
    }
    final aspect = size.height / size.width;
    const columnSlots = 7;
    const blockSlots = 5;
    final density = 2 * (recipe.amount - .5);
    final columnCount =
        4 + (layout.range(0, 3) + density).floor().clamp(0, columnSlots - 4);
    final widths = List.generate(
      columnCount,
      (_) => layout.nextDouble() < .35
          ? layout.range(2, 3.2)
          : layout.range(1, 1.7),
    );
    final widthSum = widths.reduce((a, b) => a + b);
    // Leave room for float32 rounding on the shader side.
    const minimumWidth = .100001;
    final spareWidth = 1 - minimumWidth * columnCount;
    final x = [0.0];
    for (final width in widths) {
      x.add(x.last + minimumWidth + width / widthSum * spareWidth);
    }
    x[columnCount] = 1;
    final columns = <List<double>>[];
    for (var i = 0; i < columnCount; i++) {
      const minimumCount = 2;
      final count =
          minimumCount +
          (layout.range(0, 4) + density).floor().clamp(
            0,
            blockSlots - minimumCount,
          );
      final weights = List.generate(
        count,
        (_) => layout.nextDouble() < .25
            ? layout.range(1.8, 4.1)
            : layout.range(.38, 1.5),
      );
      final weightSum = weights.reduce((a, b) => a + b);
      final start = -layout.range(.06, .30) * aspect / count;
      final minimumHeight = .09 * aspect;
      final spareHeight = aspect - minimumHeight * count;
      final edges = [start];
      var edge = 0.0;
      for (final weight in weights.take(count - 1)) {
        edge += minimumHeight + weight / weightSum * spareHeight;
        edges.add(edge);
      }
      edges.add(aspect * 1.04);
      if (columns.isNotEmpty) {
        for (var j = 1; j < count; j++) {
          final low = (j == 1 ? 0 : edges[j - 1]) + minimumHeight;
          final high = (j == count - 1 ? aspect : edges[j + 1]) - minimumHeight;
          for (final neighbor
              in columns.last.skip(1).take(columns.last.length - 2)) {
            final offset = edges[j] - neighbor;
            if (offset.abs() >= .025 * aspect) continue;
            final away = neighbor + (offset < 0 ? -.035 : .035) * aspect;
            final across = neighbor + (offset < 0 ? .035 : -.035) * aspect;
            if (away >= low && away <= high) {
              edges[j] = away;
            } else if (across >= low && across <= high) {
              edges[j] = across;
            }
          }
        }
      }
      columns.add(edges);
    }
    final colors = <double>[];
    for (var i = 0; i < columnSlots; i++) {
      final edges = i < columnCount ? columns[i] : null;
      var previous = -1;
      for (var j = 0; j < blockSlots; j++) {
        if (edges == null || j + 1 >= edges.length) {
          colors.addAll([0, 0, 0, aspect + 1 + j]);
          continue;
        }
        final last = palette.length - 1;
        final aim = i / (columnCount - 1) * last;
        var index = (aim + layout.range(-1.3, 1.3)).round().clamp(0, last);
        if (index == previous && last > 0) {
          index = index == last || (index > 0 && layout.nextDouble() < .5)
              ? index - 1
              : index + 1;
        }
        previous = index;
        final color = palette[index];
        pigments?.add(color);
        colors.addAll([color.l, color.a, color.b, edges[j + 1]]);
      }
    }
    return [
      size.width,
      size.height,
      recipe.softness,
      recipe.grain,
      for (var i = 0; i < columnSlots; i++) ...[
        if (i < columnCount) ...[
          x[i],
          x[i + 1],
          columns[i].first,
        ] else ...[
          2,
          2,
          0,
        ],
      ],
      ...colors,
    ];
  }
}
