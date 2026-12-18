import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../engine/recipe.dart';
import '../../engine/styles/styles.dart' as registry;
import '../../l10n/app_localizations.dart';
import '../labels.dart';
import '../theme/tokens.dart';
import 'controls.dart' show PSelectionRing, PTapTarget, shortDuration;
import 'icons.dart';
import 'thumbnail_tile.dart';

/// A row of every style drawn from the same recipe, to change style with a
/// tap. Styles that are not built yet are shown off, with «Pronto», and never
/// asked for a thumbnail.
class StyleStrip extends StatefulWidget {
  const StyleStrip({
    super.key,
    required this.recipe,
    required this.recipeForStyle,
    required this.onSelected,
    this.enabled = true,
    this.styles,
    this.onViewAll,
  });

  final Recipe recipe;
  final Recipe Function(String id) recipeForStyle;
  final ValueChanged<String> onSelected;

  /// Off while something that uses the recipe is running.
  final bool enabled;

  /// «Ver todos», next to the title: opens the grid of every style. Without
  /// it the strip has no such button.
  final VoidCallback? onViewAll;

  /// The styles to offer, in order. The registry's by default.
  @visibleForTesting
  final List<registry.Style>? styles;

  @override
  State<StyleStrip> createState() => _StyleStripState();
}

class _StyleStripState extends State<StyleStrip> {
  static const _gap = 8.0;

  /// Room at both ends, so the ring around the first and the last style is
  /// not cut by the edge of the list.
  static const _pad = 4.0;
  final _scroll = ScrollController();
  final _entry = FocusNode(debugLabel: 'Style strip');
  final _nodes = <String, FocusNode>{};
  var _centered = false;

  /// Tab enters through [_entry] even when the selected style is offscreen.
  /// The arrows move focus between the individual choices.
  FocusNode _nodeOf(String id) =>
      _nodes.putIfAbsent(id, () => FocusNode(debugLabel: 'style $id'));

  List<registry.Style> get _styles =>
      widget.styles ?? registry.styles.values.toList();

