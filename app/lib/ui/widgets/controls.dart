import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Minimum touch target in logical pixels (48 dp, as Android recommends).
const kMinTarget = 48.0;

/// Short, interruptible animations that respect the system setting.
Duration shortDuration(BuildContext context, [int milliseconds = 160]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: milliseconds);

RoundedRectangleBorder _shape(
  double radius, [
  BorderSide side = BorderSide.none,
]) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(radius),
  side: side,
);

/// A rectangular tappable surface: ink ripple, semantics and a minimum size.
class _Tappable extends StatelessWidget {
  const _Tappable({
    required this.shape,
    required this.color,
    required this.onPressed,
    required this.child,
    this.label,
    this.hint,
    this.selected,
    this.minHeight = kMinTarget,
    this.minWidth = 0,
    this.excludeChildSemantics = false,
    this.inGroup = false,
  });

  final ShapeBorder shape;
  final Color color;
  final VoidCallback? onPressed;
  final Widget child;
  final String? label;
  final String? hint;
  final bool? selected;
  final double minHeight;
  final double minWidth;
  final bool excludeChildSemantics;
  final bool inGroup;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      selected: selected,
      inMutuallyExclusiveGroup: inGroup ? true : null,
      label: label,
      hint: hint,
      excludeSemantics: excludeChildSemantics,
      // The node that screen readers find has to carry the tap itself.
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight, minWidth: minWidth),
        child: Material(
          color: color,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(customBorder: shape, onTap: onPressed, child: child),
        ),
      ),
    );
  }
}

/// A bare tappable area with the system radius and a [kMinTarget] square at
/// least, for content that is not a button by itself (a row of swatches, a
/// text link). It is dimmed while [onPressed] is null and reads to screen
/// readers as one button named [label].
class PTapTarget extends StatelessWidget {
  const PTapTarget({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.hint,
  });

  final String label;
  final String? hint;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? 0.45 : 1,
    child: _Tappable(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PasteliaRadius.chip),
      ),
      color: Colors.transparent,
      onPressed: onPressed,
      label: label,
      hint: hint,
      excludeChildSemantics: true,
      minWidth: kMinTarget,
      child: child,
    ),
  );
}

/// The ink outline around the style that is chosen, drawn 4 dp outside the
/// tile it is stacked on. Used in the strip of the detail and in the grid of
/// all styles, so both mark the choice alike. Place it in a [Stack] with
/// clipping off; [width] grows for the keyboard focus.
class PSelectionRing extends StatelessWidget {
  const PSelectionRing({super.key, this.width = 2});

  static const outset = 4.0;

  final double width;

  @override
  Widget build(BuildContext context) => Positioned(
    left: -outset,
    right: -outset,
    top: -outset,
    bottom: -outset,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(
            color: PasteliaTokens.of(context).ink,
            width: width,
          ),
          borderRadius: BorderRadius.circular(PasteliaRadius.chip),
        ),
      ),
    ),
  );
}

enum PIconButtonStyle {
  /// Cream, for buttons that float over a wallpaper.
  surface,

  /// Cream with a thin line, for buttons on a page of the app.
  page,

  /// Transparent with an ink border, inside the cream card.
  outline,

  /// Ink fill, for a toggle that is on.
  inverted,
}

/// A square icon button (48 px) with small corners.
class PIconButton extends StatelessWidget {
  const PIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.style = PIconButtonStyle.surface,
    this.fill,
    this.iconColor,
    this.size = kMinTarget,
    this.iconSize = 22,
    this.selected,
    this.busy = false,
  });

  final PIconData icon;
  final String label;
  final VoidCallback? onPressed;
  final PIconButtonStyle style;

  /// Shows a spinner instead of the icon while the action runs.
  final bool busy;

  /// Fills the icon, such as the heart of a favorite.
  final Color? fill;
  final Color? iconColor;
  final double size;
  final double iconSize;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final (color, side, ink) = switch (style) {
      PIconButtonStyle.surface => (t.surface, BorderSide.none, t.ink),
      PIconButtonStyle.page => (t.surface, BorderSide(color: t.line), t.ink),
      PIconButtonStyle.outline => (
        Colors.transparent,
        BorderSide(color: t.ink, width: 1.5),
        t.ink,
      ),
      PIconButtonStyle.inverted => (t.primary, BorderSide.none, t.onPrimary),
    };
    return Opacity(
      opacity: onPressed == null && !busy ? 0.45 : 1,
      child: SizedBox.square(
        dimension: size,
        child: _Tappable(
          shape: _shape(PasteliaRadius.button, side),
          color: color,
          onPressed: busy ? null : onPressed,
          label: label,
          selected: selected,
          minHeight: size,
          minWidth: size,
          excludeChildSemantics: true,
          child: Center(
            child: busy
                ? SizedBox.square(
                    dimension: iconSize - 2,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: ink,
                    ),
                  )
                : PIcon(
                    icon,
                    size: iconSize,
                    color: iconColor ?? ink,
                    fill: fill,
                  ),
          ),
        ),
      ),
    );
  }
}

