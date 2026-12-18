import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/oklab.dart';
import '../../engine/recipe.dart';
import '../../engine/styles/styles.dart' as registry;
import '../../l10n/app_localizations.dart';
import '../labels.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/style_strip.dart' show styleNameStyle;
import '../widgets/thumbnail_tile.dart';

/// «Ver todos»: every available style drawn with the colors and the seed of
/// the wallpaper being edited, in a grid of tall thumbnails. It changes
/// nothing by itself: it pops with the id of the style that was tapped, or
/// with nothing when it is closed, and the detail decides what to do.
///
/// The grid is lazy. A thumbnail is only asked for when its tile is about to
/// be seen, and the request is cancelled when the tile scrolls away, so the
/// few renders [ThumbnailService] allows at once go to what is on screen.
class AllStylesScreen extends StatelessWidget {
  const AllStylesScreen({
    super.key,
    required this.recipe,
    required this.colors,
    required this.recipeForStyle,
    this.styles,
  });

  /// The recipe on screen in the detail: its style gets the mark.
  final Recipe recipe;

  /// The swatches the detail shows in its header.
  final List<OkLch> colors;
  final Recipe Function(String id) recipeForStyle;

  /// The styles to offer, in order. The available ones of the registry by
  /// default: a style that is not built yet has nothing to draw.
  @visibleForTesting
  final List<registry.Style>? styles;

  /// The thumbnails keep the proportions the favorites grid uses.
  static const _thumbnailRatio = 226 / 111;
  static const _gap = PasteliaSpace.xs;
  static const _labelGap = 6.0;

  /// From this text scale on the grid has two columns, not three.
  static const _largeText = 1.3;

  List<registry.Style> get _available =>
      (styles ?? registry.styles.values.toList())
          .where((style) => style.available)
          .toList(growable: false);

  /// Wide enough for the longest style name at the current text size.
  static double _widestLabel(
    BuildContext context,
    AppL10n l10n,
    Iterable<registry.Style> styles,
  ) {
    final t = PasteliaTokens.of(context);
    var widest = 0.0;
    for (final style in styles) {
      final painter = TextPainter(
        text: TextSpan(
          text: styleLabel(l10n, style.id),
          style: styleNameStyle(selected: true, color: t.ink),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return widest;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final scaler = MediaQuery.textScalerOf(context);
    final available = _available;
    const margin = PasteliaSpace.lg;
    return PStatusScrim(
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(margin, top, margin, 0),
              sliver: SliverList.list(
                children: [
                  PScreenHeader(title: l10n.allStylesTitle),
                  const SizedBox(height: 14),
                  _ColorsLine(colors: colors, label: l10n.allStylesColors),
                  const SizedBox(height: 14),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: margin),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  var columns = scaler.scale(12) / 12 >= _largeText ? 2 : 3;
                  // A name never breaks or is cut: two columns also when
                  // the longest one does not fit in a third of the width.
                  if (columns == 3 &&
                      _widestLabel(context, l10n, available) >
                          (width - 2 * _gap) / 3) {
                    columns = 2;
                  }
                  final tile = (width - (columns - 1) * _gap) / columns;
                  final label = _labelGap + scaler.scale(16);
                  return SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: PasteliaSpace.sm,
                      crossAxisSpacing: _gap,
                      mainAxisExtent: tile * _thumbnailRatio + label,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final style = available[index];
                      return _StyleTile(
                        // A new id is a new tile, with its own request.
                        key: ValueKey(style.id),
                        id: style.id,
                        recipe: style.id == recipe.style
                            ? recipe
                            : recipeForStyle(style.id),
                        selected: style.id == recipe.style,
                        onTap: () => Navigator.of(context).pop(style.id),
                      );
                    }, childCount: available.length),
                  );
                },
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                margin,
                PasteliaSpace.sm,
                margin,
                media.padding.bottom + PasteliaSpace.xl,
              ),
              sliver: SliverToBoxAdapter(
                child: Text(l10n.allStylesNote, style: PasteliaText.caption(t)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The swatches of the recipe and what the grid is about.
class _ColorsLine extends StatelessWidget {
  const _ColorsLine({required this.colors, required this.label});

  final List<OkLch> colors;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Row(
        children: [
          for (final color in colors) ...[
            PSwatch(colorOf(color), size: 16),
            const SizedBox(width: 4),
          ],
          const SizedBox(width: PasteliaSpace.xs),
          Flexible(child: Text(label, style: PasteliaText.label(t))),
        ],
      ),
    );
  }
}

class _StyleTile extends StatelessWidget {
  const _StyleTile({
    super.key,
    required this.id,
    required this.recipe,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final Recipe recipe;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final name = styleLabel(l10n, id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ThumbnailTile(
                recipe: recipe,
                radius: PasteliaRadius.chip,
                semanticsLabel: name,
                selected: selected,
                onTap: onTap,
              ),
              // The chosen one is outlined as in the strip of the detail.
              if (selected) const PSelectionRing(),
            ],
          ),
        ),
        const SizedBox(height: AllStylesScreen._labelGap),
        // The tile already says its name to screen readers.
        ExcludeSemantics(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: styleNameStyle(selected: selected, color: t.ink),
          ),
        ),
      ],
    );
  }
}
