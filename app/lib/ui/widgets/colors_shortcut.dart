import 'package:flutter/material.dart';

import '../../engine/oklab.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import 'controls.dart';
import 'icons.dart';

/// The palette swatches of a wallpaper, as a shortcut to «Tus colores».
/// A [PTapTarget] ([kMinTarget] square at least); the layers icon is the same
/// one the Retocar tab uses for it, so the swatches read as something to press
/// and not as decoration.
class ColorsShortcut extends StatelessWidget {
  const ColorsShortcut({
    super.key,
    required this.colors,
    required this.label,
    required this.onPressed,
    this.hint,
  });

  final List<OkLch> colors;

  /// What a screen reader says: the name of the control.
  final String label;

  /// What it adds: what happens on a tap.
  final String? hint;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return PTapTarget(
      label: label,
      hint: hint,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final color in colors) ...[
              PSwatch(colorOf(color)),
              const SizedBox(width: 3),
            ],
            const SizedBox(width: 3),
            PIcon(PIcons.layers, size: 16, color: t.ink),
          ],
        ),
      ),
    );
  }
}