/// A rectangular text button. [height] 44 for secondary actions and 52 for the
/// main one of a card.
class PButton extends StatelessWidget {
  const PButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.busy = false,
    this.icon,
    this.trailing,
    this.height = 52,
    this.selected,
    this.semanticsLabel,
    this.semanticsHint,
    this.maxLines,
  });

  final String label;
  final VoidCallback? onPressed;

  /// Lines the label may take before it ends in an ellipsis; unlimited when
  /// null.
  final int? maxLines;

  /// Ink fill when true, a thin ink outline when false.
  final bool primary;
  final bool busy;
  final PIconData? icon;

  /// An icon after the label, such as the arrow of a menu button.
  final PIconData? trailing;
  final double height;
  final bool? selected;

  /// Replaces the label for screen readers, when it says more than the text.
  final String? semanticsLabel;

  /// What a screen reader adds after the name: what the button will do.
  final String? semanticsHint;

  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
  static const _iconSize = 20.0;
  static const _trailingSize = 18.0;

  TextStyle _textStyle(Color color) =>
      PasteliaText.style(height > 48 ? 16 : 15, 20, 600, color);

  /// The width the button needs to show its label on one line, with padding,
  /// icons and gaps, at the current text scale. A row of buttons uses it to
  /// decide whether they fit side by side or have to stack.
  double naturalWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        // As the label's own Text resolves it: the button's Material gives
        // it the theme's body style, with its letter spacing, under ours.
        style: DefaultTextStyle.of(context).style
            .merge(Theme.of(context).textTheme.bodyMedium)
            .merge(_textStyle(const Color(0xFF000000))),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final text = painter.width;
    painter.dispose();
    return _padding.horizontal +
        text +
        (busy || icon != null ? _iconSize + PasteliaSpace.xs : 0) +
        (trailing != null ? PasteliaSpace.xs + _trailingSize : 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final enabled = onPressed != null && !busy;
    final foreground = primary ? t.onPrimary : t.ink;
    final child = Padding(
      padding: _padding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: foreground,
              ),
            ),
            const SizedBox(width: 10),
          ] else if (icon != null) ...[
            PIcon(icon!, size: _iconSize, color: foreground),
            const SizedBox(width: PasteliaSpace.xs),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: _textStyle(foreground),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: PasteliaSpace.xs),
            PIcon(trailing!, size: _trailingSize, color: foreground),
          ],
        ],
      ),
    );
    return Opacity(
      opacity: !enabled && !busy ? 0.45 : 1,
      child: _Tappable(
        shape: _shape(
          PasteliaRadius.button,
          primary ? BorderSide.none : BorderSide(color: t.ink, width: 1.5),
        ),
        color: primary ? t.primary : Colors.transparent,
        onPressed: enabled ? onPressed : null,
        selected: selected,
        // The button itself carries the name (the node is a container, so the
        // label would otherwise sit on a child node: QA 1.3.0, F9).
        label: semanticsLabel ?? label,
        hint: semanticsHint,
        excludeChildSemantics: true,
        minHeight: height,
        child: Center(child: child),
      ),
    );
  }
}

/// Two [PButton]s side by side, or one above the other.
///
/// They sit side by side only when both labels fit whole on one line at the
/// current width and text scale, so a word never breaks and a short button
/// never wraps: equal halves when each half is wide enough, otherwise each one
/// takes its label's share of the row. When even that does not fit, and with
/// large system text, they stack.
class PButtonPair extends StatelessWidget {
  const PButtonPair({super.key, required this.first, required this.second});

  final PButton first;
  final PButton second;

  /// Largest text scale, measured on a 15 px label, that still allows two
  /// buttons in a row.
  static const _maxInlineLabel = 17.5;

  static const _gap = PasteliaSpace.xs;

  /// The width two buttons share in a row of [width], with one pixel of slack
  /// for rounding of the text widths.
  static double _room(double width) => width - _gap - 1;

