import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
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
import '../theme/tokens.dart';
import '../widgets/colors_shortcut.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/thumbnail_tile.dart';
import '../widgets/wallpaper_view.dart';
import 'colors_screen.dart';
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

/// Width of the longest word of [text] at the current text scale: the least
/// room a title needs not to break a word.
double _longestWord(BuildContext context, String text, TextStyle style) {
  var widest = 0.0;
  for (final word in text.split(RegExp(r'\s+'))) {
    final painter = TextPainter(
      text: TextSpan(text: word, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  return widest;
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

  /// The styles left out of the mixed gallery, from the settings. Kept while
  /// a style is fixed too, but only [_hidden] is applied: a fixed style is
  /// never left out.
  List<String> _excluded = const [];
  var _index = 0;
  SettingsStore? _settings;

  /// The styles the gallery really leaves out now.
  List<String> get _hidden => _style == null ? _excluded : const [];

  /// Where each filter was left, by [galleryFilterKey]: from the settings at
  /// the start, and kept up to date while browsing, so going back to a filter
  /// finds its place even if the settings cannot be written.
  final _remembered = <String, GalleryPosition>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settings != null) return;
    final settings = AppScope.of(context).settings;
    final position = settings.value.galleryPosition;
    _settings = settings;
    for (final saved in settings.value.galleryFilterPositions) {
      _remembered[galleryPositionKey(saved)] = saved;
    }
    _excluded = settings.value.excludedStyles;
    _family = position.family;
    if (position.style == null || Catalog.styles.contains(position.style)) {
      _style = position.style;
      // The place of this very filter, with the styles hidden now: a file
      // left with other hidden styles (or from 1.3.0) has none for it.
      final here = settings.value.positionFor(
        _style,
        _family,
        excludedStylesKey(_hidden),
      );
      _index = here == null ? 0 : _restoreIndex(here);
    }
    _strip = ScrollController(
      initialScrollOffset: _index * _slot,
      keepScrollOffset: false,
    );
    // The last place is the newest of its filter, whatever the list says.
    _remember(position);
    if (position.code == null) unawaited(_savePosition(legacy: position));
  }

  void _remember(GalleryPosition position) {
    final key = galleryPositionKey(position);
    // A filter left at its start has nothing to remember: it opens there.
    if (position.index > 0) {
      _remembered[key] = position;
    } else {
      _remembered.remove(key);
    }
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
            .recipeAt(index, style: _style, family: _family, excluded: _hidden),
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
    final catalog = AppScope.of(context).catalog;
    // The catalog may have grown since the position was saved (more styles
    // make each cycle longer): findNearby only looks around the old index, so
    // the recipe's own place in the new catalog is the second try.
    final restored =
        catalog.findNearby(
          recipe,
          index,
          style: _style,
          family: _family,
          excluded: _hidden,
        ) ??
        catalog.indexOf(
          recipe,
          style: _style,
          family: _family,
          excluded: _hidden,
        );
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

  void _filter({
    required ColorFamily? family,
    required String? style,
    required List<String> excluded,
  }) {
    if (family == _family &&
        style == _style &&
        listEquals(excluded, _excluded)) {
      return;
    }
    final hidden = style == null ? excluded : const <String>[];
    // Where this filter was left, if anywhere: each one keeps its own place.
    final saved =
        _remembered[galleryFilterKey(style, family, excludedStylesKey(hidden))];
    setState(() {
      _family = family;
      _style = style;
      _excluded = excluded;
      _recipes.clear();
      _index = saved == null ? 0 : _restoreIndex(saved);
    });
    unawaited(_savePosition());
    if (_strip.hasClients) _strip.jumpTo(_index * _slot);
  }

  /// Back to the first wallpaper of the filter, the featured ones.
  void _goToStart() {
    if (_index == 0) return;
    setState(() => _index = 0);
    unawaited(_savePosition());
    if (_strip.hasClients) _strip.jumpTo(0);
  }

  Future<void> _savePosition({GalleryPosition? legacy}) async {
    final excluded = _excluded;
    final position = (
      index: _index,
      style: _style,
      family: _family,
      code: _recipeAt(_index).toCode(),
      excluded: excludedStylesKey(_hidden),
    );
    _remember(position);
    try {
      await _settings!.update((settings) {
        final current = settings.galleryPosition;
        final filters = settings.withFilterPosition(position);
        if ((current == position &&
                listEquals(filters, settings.galleryFilterPositions) &&
                listEquals(excluded, settings.excludedStyles)) ||
            (legacy != null && current != legacy)) {
          return settings;
        }
        return settings.copyWith(
          galleryPosition: position,
          galleryFilterPositions: filters,
          excludedStyles: excluded,
        );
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

  /// The swatches of the wallpaper on show open «Tus colores» for it. Closing
  /// the editor without confirming leaves the gallery exactly as it was;
  /// confirming goes on to the detail with the new colors.
  Future<void> _openColors(Recipe recipe) async {
    ColorEdits? edits;
    final result = await Navigator.of(context).push<Recipe>(
      fadeRoute(
        (_) =>
            ColorsScreen(recipe: recipe, onConfirm: (value) => edits = value),
      ),
    );
    if (result == null || !mounted) return;
    // Confirmed with the colors it had: the same wallpaper, as the detail does.
    if (identical(result, recipe)) {
      _open(recipe);
      return;
    }
    DetailScreen.open(context, result, colorEdits: edits);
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
      excluded: _hidden,
    );
    _open(
      catalog.recipeAt(
        index,
        style: _style,
        family: _family,
        excluded: _hidden,
      ),
    );
  }

  Future<void> _showFilter() => showPastelSheet<void>(
    context,
    builder: (context) => _FilterSheet(
      style: _style,
      family: _family,
      excluded: _excluded,
      onChanged: (style, family, excluded) =>
          _filter(family: family, style: style, excluded: excluded),
      canGoToStart: () => _index > 0,
      onGoToStart: _goToStart,
    ),
  );

  /// What the filter button says. [short] counts the styles left out instead
  /// of naming the only one («All but 1»).
  String _filterLabel(AppL10n l10n, {bool short = false}) {
    final parts = [
      if (_style != null) styleLabel(l10n, _style!),
      if (_hidden.isNotEmpty)
        short
            ? l10n.filterAllButShort(_hidden.length)
            : allButLabel(l10n, _hidden),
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
    PButton filterButton(String label) => PButton(
      label: label,
      maxLines: 2,
      primary: false,
      height: 48,
      icon: null,
      onPressed: _showFilter,
      semanticsLabel: l10n.galleryFilter(filterLabel),
      trailing: PIcons.chevronDown,
    );
    PButton surpriseButton({bool icon = true}) => PButton(
      label: l10n.surpriseMe,
      icon: icon ? PIcons.shuffle : null,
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
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final open = PButton(
                            label: l10n.openWallpaperButton,
                            height: kMinTarget,
                            onPressed: () => _open(recipe),
                          );
                          final label = styleLabel(l10n, recipe.style);
                          // The title and «Abrir» share a row only while the
                          // longest word of the title fits whole beside the
                          // button; with large text the button goes below
                          // instead of the title breaking mid-word (QA 1.3.0,
                          // iOS).
                          final stacked =
                              _longestWord(
                                    context,
                                    label,
                                    PasteliaText.title(t),
                                  ) +
                                  PasteliaSpace.sm +
                                  open.naturalWidth(context) >
                              constraints.maxWidth;
                          final info = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  label,
                                  style: PasteliaText.title(t),
                                ),
                              ),
                              Row(
                                children: [
                                  ColorsShortcut(
                                    colors: recipe.effectivePalette
                                        .take(3)
                                        .toList(),
                                    label: l10n.yourColors,
                                    hint: l10n.galleryColorsHint,
                                    onPressed: () => _openColors(recipe),
                                  ),
                                  const SizedBox(width: PasteliaSpace.xs),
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
                          );
                          if (stacked) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                info,
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: open,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: info),
                              const SizedBox(width: PasteliaSpace.sm),
                              open,
                            ],
                          );
                        },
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
                                  key: ValueKey((
                                    _style,
                                    _family,
                                    excludedStylesKey(_hidden),
                                    index,
                                  )),
                                  recipe: _recipeAt(index),
                                  selected: index == _index,
                                  onTap: () => _select(index),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final whole = (
                          filterButton(filterLabel),
                          surpriseButton(),
                        );
                        if (_hidden.isEmpty) {
                          return PButtonPair(first: whole.$1, second: whole.$2);
                        }
                        // With styles left out, a count takes the place of the
                        // name, and then the icon goes, if that keeps the
                        // buttons in one row (QA 1.4.0, F4). Screen readers
                        // always hear the name.
                        final short = filterButton(
                          _filterLabel(l10n, short: true),
                        );
                        final (first, second) =
                            [
                              whole,
                              (short, surpriseButton()),
                              (short, surpriseButton(icon: false)),
                            ].firstWhere(
                              (pair) => PButtonPair.fits(
                                context,
                                constraints.maxWidth,
                                pair.$1,
                                pair.$2,
                              ),
                              orElse: () => whole,
                            );
                        return PButtonPair(first: first, second: second);
                      },
                    ),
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
    required this.excluded,
    required this.onChanged,
    required this.canGoToStart,
    required this.onGoToStart,
  });

  final String? style;
  final ColorFamily? family;

  /// The styles left out of the mixed gallery (see [Catalog.normalizeExcluded]).
  final List<String> excluded;
  final void Function(String? style, ColorFamily? family, List<String> excluded)
  onChanged;

  /// Whether the gallery is past the first wallpaper of its filter. Read
  /// again each time the sheet changes, as a filter has its own place.
  final bool Function() canGoToStart;
  final VoidCallback onGoToStart;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _style = widget.style;
  late ColorFamily? _family = widget.family;
  late List<String> _excluded = widget.excluded;

  void _changed() => widget.onChanged(_style, _family, _excluded);

  Future<void> _chooseStyles() => showPastelSheet<void>(
    context,
    builder: (context) => _StylesSheet(
      excluded: _excluded,
      onChanged: (excluded) => setState(() {
        _excluded = excluded;
        _changed();
      }),
    ),
  );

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
                _changed();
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
                        _changed();
                      })
                    : null,
              ),
          ],
        ),
        const SizedBox(height: PasteliaSpace.xs),
        // The styles to leave out apply to «All styles»; with one chosen
        // there is nothing to leave out, so it waits, dimmed, in its place.
        PButton(
          label: hideStylesLabel(l10n, _excluded),
          maxLines: 2,
          semanticsLabel: _style == null ? null : l10n.filterHideStylesNeedsAll,
          primary: false,
          height: kMinTarget,
          onPressed: _style == null ? _chooseStyles : null,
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
                _changed();
              }),
            ),
            for (final family in galleryFamilies)
              PChoiceChip(
                label: familyLabel(l10n, family),
                dot: t.familyDot(family),
                selected: _family == family,
                onPressed: () => setState(() {
                  _family = family;
                  _changed();
                }),
              ),
          ],
        ),
        const SizedBox(height: PasteliaSpace.md),
        // Each filter remembers where it was left; this is the way back to
        // the featured wallpapers at its start. Its place is always taken
        // (dimmed at the start), so the chips above do not move when a filter
        // is chosen.
        PButton(
          label: l10n.galleryToStart,
          primary: false,
          height: kMinTarget,
          onPressed: widget.canGoToStart()
              ? () {
                  widget.onGoToStart();
                  Navigator.of(context).pop();
                }
              : null,
        ),
        const SizedBox(height: PasteliaSpace.xs),
        PButton(label: l10n.done, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

/// The styles of the mixed gallery as chips with a checkbox: unticking one
/// leaves it out of the gallery, «Surprise me» and the rotation. The last one
/// ticked cannot be unticked, so there is always something to show. Each
/// change applies at once, as in the filter panel it opens from.
class _StylesSheet extends StatefulWidget {
  const _StylesSheet({required this.excluded, required this.onChanged});

  final List<String> excluded;
  final void Function(List<String> excluded) onChanged;

  @override
  State<_StylesSheet> createState() => _StylesSheetState();
}

class _StylesSheetState extends State<_StylesSheet> {
  late List<String> _excluded = widget.excluded;

  void _set(Iterable<String> excluded) {
    final next = Catalog.normalizeExcluded(excluded);
    if (listEquals(next, _excluded)) return;
    setState(() => _excluded = next);
    widget.onChanged(next);
  }

  Widget _styleChip(AppL10n l10n, String style, int shown) {
    final isShown = !_excluded.contains(style);
    // The last one on stays on: there is always something to show.
    final isLast = isShown && shown == 1;
    return PCheckChip(
      label: styleLabel(l10n, style),
      checked: isShown,
      hint: isLast ? l10n.excludeLastOne : null,
      onTap: isLast
          ? null
          : () => _set(
              isShown
                  ? [..._excluded, style]
                  : [
                      for (final id in _excluded)
                        if (id != style) id,
                    ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final shown = Catalog.styles.length - _excluded.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.excludeTitle, style: PasteliaText.title(t)),
        ),
        const SizedBox(height: PasteliaSpace.xs),
        Text(
          // Only Android has the rotation.
          AppScope.of(context).showRotationSettings
              ? l10n.excludeHintRotation
              : l10n.excludeHint,
          style: PasteliaText.caption(t),
        ),
        const SizedBox(height: PasteliaSpace.sm),
        Wrap(
          spacing: PasteliaSpace.xs,
          runSpacing: PasteliaSpace.xs,
          children: [
            for (final style in Catalog.styles) _styleChip(l10n, style, shown),
          ],
        ),
        const SizedBox(height: PasteliaSpace.sm),
        PButton(
          label: l10n.excludeShowAll,
          primary: false,
          height: kMinTarget,
          onPressed: _excluded.isEmpty ? null : () => _set(const []),
        ),
        const SizedBox(height: PasteliaSpace.xs),
        PButton(label: l10n.done, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
