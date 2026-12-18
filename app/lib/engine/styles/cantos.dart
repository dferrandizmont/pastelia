import '../detmath.dart';
import '../oklab.dart';
import '../recipe.dart';
import '../rng.dart';
import 'a3_layout.dart';
import 'style_generator.dart';

typedef _Pebble = (double x, double y, double rx, double ry, double tilt);

final class CantosGenerator implements StyleWithVariants {
  const CantosGenerator();

  @override
  String get id => 'cantos';

  @override
  int get engineVersion => 1;

  @override
  String get shaderAsset => 'shaders/cantos.frag';

  static const _maxCount = 7;

  // Back to front. The first three pieces already form a composition.
  // Centers are fractions of the frame; radii are in short-side units.
  static const _layouts = <List<_Pebble>>[
    [
      (.03, .44, .48, .30, -.57),
      (.77, .61, .44, .34, .67),
      (.40, .79, .41, .26, -.44),
      (.93, .95, .34, .22, -.39),
      (.18, .64, .19, .14, .29),
      (.86, .36, .23, .16, -.68),
      (-.02, .94, .25, .16, .63),
    ],
    [
      (.77, .47, .42, .29, -.79),
      (.29, .65, .49, .31, .75),
      (.71, .86, .53, .34, -.72),
      (.95, .67, .21, .16, .48),
      (.17, .94, .29, .22, -.48),
      (.20, .43, .23, .17, -.08),
      (1.01, .30, .30, .20, .59),
    ],
    [
      (-.01, .19, .49, .31, .72),
      (.71, .38, .48, .34, -1.05),
      (.28, .63, .37, .28, .67),
      (.89, .78, .51, .33, .85),
      (.09, .93, .32, .21, -.47),
      (.92, .09, .27, .18, -.51),
      (.69, .59, .17, .12, -.83),
    ],
    [
      (.06, .71, .53, .34, .81),
      (.79, .73, .41, .29, -.42),
      (.39, .93, .53, .34, -.34),
      (.39, .56, .31, .20, -.55),
      (.98, .93, .26, .18, .64),
      (.87, .49, .23, .15, .55),
      (-.04, .42, .25, .17, -.83),
    ],
    [
      (.94, .17, .53, .34, -.54),
      (.18, .65, .49, .34, -.83),
      (.63, .76, .46, .28, .81),
      (.72, .44, .34, .25, .92),
      (.09, .97, .35, .22, .39),
      (.10, .33, .22, .15, .69),
      (.99, .93, .27, .19, -.58),
    ],
    [
      (.12, .43, .40, .24, .24),
      (.69, .57, .51, .25, -.17),
      (.30, .75, .55, .23, .23),
      (.83, .91, .39, .27, -.45),
      (.04, .91, .23, .14, -.38),
      (.94, .37, .31, .20, .59),
      (.74, .22, .21, .16, -.43),
    ],
  ];

  static int _count(Recipe recipe) => 3 + (4 * recipe.amount).round();

  static List<OkLab> _pigments(Recipe recipe, int count) {
    final colors = lightestFirst(recipe.effectivePalette);
    final lightest = colors.removeAt(0);
    shuffle(colors, Rng(recipe.seed ^ 0x4354434F));
    colors.add(lightest);
    final ground = OkLch(
      .925 + .56 * (lightest.l - .90),
      lightest.c * .42,
      lightest.h,
    ).fitSrgb().toLab();
    return [
      ground,
      for (var i = 0; i < count; i++) colors[i % colors.length].toLab(),
    ];
  }

  @override
  Iterable<OkLab> paintedPigmentsFor(Recipe recipe, Size size) =>
      _pigments(recipe, _count(recipe));

  @override
  List<double> uniformsFor(Recipe recipe, Size size) {
    final rng = layoutRng(recipe, 0x43414E54);
    final count = _count(recipe);
    final pigments = _pigments(recipe, count);
    final layout = rng.pick(_layouts);
    final mirror = rng.pick(const [-1.0, 1.0]);
    final shiftY = rng.range(-.037, .037);
    final scale = rng.range(.95, 1.10);
    final lightX = rng.range(-.55, -.34);
    final lightY = rng.range(-.61, -.49);
    final lightZ = detSqrt(1 - lightX * lightX - lightY * lightY);
    final shapes = <double>[];
    final forms = <double>[];
    final paints = <double>[];

    for (var i = 0; i < _maxCount; i++) {
      if (i >= count) {
        shapes.addAll(const [0, 0, 1, 1]);
        forms.addAll(const [1, 0, 0, 0]);
        paints.addAll(const [0, 0, 0, 0]);
        continue;
      }
      final (x, y, rx, ry, tilt) = layout[i];
      final angle = mirror * tilt + rng.range(-.26, .26);
      final side = rng.pick(const [-1.0, 1.0]);
      shapes.addAll([
        .5 + mirror * (x - .5) + rng.range(-.048, .048),
        y + shiftY + rng.range(-.028, .028),
        rx * scale * rng.range(.90, 1.12),
        ry * scale * rng.range(.91, 1.11),
      ]);
      forms.addAll([
        detCos(angle),
        detSin(angle),
        side * rng.range(.10, .22),
        rng.range(-.17, .17),
      ]);
      paints.addAll([...labUniform(pigments[i + 1]), rng.range(.84, 1.16)]);
    }

    return [
      size.width,
      size.height,
      count.toDouble(),
      recipe.softness,
      recipe.grain,
      lightX,
      lightY,
      lightZ,
      ...labUniform(pigments.first),
      ...shapes,
      ...forms,
      ...paints,
    ];
  }
}