  /// Whether [first] and [second] sit side by side in [width].
  static bool fits(
    BuildContext context,
    double width,
    PButton first,
    PButton second,
  ) =>
      MediaQuery.textScalerOf(context).scale(15) <= _maxInlineLabel &&
      first.naturalWidth(context) + second.naturalWidth(context) <=
          _room(width);

  @override
  Widget build(BuildContext context) {
    const gap = _gap;
    return LayoutBuilder(
      builder: (context, constraints) {
        final a = first.naturalWidth(context);
        final b = second.naturalWidth(context);
        final room = _room(constraints.maxWidth);
        final inline = fits(context, constraints.maxWidth, first, second);
        if (!inline) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              first,
              const SizedBox(height: gap),
              second,
            ],
          );
        }
        final equal = math.max(a, b) * 2 <= room;
        return Row(
          children: [
            Expanded(flex: equal ? 1 : a.ceil(), child: first),
            const SizedBox(width: gap),
            Expanded(flex: equal ? 1 : b.ceil(), child: second),
          ],
        );
      },
    );
  }
}

/// A group of equal outlined buttons where one is on, such as «Aplicar en».
class PSegmented<T> extends StatelessWidget {
  const PSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.groupLabel,
  });

  final List<({T value, String label})> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final String? groupLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: groupLabel,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: PasteliaSpace.xs),
            Expanded(
              child: _Segment(
                label: options[i].label,
                selected: options[i].value == value,
                onPressed: onChanged == null
                    ? null
                    : () => onChanged!(options[i].value),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: _Tappable(
        shape: _shape(
          PasteliaRadius.button,
          selected ? BorderSide.none : BorderSide(color: t.ink, width: 1.5),
        ),
        color: selected ? t.primary : Colors.transparent,
        onPressed: onPressed,
        selected: selected,
        inGroup: true,
        label: label,
        excludeChildSemantics: true,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: PasteliaText.style(
                14,
                18,
                600,
                selected ? t.onPrimary : t.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A square checkbox-like mark for a row that is chosen.
class PCheckMark extends StatelessWidget {
  const PCheckMark({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: selected ? t.primary : null,
        borderRadius: BorderRadius.circular(PasteliaRadius.chip),
        border: selected ? null : Border.all(color: t.ink, width: 1.5),
      ),
      alignment: Alignment.center,
      child: selected
          ? PIcon(PIcons.check, size: 16, color: t.onPrimary, strokeWidth: 2.6)
          : null,
    );
  }
}

/// The cream card of the design. It floats 12 px from the edges of the screen
/// over a wallpaper, and holds the interface.
class PCard extends StatelessWidget {
  const PCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.bordered = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(PasteliaRadius.card),
        border: bordered ? Border.all(color: t.line) : null,
      ),
      child: child,
    );
  }
}

/// A [PCard] pinned to the bottom of a wallpaper screen. It scrolls inside
/// when the content is taller than [maxHeightFactor] of the screen, so large
/// system text never cuts anything.
class PBottomCard extends StatelessWidget {
  const PBottomCard({
    super.key,
    required this.child,
    this.maxHeightFactor = 0.82,
    this.reserveTop = 0,
    this.atEnd = false,
    this.footer,
  });

  final Widget child;

  /// Stays in view under the part that scrolls, for the main action of the
  /// card. On a card too short to spare the room it scrolls with the rest.
  final Widget? footer;

  /// The shortest card, at the default text size, that keeps [footer] fixed.
  static const _minFixedFooter = 340.0;

  final double maxHeightFactor;

  /// Pins the card to the right edge instead of centering it, for a wide
  /// landscape screen where the wallpaper keeps the rest.
  final bool atEnd;

  /// Space from the top of the screen that the card never takes, for what the
  /// screen shows above it (buttons, a notice).
  final double reserveTop;

