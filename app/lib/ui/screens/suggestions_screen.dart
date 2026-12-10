import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../engine/oklab.dart';
import '../../engine/recipe.dart';
import '../../engine/user_color.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/thumbnail_tile.dart';
import '../widgets/wallpaper_view.dart';

/// Five palettes built from one color, from the most to the least pastel. The
/// wallpaper behind shows the chosen one; «Usar» pops with its recipe.
class SuggestionsScreen extends StatefulWidget {
  const SuggestionsScreen({
    super.key,
    required this.recipe,
    required this.color,
  });

  final Recipe recipe;
  final OkLch color;

  @override
  State<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends State<SuggestionsScreen> {
  late final List<PaletteSuggestion> _suggestions = suggestFrom(widget.color);
  late final List<Recipe> _recipes = [
    for (final s in _suggestions)
      widget.recipe.copyWith(paletteOverride: s.colors),
  ];
  var _selected = 0;

  String _name(AppL10n l10n, Harmony harmony) => switch (harmony) {
    Harmony.mono => l10n.harmonyMono,
    Harmony.vecinos => l10n.harmonyNeighbors,
    Harmony.contrarioSuave => l10n.harmonySoftOpposite,
    Harmony.trio => l10n.harmonyTrio,
    Harmony.cuarteto => l10n.harmonyQuartet,
  };

  String _description(AppL10n l10n, Harmony harmony) => switch (harmony) {
    Harmony.mono => l10n.harmonyMonoDesc,
    Harmony.vecinos => l10n.harmonyNeighborsDesc,
    Harmony.contrarioSuave => l10n.harmonySoftOppositeDesc,
    Harmony.trio => l10n.harmonyTrioDesc,
    Harmony.cuarteto => l10n.harmonyQuartetDesc,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final current = _suggestions[_selected];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: wallpaperOverlayStyle,
      child: Scaffold(
        backgroundColor: t.placeholder,
        body: Stack(
          fit: StackFit.expand,
          children: [
            WallpaperView(recipe: _recipes[_selected]),
            Positioned(
              top: top,
              left: PasteliaSpace.edge,
              right: PasteliaSpace.edge,
              child: PScreenHeader(
                title: l10n.suggestionsTitle,
                onWallpaper: true,
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      PBottomCard.sideInset(context),
                      0,
                      PBottomCard.sideInset(context),
                      6,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PTag(
                        l10n.suggestionsPreviewTag(
                          _name(l10n, current.harmony),
                        ),
                      ),
                    ),
                  ),
                  PBottomCard(
                    maxHeightFactor: 0.8,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            PSwatch(colorOf(widget.color), size: 36, radius: 4),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.suggestionsFrom,
                                    style: PasteliaText.style(
                                      13,
                                      18,
                                      400,
                                      t.inkSecondary,
                                    ),
                                  ),
                                  Text(
                                    toHex(widget.color),
                                    style: PasteliaText.style(
                                      17,
                                      22,
                                      700,
                                      t.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PButton(
                              primary: false,
                              height: kMinTarget,
                              label: l10n.suggestionsChange,
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              PIcon(PIcons.sort, size: 16, color: t.ink),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.suggestionsOrder,
                                  style: PasteliaText.style(13, 20, 600, t.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (var i = 0; i < _suggestions.length; i++) ...[
                          if (i > 0) const SizedBox(height: PasteliaSpace.xs),
                          _SuggestionRow(
                            name: _name(l10n, _suggestions[i].harmony),
                            description: _description(
                              l10n,
                              _suggestions[i].harmony,
                            ),
                            recipe: _recipes[i],
                            colors: _suggestions[i].colors,
                            selected: i == _selected,
                            onSelect: () => setState(() => _selected = i),
                            onUse: () => Navigator.of(context).pop(_recipes[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.name,
    required this.description,
    required this.recipe,
    required this.colors,
    required this.selected,
    required this.onSelect,
    required this.onUse,
  });

  final String name;
  final String description;
  final Recipe recipe;
  final List<OkLch> colors;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final hexes = [for (final c in colors) toHex(c)];
    return Container(
      constraints: const BoxConstraints(minHeight: 96),
      decoration: BoxDecoration(
        color: selected ? t.selectedFill : null,
        borderRadius: BorderRadius.circular(PasteliaRadius.button),
        border: Border.all(
          color: selected ? t.ink : t.line,
          width: selected ? 2 : 1.5,
        ),
      ),
      child: Row(
        children: [
          // The row selects the palette for the wallpaper behind; the button
          // inside uses it.
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              selected: selected,
              label:
                  '$name. $description. '
                  '${l10n.swatchesLabel(hexes.join(', '))}',
              excludeSemantics: true,
              onTap: onSelect,
              child: InkWell(
                onTap: onSelect,
                borderRadius: BorderRadius.circular(PasteliaRadius.button),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 60,
                        height: 86,
                        child: ThumbnailTile(
                          recipe: recipe,
                          radius: PasteliaRadius.thumb,
                          semanticsLabel: name,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: PasteliaText.style(16, 20, 700, t.ink),
                            ),
                            Text(description, style: PasteliaText.small(t)),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                for (final color in colors)
                                  PSwatch(colorOf(color), size: 26, radius: 3),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 8),
            // As wide as its label needs (never under 72), so «Usar» stays on
            // one line whatever the language or the text size.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: IntrinsicWidth(
                child: PButton(
                  primary: selected,
                  height: kMinTarget,
                  label: l10n.useShort,
                  semanticsLabel: l10n.useSuggestion(name),
                  onPressed: onUse,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
