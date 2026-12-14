import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../catalog/catalog.dart';
import '../../catalog/color_family.dart';
import '../../data/settings_store.dart';
import '../../engine/palette.dart';
import '../../engine/recipe.dart';
import '../../engine/styles/styles.dart' as registry;
import '../../l10n/app_localizations.dart';
import '../labels.dart';
import '../theme/app_theme.dart';
import '../theme/color_utils.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/thumbnail_tile.dart';
import '../widgets/wallpaper_view.dart';
import 'detail_screen.dart';
import 'favorites_screen.dart';
import 'settings_screen.dart';

/// Bounded LRU cache for recipes computed by [Catalog.recipeAt].
@visibleForTesting
final class GalleryRecipeCache {
  GalleryRecipeCache({this.capacity = defaultCapacity}) {
    RangeError.checkValueInInterval(capacity, 1, 1 << 20, 'capacity');
  }

  static const defaultCapacity = 128;

  final int capacity;
  final _entries = <int, Recipe>{};

  int get length => _entries.length;
  Iterable<int> get keys => _entries.keys;

  bool containsKey(int index) => _entries.containsKey(index);

  Recipe getOrPut(int index, Recipe Function() create) {
    final existing = _entries.remove(index);
    if (existing != null) {
      _entries[index] = existing;
      return existing;
    }
    final recipe = create();
    while (_entries.length >= capacity) {
      _entries.remove(_entries.keys.first);
    }
    _entries[index] = recipe;
    return recipe;
  }

  void clear() => _entries.clear();
}