  /// The margin the centered card leaves on each side: [PasteliaSpace.edge],
  /// or more on a tablet or a wide window, where it keeps a phone's width.
  /// What sits next to the card uses it too, to line up with its edges.
  static double sideInset(BuildContext context) => math.max(
    PasteliaSpace.edge,
    (MediaQuery.sizeOf(context).width - 520) / 2,
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = PasteliaSpace.edge + media.padding.bottom;
    final side = sideInset(context);
    final start = atEnd
        ? math.max(
            PasteliaSpace.edge,
            media.size.width - 440 - PasteliaSpace.edge,
          )
        : side;
    final maxHeight = math.max(
      0.0,
      math.min(
        (media.size.height - media.padding.top) * maxHeightFactor,
        media.size.height - reserveTop,
      ),
    );
    final footer = this.footer;
    final fixed =
        footer != null && maxHeight >= media.textScaler.scale(_minFixedFooter);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        start,
        0,
        atEnd ? PasteliaSpace.edge : side,
        bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: PCard(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, fixed ? 0 : 14),
                  child: footer == null || fixed
                      ? child
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            child,
                            const SizedBox(height: PasteliaSpace.sm),
                            footer,
                          ],
                        ),
                ),
              ),
              if (fixed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    14,
                    PasteliaSpace.sm,
                    14,
                    14,
                  ),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The app name or a screen title in a cream tag, next to the top buttons.
class PTitleCard extends StatelessWidget {
  const PTitleCard(
    this.text, {
    super.key,
    this.bordered = false,
    this.oneLine = false,
  });

  final String text;
  final bool bordered;

  /// For a name that must never break mid-word, such as «Pastelia»: the card
  /// is as wide as the name and no wider than the room it is given, the name
  /// stays on one line and, with huge text, shrinks to fit (QA 1.3.0, F2).
  /// Off, the text wraps like any title and the card takes the whole width.
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    if (oneLine) {
      return Semantics(
        header: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(PasteliaRadius.button),
            border: bordered ? Border.all(color: t.line) : null,
          ),
          child: ConstrainedBox(
            // The 48 dp of the card, less the padding above and below.
            constraints: const BoxConstraints(minHeight: kMinTarget - 12),
            child: Center(
              widthFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  style: PasteliaText.brand(t),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      header: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: kMinTarget),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(PasteliaRadius.button),
          border: bordered ? Border.all(color: t.line) : null,
        ),
        alignment: Alignment.centerLeft,
        child: Text(text, style: PasteliaText.brand(t)),
      ),
    );
  }
}

/// A dark tag over a preview wallpaper, such as «Vista previa · 3 colores».
class PTag extends StatelessWidget {
  const PTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      label: text,
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: t.overlayTag,
          borderRadius: BorderRadius.circular(PasteliaRadius.chip),
        ),
        // As wide as its text, and the text centered in the height.
        child: Center(
          widthFactor: 1,
          child: Text(
            text,
            style: PasteliaText.style(13, 18, 600, t.onOverlayTag),
          ),
        ),
      ),
    );
  }
}

/// Covers the status bar with the page color, so content that scrolls up
/// does not run under the clock and the battery icons.
class PStatusScrim extends StatelessWidget {
  const PStatusScrim({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(child: child),
        if (top > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: ExcludeSemantics(
              child: ColoredBox(color: PasteliaTokens.of(context).page),
            ),
          ),
      ],
    );
  }
}

/// Back button and title tag. On a wallpaper the buttons are plain cream; on a
/// page of the app they carry a thin line.
class PScreenHeader extends StatelessWidget {
  const PScreenHeader({
    super.key,
    required this.title,
    this.onWallpaper = false,
  });

  final String title;
  final bool onWallpaper;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        PIconButton(
          icon: PIcons.back,
          label: AppL10n.of(context).back,
          style: onWallpaper ? PIconButtonStyle.surface : PIconButtonStyle.page,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: PasteliaSpace.xs),
        Flexible(child: PTitleCard(title, bordered: !onWallpaper)),
      ],
    );
  }
}

/// Section label of the pages of the app.
class PSectionTitle extends StatelessWidget {
  const PSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: PasteliaText.section(PasteliaTokens.of(context))),
  );
}

/// A one-line status message: success or problem, announced to screen readers.
class PStatusLine extends StatelessWidget {
  const PStatusLine({super.key, required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final color = isError ? Theme.of(context).colorScheme.error : t.ink;
    return Semantics(
      liveRegion: true,
      container: true,
      label: message,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: PIcon(
              isError ? PIcons.alert : PIcons.check,
              size: 18,
              color: color,
              strokeWidth: 2.2,
            ),
          ),
          const SizedBox(width: PasteliaSpace.xs),
          Expanded(
            child: Text(message, style: PasteliaText.style(13, 19, 500, color)),
          ),
        ],
      ),
    );
  }
}

/// A short fade between screens, instant with reduced animations.
Route<T> fadeRoute<T>(WidgetBuilder builder, {RouteSettings? settings}) =>
    PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      transitionsBuilder: (context, animation, _, child) =>
          MediaQuery.disableAnimationsOf(context)
          ? child
          : FadeTransition(opacity: animation, child: child),
    );