  @override
  void dispose() {
    _scroll.dispose();
    _entry.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(StyleStrip old) {
    super.didUpdateWidget(old);
    if (old.recipe.style != widget.recipe.style) _centerSelected(animate: true);
  }

  /// Wide enough for the longest name, in the language and text size in use,
  /// so no label is cut.
  double _slot(BuildContext context) {
    final l10n = AppL10n.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final scale = scaler.scale(12) / 12;
    var widest = 0.0;
    for (final style in _styles) {
      final painter = TextPainter(
        text: TextSpan(
          text: styleLabel(l10n, style.id),
          style: styleNameStyle(selected: true, color: const Color(0xFF000000)),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return math.max(math.max(68.0, 66 * scale + 2), widest.ceilToDouble() + 4);
  }

  void _centerSelected({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final slot = _slot(context);
      final index = _styles.indexWhere((s) => s.id == widget.recipe.style);
      if (index < 0) return;
      final position = _scroll.position;
      final target =
          (_pad +
                  index * (slot + _gap) -
                  (position.viewportDimension - slot) / 2)
              .clamp(0.0, position.maxScrollExtent);
      if (animate && !MediaQuery.disableAnimationsOf(context)) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  /// Moves the keyboard focus to the style [step] places away (skipping the
  /// styles that are not available yet), or to the first (`-1`, [toEdge]) or the last
  /// (`1`, [toEdge]) one.
  void _moveFocus(int from, int step, {bool toEdge = false}) {
    if (!widget.enabled) return;
    final styles = _styles;
    final usable = [
      for (var i = 0; i < styles.length; i++)
        if (styles[i].available) i,
    ];
    if (usable.isEmpty) return;
    final int target;
    if (toEdge) {
      target = step < 0 ? usable.first : usable.last;
    } else {
      final at = usable.indexOf(from);
      final next = (at + step).clamp(0, usable.length - 1);
      target = usable[next];
    }
    if (target != from) _focusStyle(target);
  }

  void _focusStyle(int index) {
    final node = _nodeOf(_styles[index].id);
    void focus() {
      if (!mounted || !widget.enabled) return;
      node.requestFocus();
      final context = node.context;
      if (context != null && context.mounted) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: shortDuration(context),
        );
      }
    }

    if (_entry.descendants.contains(node)) {
      focus();
      return;
    }
    // Not built yet: bring its place into view first, then focus it.
    if (_scroll.hasClients) {
      final slot = _slot(context);
      final position = _scroll.position;
      _scroll.jumpTo(
        (_pad + index * (slot + _gap) - (position.viewportDimension - slot) / 2)
            .clamp(0.0, position.maxScrollExtent),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => focus());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final styles = _styles;
    final selected = styles.indexWhere((s) => s.id == widget.recipe.style);
    final entryIndex = selected >= 0 && styles[selected].available
        ? selected
        : styles.indexWhere((s) => s.available);
    final slot = _slot(context);
    if (!_centered) {
      _centered = true;
      _centerSelected(animate: false);
    }
    final name = styleLabel(l10n, widget.recipe.style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: PasteliaSpace.xs),
                    child: Text(
                      l10n.styleStripTitle,
                      style: PasteliaText.section(t),
                    ),
                  ),
                  if (selected >= 0)
                    Padding(
                      padding: const EdgeInsets.only(right: PasteliaSpace.xs),
                      child: Text(
                        l10n.styleStripPosition(
                          name,
                          selected + 1,
                          styles.length,
                        ),
                        style: PasteliaText.style(13, 20, 500, t.inkSecondary),
                      ),
                    ),
                ],
              ),
            ),
            if (widget.onViewAll != null)
              _ViewAll(
                label: l10n.allStylesAction,
                semanticsLabel: l10n.allStylesActionLabel,
                onPressed: widget.enabled ? widget.onViewAll : null,
              ),
          ],
        ),
        // The 48 dp of «Ver todos» already leave room under the title.
        SizedBox(height: widget.onViewAll == null ? 6 : 0),
        SizedBox(
          height:
              4 +
              68 +
              6 +
              16 * MediaQuery.textScalerOf(context).scale(12) / 12 +
              2,
          child: Stack(
            children: [
              Semantics(
                container: true,
                explicitChildNodes: true,
                label: l10n.styleStripLabel,
                child: Focus(
                  focusNode: _entry,
                  canRequestFocus: widget.enabled && entryIndex >= 0,
                  includeSemantics: false,
                  onFocusChange: (focused) {
                    // While a choice has focus, traversal must leave the strip
                    // in either direction without stopping on the entry again.
                    _entry.skipTraversal = focused;
                    if (_entry.hasPrimaryFocus && entryIndex >= 0) {
                      _focusStyle(entryIndex);
                    }
                  },
                  child: ListView.builder(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: _pad),
                    itemCount: styles.length,
                    itemExtent: slot + _gap,
                    addAutomaticKeepAlives: false,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(right: _gap, top: 4),
                      child: _StyleChoice(
                        style: styles[index],
                        recipe: styles[index].available
                            ? widget.recipeForStyle(styles[index].id)
                            : null,
                        selected: index == selected,
                        enabled: widget.enabled,
                        focusNode: _nodeOf(styles[index].id),
                        onTap: () => widget.onSelected(styles[index].id),
                        onMove: (step, {toEdge = false}) =>
                            _moveFocus(index, step, toEdge: toEdge),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: IgnorePointer(child: _Fade(t.surface, toRight: true)),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 18,
                child: IgnorePointer(child: _Fade(t.surface, toRight: false)),
              ),
            ],
          ),
        ),
        Row(
          children: [
            PIcon(PIcons.check, size: 14, color: t.inkSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(l10n.styleStripNote, style: PasteliaText.caption(t)),
            ),
          ],
        ),
      ],
    );
  }
}

