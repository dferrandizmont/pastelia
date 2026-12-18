import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Line icons from the D · Pase mockups, drawn from their SVG path data so
/// the app needs no icon font and no SVG package.
final class PIconData {
  const PIconData(this.paths);

  final List<String> paths;
}

String _circle(double cx, double cy, double r) =>
    'M${cx - r} ${cy}a$r $r 0 1 0 ${2 * r} 0a$r $r 0 1 0 ${-2 * r} 0z';

String _rrect(double x, double y, double w, double h, double r) =>
    'M${x + r} ${y}h${w - 2 * r}a$r $r 0 0 1 $r $r v${h - 2 * r}'
    'a$r $r 0 0 1 ${-r} $r h${-(w - 2 * r)}a$r $r 0 0 1 ${-r} ${-r}'
    'v${-(h - 2 * r)}a$r $r 0 0 1 $r ${-r}z';

abstract final class PIcons {
  static const heart = PIconData([
    'M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.5A4 4 0 0 1 19 10c0 5.6-7 10-7 10z',
  ]);
  static final settings = PIconData([
    'M4 7h9M17 7h3M4 17h3M11 17h9',
    _circle(15, 7, 2),
    _circle(9, 17, 2),
  ]);
  static const shuffle = PIconData([
    'M16 3h5v5M4 20 21 3M21 16v5h-5M15 15l6 6M4 4l5 5',
  ]);
  static const back = PIconData(['M15 5l-7 7 7 7']);
  static const chevron = PIconData(['M9 5l7 7-7 7']);
  static final eye = PIconData([
    'M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z',
    _circle(12, 12, 3),
  ]);
  static const refresh = PIconData(['M20 12a8 8 0 1 1-2.5-5.8M20 4v5h-5']);
  static final sliders = PIconData([
    'M4 7h10M18 7h2M4 17h2M10 17h10',
    _circle(16, 7, 2),
    _circle(8, 17, 2),
  ]);
  static const download = PIconData([
    'M12 4v11M7.5 10.5 12 15l4.5-4.5M5 20h14',
  ]);
  static final camera = PIconData([
    'M4 8h3l2-3h6l2 3h3v11H4z',
    _circle(12, 13, 3.5),
  ]);
  static const message = PIconData(['M4 5h16v11H9l-5 4z']);
  static final map = PIconData([
    'M12 21s7-6 7-11a7 7 0 0 0-14 0c0 5 7 11 7 11z',
    _circle(12, 10, 2.5),
  ]);
  static final music = PIconData([
    'M9 18V5l11-2v13',
    _circle(6, 18, 3),
    _circle(17, 16, 3),
  ]);
  static final mail = PIconData([_rrect(3, 5, 18, 14, 2), 'M3 7l9 6 9-6']);
  static const phone = PIconData([
    'M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2z',
  ]);
  static final photos = PIconData([
    _rrect(3, 4, 18, 16, 2),
    _circle(9, 10, 2),
    'M21 16l-5-5-9 9',
  ]);
  static const repeat = PIconData([
    'M17 2l4 4-4 4',
    'M3 11V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4',
    'M21 13v2a3 3 0 0 1-3 3H3',
  ]);
  static const reorder = PIconData([
    'M8 4v16M4 8l4-4 4 4M16 20V4M12 16l4 4 4-4',
  ]);
  static final info = PIconData([_circle(12, 12, 9), 'M12 11v5M12 8h.01']);
  static const document = PIconData([
    'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z',
    'M14 3v5h5M9 13h6M9 17h6',
  ]);
  static const cup = PIconData([
    'M4 9h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5z',
    'M17 10h1.5a2.5 2.5 0 0 1 0 5H17M8 3v2M12 3v2',
  ]);
  static const code = PIconData(['M8 7l-5 5 5 5M16 7l5 5-5 5M14 4l-4 16']);
  static const chevronDown = PIconData(['M6 9l6 6 6-6']);
  static const chevronUp = PIconData(['M6 15l6-6 6 6']);
  static const plus = PIconData(['M12 5v14M5 12h14']);
  static const arrowRight = PIconData(['M5 12h14M13 6l6 6-6 6']);
  static const arrowDown = PIconData(['M12 5v14M6 13l6 6 6-6']);
  static const sort = PIconData(['M4 7h16M4 12h11M4 17h6']);
  static const check = PIconData(['M5 12.5l4.5 4.5L19 7.5']);
  static const layers = PIconData(['M12 3l9 5-9 5-9-5z', 'M3 13l9 5 9-5']);
  static const close = PIconData(['M6 6l12 12M18 6L6 18']);
  static const alert = PIconData(['M12 8v5M12 16.5h.01', 'M12 3l10 18H2z']);
  static const undo = PIconData(['M8 4 3 9l5 5', 'M3 9h10a5 5 0 0 1 0 10H8']);
  static final copy = PIconData([_rrect(9, 9, 11, 11, 2), 'M5 15H4V4h11v1']);

  /// A circle split in half: light and dark, for the tone of the preview.
  static final contrast = PIconData([
    _circle(12, 12, 9),
    'M12 3a9 9 0 0 1 0 18z',
  ]);
  static const upload = PIconData(['M12 15V4M7.5 8.5 12 4l4.5 4.5M5 20h14']);