/// Shows [child] in a cream card pinned to the bottom, over the current
/// screen, and returns what it pops.
Future<T?> showPastelSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: false,
  backgroundColor: Colors.transparent,
  barrierColor: const Color(0x66231B2E),
  builder: (context) => Align(
    alignment: Alignment.bottomCenter,
    child: PBottomCard(maxHeightFactor: 0.9, child: builder(context)),
  ),
);

class PCardGroup extends StatelessWidget {
  const PCardGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            PSectionTitle(title),
            const SizedBox(height: PasteliaSpace.xs),
          ],
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(PasteliaRadius.card),
              border: Border.all(color: t.line),
            ),
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: t.line),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PRadioRow extends StatelessWidget {
  const PRadioRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.description,
  });

  final String label;
  final String? description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: description == null ? label : '$label, $description',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? t.selectedFill : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: PasteliaText.style(
                            16,
                            22,
                            selected ? 700 : 500,
                            t.ink,
                          ),
                        ),
                        if (description != null)
                          Text(description!, style: PasteliaText.caption(t)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  PCheckMark(selected: selected),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chip with a checkbox, for a set of options where several are on. It is
/// filled while [checked]. Without [onTap] it keeps its state and does not
/// answer, dimmed, and [hint] says why to a screen reader.
class PCheckChip extends StatelessWidget {
  const PCheckChip({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
    this.hint,
  });

  final String label;
  final bool checked;
  final VoidCallback? onTap;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final enabled = onTap != null;
    final ink = checked ? t.onPrimary : t.ink;
    final shape = _shape(
      PasteliaRadius.chip,
      checked ? BorderSide.none : BorderSide(color: t.ink, width: 1.5),
    );
    return Semantics(
      container: true,
      button: true,
      checked: checked,
      enabled: enabled,
      label: label,
      hint: hint,
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinTarget),
          child: Material(
            color: checked ? t.primary : Colors.transparent,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: ink, width: 1.5),
                      ),
                      alignment: Alignment.center,
                      child: checked
                          ? PIcon(
                              PIcons.check,
                              size: 12,
                              color: ink,
                              strokeWidth: 2.6,
                            )
                          : null,
                    ),
                    const SizedBox(width: PasteliaSpace.xs),
                    Flexible(
                      child: Text(
                        label,
                        style: PasteliaText.style(
                          14,
                          18,
                          checked ? 700 : 600,
                          ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small square color sample, with a hairline so pale colors keep a shape.
class PSwatch extends StatelessWidget {
  const PSwatch(this.color, {super.key, this.size = 12, this.radius = 2});

  final Color color;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: PasteliaTokens.of(context).wallpaperEdge,
            width: 1,
          ),
        ),
      ),
    );
  }
}

/// A rectangular choice for a filter: an outlined box that fills with ink when
/// chosen. [note] marks one that is not available yet, such as «Pronto».
class PChoiceChip extends StatelessWidget {
  const PChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.dot,
    this.note,
    this.semanticsLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final Color? dot;
  final String? note;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final enabled = onPressed != null;
    final ink = selected ? t.onPrimary : (enabled ? t.ink : t.inkSecondary);
    return _Tappable(
      shape: _shape(
        PasteliaRadius.chip,
        selected
            ? BorderSide.none
            : BorderSide(color: enabled ? t.ink : t.line, width: 1.5),
      ),
      color: selected ? t.primary : Colors.transparent,
      onPressed: onPressed,
      selected: selected,
      label: semanticsLabel ?? label,
      excludeChildSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot != null) ...[
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: dot,
                  borderRadius: BorderRadius.circular(2),
                  border: Border.all(
                    color: selected ? t.onPrimary : t.ink,
                    width: 1,
                  ),
                ),
              ),
              const SizedBox(width: PasteliaSpace.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: PasteliaText.style(14, 18, selected ? 700 : 600, ink),
              ),
            ),
            if (note != null) ...[
              const SizedBox(width: 6),
              Text(note!, style: PasteliaText.style(11, 15, 500, ink)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A small square tile that holds an icon, for rows and lists.
class PIconTile extends StatelessWidget {
  const PIconTile(this.icon, {super.key, this.size = 40, this.iconSize = 20});

  final PIconData icon;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t.selectedFill,
        borderRadius: BorderRadius.circular(PasteliaRadius.button),
      ),
      alignment: Alignment.center,
      child: PIcon(icon, size: iconSize, color: t.ink),
    );
  }
}