/// «Ver todos»: a text button with a grid icon that opens every style at once.
class _ViewAll extends StatelessWidget {
  const _ViewAll({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return PTapTarget(
      label: semanticsLabel,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PasteliaSpace.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PIcon(PIcons.grid, size: 16, color: t.ink),
            const SizedBox(width: 6),
            Flexible(child: Text(label, style: PasteliaText.label(t))),
          ],
        ),
      ),
    );
  }
}

/// The name under a style, in the strip and in the grid of all styles.
TextStyle styleNameStyle({required bool selected, required Color color}) =>
    PasteliaText.style(12, 16, selected ? 700 : 500, color);

class _Fade extends StatelessWidget {
  const _Fade(this.color, {required this.toRight});

  final Color color;
  final bool toRight;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: toRight ? Alignment.centerLeft : Alignment.centerRight,
        end: toRight ? Alignment.centerRight : Alignment.centerLeft,
        colors: [color, color.withValues(alpha: 0)],
      ),
    ),
  );
}

class _StyleChoice extends StatefulWidget {
  const _StyleChoice({
    required this.style,
    required this.recipe,
    required this.selected,
    required this.enabled,
    required this.focusNode,
    required this.onTap,
    required this.onMove,
  });

  final registry.Style style;
  final Recipe? recipe;
  final bool selected;
  final bool enabled;
  final FocusNode focusNode;
  final VoidCallback onTap;

  /// Asks the strip to move the focus: `step` places, or to an end.
  final void Function(int step, {bool toEdge}) onMove;

  @override
  State<_StyleChoice> createState() => _StyleChoiceState();
}

class _StyleChoiceState extends State<_StyleChoice> {
  var _focused = false;

  registry.Style get style => widget.style;
  Recipe? get recipe => widget.recipe;
  bool get selected => widget.selected;
  bool get enabled => widget.enabled;
  VoidCallback get onTap => widget.onTap;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      onTap();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      final forward = (key == LogicalKeyboardKey.arrowRight) != rtl;
      widget.onMove(forward ? 1 : -1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      widget.onMove(-1, toEdge: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      widget.onMove(1, toEdge: true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final name = styleLabel(l10n, style.id);
    final available = style.available;
    final usable = available && enabled;
    final tile = SizedBox(
      width: 64,
      height: 68,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(PasteliaRadius.thumb),
            child: available
                // The thumbnail has the proportions of the screen; the tile
                // shows its middle, as in the mockup.
                ? OverflowBox(
                    minHeight: 139,
                    maxHeight: 139,
                    child: ThumbnailTile(
                      recipe: recipe!,
                      radius: PasteliaRadius.thumb,
                      semanticsLabel: name,
                    ),
                  )
                : ColoredBox(
                    color: t.placeholder,
                    child: Center(
                      child: Text(
                        l10n.styleSoon,
                        style: PasteliaText.style(11, 14, 600, t.inkSecondary),
                      ),
                    ),
                  ),
          ),
          // The keyboard focus is a thicker ring (and an underlined name
          // below), so it never reads as «selected».
          if (selected || _focused) PSelectionRing(width: _focused ? 3.5 : 2),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: usable,
      selected: selected,
      focusable: usable,
      focused: _focused,
      inMutuallyExclusiveGroup: true,
      label: available ? name : l10n.styleComingSoon(name),
      excludeSemantics: true,
      onTap: usable ? onTap : null,
      child: Focus(
        focusNode: widget.focusNode,
        canRequestFocus: usable,
        skipTraversal: true,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: usable ? onTap : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile,
              const SizedBox(height: 6),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style:
                    styleNameStyle(
                      selected: selected,
                      color: available ? t.ink : t.inkSecondary,
                    ).copyWith(
                      decoration: _focused ? TextDecoration.underline : null,
                      decorationThickness: 2,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