  /// Four tiles: «Ver todos» the styles side by side.
  static final grid = PIconData([
    _rrect(4, 4, 7, 7, 1.5),
    _rrect(13, 4, 7, 7, 1.5),
    _rrect(4, 13, 7, 7, 1.5),
    _rrect(13, 13, 7, 7, 1.5),
  ]);

  static const star = PIconData([
    'M12 3.5l2.6 5.3 5.9.9-4.2 4.1 1 5.8L12 16.9l-5.3 2.7 1-5.8-4.2-4.1 5.9-.9z',
  ]);
}

/// Parses SVG path data (M L H V C S Q A Z, absolute and relative).
Path parseSvgPath(String data) {
  final path = Path();
  final tokens = RegExp(
    r'([MmLlHhVvCcSsQqAaZz])|(-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)',
  ).allMatches(data).map((m) => m[0]!).toList();
  var i = 0;
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  var lastControlX = 0.0, lastControlY = 0.0;
  var lastWasCubic = false;
  String? command;
  double next() => double.parse(tokens[i++]);
  bool isNumber() =>
      i < tokens.length && RegExp(r'^[-.\d]').hasMatch(tokens[i]);

  while (i < tokens.length) {
    if (RegExp(r'^[A-Za-z]$').hasMatch(tokens[i])) command = tokens[i++];
    final c = command!;
    final relative = c == c.toLowerCase();
    final upper = c.toUpperCase();
    if (upper == 'Z') {
      path.close();
      x = startX;
      y = startY;
      lastWasCubic = false;
      continue;
    }
    do {
      var cubic = false;
      switch (upper) {
        case 'M':
          final nx = next() + (relative ? x : 0);
          final ny = next() + (relative ? y : 0);
          path.moveTo(nx, ny);
          x = startX = nx;
          y = startY = ny;
          // Further pairs after a move are implicit line-tos.
          command = relative ? 'l' : 'L';
        case 'L':
          x = next() + (relative ? x : 0);
          y = next() + (relative ? y : 0);
          path.lineTo(x, y);
        case 'H':
          x = next() + (relative ? x : 0);
          path.lineTo(x, y);
        case 'V':
          y = next() + (relative ? y : 0);
          path.lineTo(x, y);
        case 'C':
          final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
          final x1 = next() + ox, y1 = next() + oy;
          final x2 = next() + ox, y2 = next() + oy;
          final nx = next() + ox, ny = next() + oy;
          path.cubicTo(x1, y1, x2, y2, nx, ny);
          lastControlX = x2;
          lastControlY = y2;
          x = nx;
          y = ny;
          cubic = true;
        case 'S':
          final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
          final x1 = lastWasCubic ? 2 * x - lastControlX : x;
          final y1 = lastWasCubic ? 2 * y - lastControlY : y;
          final x2 = next() + ox, y2 = next() + oy;
          final nx = next() + ox, ny = next() + oy;
          path.cubicTo(x1, y1, x2, y2, nx, ny);
          lastControlX = x2;
          lastControlY = y2;
          x = nx;
          y = ny;
          cubic = true;
        case 'Q':
          final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
          final x1 = next() + ox, y1 = next() + oy;
          final nx = next() + ox, ny = next() + oy;
          path.quadraticBezierTo(x1, y1, nx, ny);
          x = nx;
          y = ny;
        case 'A':
          final rx = next(), ry = next(), rotation = next();
          final large = next() != 0, sweep = next() != 0;
          final nx = next() + (relative ? x : 0);
          final ny = next() + (relative ? y : 0);
          path.arcToPoint(
            Offset(nx, ny),
            radius: Radius.elliptical(rx, ry),
            rotation: rotation * math.pi / 180,
            largeArc: large,
            clockwise: sweep,
          );
          x = nx;
          y = ny;
      }
      lastWasCubic = cubic;
    } while (isNumber() && upper != 'M');
  }
  return path;
}

final _pathCache = <PIconData, List<Path>>{};

/// A decorative icon. Wrap it in [Semantics] when it carries meaning.
class PIcon extends StatelessWidget {
  const PIcon(
    this.icon, {
    super.key,
    this.size = 20,
    this.color,
    this.strokeWidth = 1.8,
    this.fill,
  });

  final PIconData icon;
  final double size;
  final Color? color;
  final double strokeWidth;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final paths = _pathCache.putIfAbsent(
      icon,
      () => [for (final d in icon.paths) parseSvgPath(d)],
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _IconPainter(
            paths,
            color ?? DefaultTextStyle.of(context).style.color!,
            strokeWidth,
            fill,
          ),
        ),
      ),
    );
  }
}

final class _IconPainter extends CustomPainter {
  _IconPainter(this.paths, this.color, this.strokeWidth, this.fill);

  final List<Path> paths;
  final Color color;
  final double strokeWidth;
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.scale(scale);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final path in paths) {
      if (fill != null) canvas.drawPath(path, Paint()..color = fill!);
      canvas.drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.paths != paths ||
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.fill != fill;
}
