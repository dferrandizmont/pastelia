import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A dashed rounded border, for the empty slots of the mockups.
class DashedBorder extends Decoration {
  const DashedBorder(this.color, {required this.radius, this.width = 1.5});

  final Color color;
  final double radius;
  final double width;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedBorderPainter(color, radius, width);
}

class _DashedBorderPainter extends BoxPainter {
  _DashedBorderPainter(this.color, this.radius, this.width);

  final Color color;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final rect = (offset & size).deflate(width / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.butt;
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 9) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + 5, metric.length)),
          paint,
        );
      }
    }
  }
}