/// The wallpaper fills the screen and a cream card at the bottom browses an
/// endless strip of thumbnails. Opening one goes to the detail.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, this.random, this.recipeCache});

  final math.Random? random;

  @visibleForTesting
  final GalleryRecipeCache? recipeCache;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  static const _slot = 50.0;
  // Keep the 50 px steps exact and the thumbnail semantics indices in range.
  static const _maxIndex = 1 << 30;

  late final ScrollController _strip;
  late final GalleryRecipeCache _recipes =
      widget.recipeCache ?? GalleryRecipeCache();
  ColorFamily? _family;
  String? _style;
  var _index = 0;
  SettingsStore? _settings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settings != null) return;
    final settings = AppScope.of(context).settings;
    final position = settings.value.galleryPosition;
    _settings = settings;
    _family = position.family;
    if (position.style == null || Catalog.styles.contains(position.style)) {
      _style = position.style;
      _index = _restoreIndex(position);
    }
    _strip = ScrollController(
      initialScrollOffset: _index * _slot,
      keepScrollOffset: false,
    );
    if (position.code == null) unawaited(_savePosition(legacy: position));
  }

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  Recipe _recipeAt(int index) => _recipes.getOrPut(
    index,
    () =>
        AppScope.of(context).catalog
            .recipeAt(index, style: _style, family: _family),
  );

  int _restoreIndex(GalleryPosition position) {
    final index = position.index;
    if (index < 0 || index > _maxIndex) return 0;
    final code = position.code;
    if (code == null || _recipeAt(index).toCode() == code) return index;
    final Recipe recipe;
    try {
      recipe = Recipe.fromCode(code);
    } on FormatException {
      return 0;
    } on ArgumentError {
      return 0;
    }
    final restored = AppScope.of(context).catalog
        .findNearby(recipe, index, style: _style, family: _family);
    return restored != null && restored <= _maxIndex ? restored : 0;
  }

  void _select(int index) {
    if (index < 0 || index > _maxIndex || index == _index) return;
    setState(() => _index = index);
    unawaited(_savePosition());
    if (!_strip.hasClients) return;
    final duration = shortDuration(context, 240);
    // A zero duration (reduced motion) is not a valid animation: jump.
    if (duration == Duration.zero) {
      _strip.jumpTo(index * _slot);
      return;
    }
    _strip.animateTo(
      index * _slot,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
  }

  void _filter({required ColorFamily? family, required String? style}) {
    if (family == _family && style == _style) return;
    setState(() {
      _family = family;
      _style = style;
      _index = 0;
      _recipes.clear();
    });
    unawaited(_savePosition());
    if (_strip.hasClients) _strip.jumpTo(0);
  }

  Future<void> _savePosition({GalleryPosition? legacy}) async {
    final position = (
      index: _index,
      style: _style,
      family: _family,
      code: _recipeAt(_index).toCode(),
    );
    try {
      await _settings!.update((settings) {
        final current = settings.galleryPosition;
        if (current == position || (legacy != null && current != legacy)) {
          return settings;
        }
        return settings.copyWith(galleryPosition: position);
      });
    } on Exception {
      // Browsing still works if settings cannot be written.
    } on StateError {
      // The settings store can be read-only.
    }
  }

  void _open(Recipe recipe) {
    PaletteFamily? catalogFamily;
    if (recipe.paletteOverride != null) {
      catalogFamily = colorFamilyOf(recipe) == ColorFamily.terrosa
          ? PaletteFamily.terrosa
          : PaletteFamily.pastel;
    }
    DetailScreen.open(context, recipe, catalogPaletteFamily: catalogFamily);
  }

  /// Horizontal travel of the drag in progress.
  var _dragDx = 0.0;

  /// A quick flick changes the wallpaper. A slow drag does too once it has
  /// crossed a quarter of the width.
  void _swiped(double velocity, double width) {
    final dx = _dragDx;
    _dragDx = 0;
    final forward =
        velocity < -250 || (velocity.abs() <= 250 && dx < -width / 4);
    final back = velocity > 250 || (velocity.abs() <= 250 && dx > width / 4);
    if (forward) _select(_index + 1);
    if (back) _select(_index - 1);
  }

  void _surprise() {
    final catalog = AppScope.of(context).catalog;
    final index = catalog.randomIndex(
      widget.random ?? math.Random.secure(),
      style: _style,
      family: _family,
    );
    _open(catalog.recipeAt(index, style: _style, family: _family));
  }

  Future<void> _showFilter() => showPastelSheet<void>(
    context,
    builder: (context) => _FilterSheet(
      style: _style,
      family: _family,
      onChanged: (style, family) => _filter(family: family, style: style),
    ),
  );

  String _filterLabel(AppL10n l10n) {
    final parts = [
      if (_style != null) styleLabel(l10n, _style!),
      if (_family != null) familyLabel(l10n, _family!),
    ];
    return parts.isEmpty ? l10n.filterAll : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final recipe = _recipeAt(_index);
    final family = colorFamilyOf(recipe);
    final filterLabel = _filterLabel(l10n);
    final filterButton = PButton(
      label: filterLabel,
      primary: false,
      height: 48,
      icon: null,
      onPressed: _showFilter,
      semanticsLabel: l10n.galleryFilter(filterLabel),
      trailing: PIcons.chevronDown,
    );
    final surpriseButton = PButton(
      label: l10n.surpriseMe,
      icon: PIcons.shuffle,
      height: 48,
      onPressed: _surprise,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: wallpaperOverlayStyle,
      child: Scaffold(
        backgroundColor: t.placeholder,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => _dragDx = 0,
              onHorizontalDragUpdate: (details) => _dragDx += details.delta.dx,
              onHorizontalDragEnd: (details) =>
                  _swiped(details.primaryVelocity ?? 0, media.size.width),
              child: WallpaperView(recipe: recipe),
            ),
            Positioned(
              top: top,
              left: PasteliaSpace.edge,
              right: PasteliaSpace.edge,
              child: Row(
                children: [
                  // Takes all the room the buttons leave: the title is
                  // never squeezed into half of it (QA 1.3.0, F2).
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PTitleCard(l10n.appTitle, oneLine: true),
                    ),
                  ),
                  const SizedBox(width: PasteliaSpace.xs),
                  PIconButton(
                    icon: PIcons.heart,
                    label: l10n.favoritesTooltip,
                    onPressed: () =>
                        Navigator.of(context)
                            .push(fadeRoute((_) => const FavoritesScreen())),
                  ),
                  const SizedBox(width: PasteliaSpace.xs),
                  PIconButton(
                    icon: PIcons.settings,
                    label: l10n.settingsTooltip,
                    onPressed: () => SettingsScreen.open(context),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: PBottomCard(
                maxHeightFactor: 0.7,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      container: true,
                      customSemanticsActions: {
                        CustomSemanticsAction(label: l10n.nextWallpaper): () =>
                            _select(_index + 1),
                        if (_index > 0)
                          CustomSemanticsAction(
                            label: l10n.previousWallpaper,
                          ): () =>
                              _select(_index - 1),
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: Text(
                                    styleLabel(l10n, recipe.style),
                                    style: PasteliaText.title(t),
                                  ),
                                ),
                                Row(
                                  children: [
                                    for (final color
                                        in recipe.effectivePalette.take(3)) ...[
                                      PSwatch(colorOf(color)),
                                      const SizedBox(width: 3),
                                    ],
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        l10n.wallpaperCaption(
                                          familyLabel(l10n, family),
                                          recipe.seed,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: PasteliaText.caption(t),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: PasteliaSpace.sm),
                          PButton(
                            label: l10n.openWallpaperButton,
                            height: kMinTarget,
                            onPressed: () => _open(recipe),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 100,
                      child: LayoutBuilder(
                        builder: (context, constraints) => ListView.builder(
                          controller: _strip,
                          scrollDirection: Axis.horizontal,
                          itemExtent: _slot,
                          addAutomaticKeepAlives: false,
                          padding: EdgeInsets.symmetric(
                            horizontal: math.max(
                              0,
                              constraints.maxWidth / 2 - _slot / 2,
                            ),
                          ),
                          itemBuilder: (context, index) => index > _maxIndex
                              ? null
                              : _StripItem(
                                  key: ValueKey((_style, _family, index)),
                                  recipe: _recipeAt(index),
                                  selected: index == _index,
                                  onTap: () => _select(index),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    PButtonPair(first: filterButton, second: surpriseButton),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One 42 px thumbnail of the strip. The chosen one is taller and outlined.
class _StripItem extends StatelessWidget {
  const _StripItem({
    super.key,
    required this.recipe,
    required this.selected,
    required this.onTap,
  });

  final Recipe recipe;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    // The whole 50 px cell answers the tap, not only the 42 px of the image.
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      image: true,
      label: l10n.showWallpaper(styleLabel(l10n, recipe.style), recipe.seed),
      excludeSemantics: true,
      onTap: onTap,
      // An InkWell, not a bare gesture: the cell takes keyboard focus too.
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PasteliaRadius.thumb),
        child: Center(
          child: SizedBox(
            width: 42,
            height: selected ? 88 : 72,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                // Always asked at 88 px, so choosing one never renders it again.
                ClipRRect(
                  borderRadius: BorderRadius.circular(PasteliaRadius.thumb),
                  child: OverflowBox(
                    minHeight: 88,
                    maxHeight: 88,
                    child: ThumbnailTile(
                      recipe: recipe,
                      radius: PasteliaRadius.thumb,
                      semanticsLabel: '',
                      selected: selected,
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    left: -4,
                    right: -4,
                    top: -4,
                    bottom: -4,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: t.ink, width: 2),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.style,
    required this.family,
    required this.onChanged,
  });

  final String? style;
  final ColorFamily? family;
  final void Function(String? style, ColorFamily? family) onChanged;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _style = widget.style;
  late ColorFamily? _family = widget.family;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.filterTitle, style: PasteliaText.title(t)),
        ),
        const SizedBox(height: PasteliaSpace.sm),
        PSectionTitle(l10n.filterStyles),
        const SizedBox(height: PasteliaSpace.xs),
        Wrap(
          spacing: PasteliaSpace.xs,
          runSpacing: PasteliaSpace.xs,
          children: [
            PChoiceChip(
              label: l10n.filterAllStyles,
              selected: _style == null,
              onPressed: () => setState(() {
                _style = null;
                widget.onChanged(_style, _family);
              }),
            ),
            for (final style in registry.styles.values)
              PChoiceChip(
                label: styleLabel(l10n, style.id),
                note: style.available ? null : l10n.styleSoon,
                semanticsLabel: style.available
                    ? null
                    : l10n.styleComingSoon(styleLabel(l10n, style.id)),
                selected: _style == style.id,
                onPressed: style.available
                    ? () => setState(() {
                        _style = style.id;
                        widget.onChanged(_style, _family);
                      })
                    : null,
              ),
          ],
        ),
        const SizedBox(height: PasteliaSpace.md),
        PSectionTitle(l10n.filterColors),
        const SizedBox(height: PasteliaSpace.xs),
        Wrap(
          spacing: PasteliaSpace.xs,
          runSpacing: PasteliaSpace.xs,
          children: [
            PChoiceChip(
              label: l10n.familyAll,
              selected: _family == null,
              onPressed: () => setState(() {
                _family = null;
                widget.onChanged(_style, _family);
              }),
            ),
            for (final family in galleryFamilies)
              PChoiceChip(
                label: familyLabel(l10n, family),
                dot: t.familyDot(family),
                selected: _family == family,
                onPressed: () => setState(() {
                  _family = family;
                  widget.onChanged(_style, _family);
                }),
              ),
          ],
        ),
        const SizedBox(height: PasteliaSpace.md),
        PButton(label: l10n.done, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
