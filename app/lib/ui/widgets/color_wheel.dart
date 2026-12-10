import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../engine/oklab.dart';
import '../../engine/user_color.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';

/// A color wheel drawn by hand, with no package. The angle is the hue and the
/// distance from the centre is the chroma, at a fixed lightness. Colors that
/// do not fit in sRGB are pulled in, as the engine does.
class ColorWheel extends StatelessWidget {
  const ColorWheel({
    super.key,
    required this.color,
    required this.onChanged,
    required this.semanticsLabel,
    this.size = 232,
  });

  /// The chosen color. Its lightness is the one the wheel is drawn at.
  final OkLch color;
  final ValueChanged<OkLch> onChanged;
  final String semanticsLabel;
  final double size;

  static const maxChroma = 0.20;
  static const _hueStep = 12.0;

  void _pick(Offset local) {
    final centre = Offset(size / 2, size / 2);
    final delta = local - centre;
    final radius = size / 2 - 4;
    final hue = (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 360) % 360;
    final chroma = (delta.distance / radius).clamp(0.0, 1.0) * maxChroma;
    onChanged(OkLch(color.l, chroma, hue));
  }

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final next = OkLch(color.l, color.c, (color.h + _hueStep) % 360);
    final previous = OkLch(color.l, color.c, (color.h - _hueStep + 360) % 360);
    return Semantics(
      label: semanticsLabel,
      // What the screen reader says now, and after each step.
      value: toHex(color),
      increasedValue: toHex(next),
      decreasedValue: toHex(previous),
      onIncrease: () => onChanged(next),
      onDecrease: () => onChanged(previous),
      child: ExcludeSemantics(
        // The wheel takes the touch as soon as it lands inside it. A pan
        // recognizer would lose a mostly vertical drag to the bottom sheet's
        // own vertical drag, which needs less slop to win the arena.
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _WheelTouchRecognizer:
                GestureRecognizerFactoryWithHandlers<_WheelTouchRecognizer>(
                  _WheelTouchRecognizer.new,
                  (recognizer) => recognizer.onTouch = _pick,
                ),
          },
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _WheelPainter(color.l)),
                ),
                CustomPaint(painter: _MarkerPainter(color, t.ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Claims a touch the moment it lands and reports where the finger is, on
/// the way down and for as long as it moves, with no slop to cross.
final class _WheelTouchRecognizer extends OneSequenceGestureRecognizer {
  _WheelTouchRecognizer({super.debugOwner, super.supportedDevices});

  ValueChanged<Offset>? onTouch;
  int? _pointer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
    onTouch?.call(event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      onTouch?.call(event.localPosition);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) => _pointer = null;

  @override
  String get debugDescription => 'color wheel touch';
}

final class _WheelPainter extends CustomPainter {
  _WheelPainter(this.lightness);

  final double lightness;

  static const _rings = 10;
  static const _sectors = 72;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - 4;
    final ringWidth = radius / _rings;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth + 0.6
      ..isAntiAlias = true;
    for (var ring = 0; ring < _rings; ring++) {
      final mid = (ring + 0.5) / _rings;
      final rect = Rect.fromCircle(
        center: centre,
        radius: (ring + 0.5) * ringWidth,
      );
      for (var sector = 0; sector < _sectors; sector++) {
        final hue = (sector + 0.5) * 360 / _sectors;
        paint.color = colorOf(
          OkLch(lightness, mid * ColorWheel.maxChroma, hue),
        );
        const sweep = 2 * math.pi / _sectors;
        canvas.drawArc(
          rect,
          sector * sweep - 0.004,
          sweep + 0.008,
          false,
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.lightness != lightness;
}

final class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.color, this.ink);

  final OkLch color;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - 4;
    final distance = (color.c / ColorWheel.maxChroma).clamp(0.0, 1.0) * radius;
    final angle = color.h * math.pi / 180;
    final at = centre + Offset(math.cos(angle), math.sin(angle)) * distance;
    canvas.drawCircle(
      at,
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      at,
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = ink,
    );
    canvas.drawCircle(at, 9, Paint()..color = colorOf(color));
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.color.l != color.l ||
      old.color.c != color.c ||
      old.color.h != color.h ||
      old.ink != ink;
}
