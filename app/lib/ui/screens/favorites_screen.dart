import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../app/app_scope.dart';
import '../../data/favorites_store.dart';
import '../../data/settings_store.dart';
import '../../engine/recipe.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/wallpaper_applier.dart';
import '../labels.dart';
import '../rotation_summary.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/dashed_border.dart';
import '../widgets/icons.dart';
import '../widgets/thumbnail_tile.dart';
import 'detail_screen.dart';
import 'rotation_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _recipes = <String, Recipe>{};
  var _editing = false;
  var _dragging = false;

  ScaffoldMessengerState? _messenger;
  RotationWallpaperState? _wallpaperState;
  var _showingRotation = false;
  var _wallpaperRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    final showing =
        AppScope.of(context).showRotationSettings &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (showing && !_showingRotation) unawaited(_checkWallpaper());
    _showingRotation = showing;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _showingRotation) {
      unawaited(_checkWallpaper());
    }
  }

  Future<void> _checkWallpaper() async {
    final request = ++_wallpaperRequest;
    final state = await getRotationWallpaperState();
    if (mounted && request == _wallpaperRequest && state != _wallpaperState) {
      setState(() => _wallpaperState = state);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dismissUndo();
    _scroll.dispose();
    super.dispose();
  }

  Recipe _recipeOf(Favorite favorite) =>
      _recipes.putIfAbsent(favorite.code, () => favorite.recipe);

  Future<void> _run(Future<void> Function() change) async {
    try {
      await change();
    } on Object {
      if (!mounted) return;
      _showNotice(
        SnackBar(content: Text(AppL10n.of(context).favoriteUpdateFailed)),
      );
    }
  }

  /// Counts the edits started on this screen. An «Undo» only stays valid
  /// while nothing else has changed the list after the removal it belongs to.
  var _edits = 0;
  final _removing = <String>{};
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _undoBar;

  void _dismissUndo() {
    if (_undoBar == null) return;
    _undoBar = null;
    _messenger?.hideCurrentSnackBar();
  }

  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _showNotice(
    SnackBar notice,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.removeCurrentSnackBar();
    return messenger.showSnackBar(notice);
  }

  /// Removes the favorite with [code] at once and offers to bring it back
  /// where it was. The tile says which recipe it is: its position may already
  /// have moved by the time the tap is handled.
  Future<void> _remove(FavoritesStore favorites, String code) async {
    // A second tap while this tile is already on its way out is not an edit.
    if (!_removing.add(code)) return;
    final mine = ++_edits;
    _dismissUndo();
    final l10n = AppL10n.of(context);
    FavoriteRemoval? removed;
    await _run(() async => removed = await favorites.removeByCode(code));
    _removing.remove(code);
    // A failed write already said so, and a second tap on the same tile finds
    // nothing left to remove: neither has anything to undo. Another edit that
    // started meanwhile has already made this one stale.
    final gone = removed;
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent == false ||
        gone == null ||
        mine != _edits ||
        !favorites.canRestore(gone)) {
      return;
    }

    final bar = _showNotice(
      SnackBar(
        content: Text(l10n.favoriteRemoved),
        duration: const Duration(seconds: 4),
        persist: false,
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () {
            if (!mounted || mine != _edits || _undoBar == null) return;
            unawaited(_run(() => favorites.restore(gone)));
          },
        ),
      ),
    );
    _undoBar = bar;
    void stale() {
      if (favorites.canRestore(gone)) return;
      favorites.removeListener(stale);
      if (mounted && identical(_undoBar, bar)) _dismissUndo();
    }

    favorites.addListener(stale);
    unawaited(
      bar.closed.then((_) {
        favorites.removeListener(stale);
        if (identical(_undoBar, bar)) _undoBar = null;
      }),
    );
  }

  Future<void> _move(FavoritesStore favorites, int from, int to) {
    _edits++;
    _dismissUndo();
    return _run(() => favorites.move(from, to));
  }

  void _autoScroll(Offset position) {
    if (!_scroll.hasClients) return;
    final media = MediaQuery.of(context);
    const edge = 96.0;
    var delta = 0.0;
    if (position.dy < media.padding.top + edge) {
      delta = -14;
    } else if (position.dy > media.size.height - edge) {
      delta = 14;
    }
    if (delta == 0) return;
    final target = (_scroll.offset + delta).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _dismissUndo();
    },
    child: _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final services = AppScope.of(context);
    final favorites = services.favorites;
    final items = favorites.value;
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final notice = favorites.recoveredFromCorruption
        ? l10n.favoritesRecovered
        : favorites.isReadOnly
        ? l10n.storageReadOnly
        : null;

    // Two favorites can share style and seed (another version, own colors,
    // an adjustment): those say more than the seed, or a screen reader
    // would read the same name twice.
    final seen = <String>{};
    final shared = <String>{};
    for (final favorite in items) {
      final recipe = _recipeOf(favorite);
      if (!seen.add(_sameLook(recipe))) shared.add(_sameLook(recipe));
    }

    final header = <Widget>[
      PScreenHeader(title: l10n.favoritesTitle),
      if (services.showRotationSettings) ...[
        const SizedBox(height: 14),
        _RotationRow(
          settings: services.settings.value,
          favorites: items.map(_recipeOf),
          wallpaperState: _wallpaperState,
          onTap: () {
            _dismissUndo();
            Navigator.of(context)
                .push(fadeRoute((_) => const RotationScreen()));
          },
        ),
      ],
      if (notice != null) ...[
        const SizedBox(height: 14),
        PStatusLine(message: notice, isError: favorites.isReadOnly),
      ],
      const SizedBox(height: 14),
    ];

    if (items.isEmpty) {
      return PStatusScrim(
        child: Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              PasteliaSpace.lg,
              top,
              20,
              media.padding.bottom + 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...header,
                _EmptyState(onBrowse: () => Navigator.of(context).maybePop()),
              ],
            ),
          ),
        ),
      );
    }

    return PStatusScrim(
      child: Scaffold(
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(PasteliaSpace.lg, top, 20, 0),
              sliver: SliverList.list(children: header),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: PasteliaSpace.lg),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 111 / 226,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _FavoriteTile(
                    key: ValueKey(items[index].code),
                    index: index,
                    count: items.length,
                    recipe: _recipeOf(items[index]),
                    needsDetail: shared.contains(
                      _sameLook(_recipeOf(items[index])),
                    ),
                    editing: _editing,
                    onOpen: () {
                      _dismissUndo();
                      DetailScreen.open(context, _recipeOf(items[index]));
                    },
                    onRemove: () => _remove(favorites, items[index].code),
                    onMove: (from, to) => _move(favorites, from, to),
                    onDragStarted: () => setState(() => _dragging = true),
                    onDragEnded: () => setState(() => _dragging = false),
                    onDragUpdate: _autoScroll,
                  ),
                  childCount: items.length,
                  findChildIndexCallback: (key) {
                    final value = (key as ValueKey<String>).value;
                    final index = items.indexWhere((f) => f.code == value);
                    return index < 0 ? null : index;
                  },
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                PasteliaSpace.lg,
                14,
                20,
                media.padding.bottom + 24,
              ),
              sliver: SliverList.list(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PButton(
                      primary: _editing,
                      height: kMinTarget,
                      icon: PIcons.reorder,
                      label: _editing ? l10n.done : l10n.favoritesEdit,
                      selected: _editing,
                      onPressed: () => setState(() => _editing = !_editing),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _editing || _dragging
                        ? l10n.favoritesReorderHint
                        : l10n.favoritesNote,
                    style: PasteliaText.caption(t),
                  ),
                  if (_editing)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        l10n.favoritesNote,
                        style: PasteliaText.caption(t),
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

/// What a screen reader would call a favorite when it has no more to say.
String _sameLook(Recipe recipe) => '${recipe.style}:${recipe.seed}';

/// What tells a favorite from another with the same style and seed: its
/// version, own colors or adjustments, and always its place in the list.
String _recipeDetail(AppL10n l10n, Recipe recipe, int index, int count) {
  final plain = Recipe(seed: recipe.seed, style: recipe.style);
  final adjusted =
      recipe.softness != plain.softness ||
      recipe.grain != plain.grain ||
      recipe.amount != plain.amount;
  return [
    if (recipe.variant != 0) l10n.recipeHintVersion(recipe.variant),
    if (recipe.paletteOverride != null) l10n.recipeHintOwnColors,
    if (adjusted) l10n.recipeHintAdjusted,
    l10n.favoritePosition(index + 1, count),
  ].join(', ');
}

class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({
    super.key,
    required this.index,
    required this.count,
    required this.recipe,
    required this.needsDetail,
    required this.editing,
    required this.onOpen,
    required this.onRemove,
    required this.onMove,
    required this.onDragStarted,
    required this.onDragEnded,
    required this.onDragUpdate,
  });

  final int index;
  final int count;
  final Recipe recipe;

  /// Another favorite has the same style and seed.
  final bool needsDetail;
  final bool editing;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final void Function(int from, int to) onMove;
  final VoidCallback onDragStarted;
  final VoidCallback onDragEnded;
  final ValueChanged<Offset> onDragUpdate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final style = styleLabel(l10n, recipe.style);
    final detail = needsDetail
        ? _recipeDetail(l10n, recipe, index, count)
        : null;
    final label = detail == null
        ? l10n.openWallpaper(style, recipe.seed)
        : l10n.openWallpaperAmong(style, recipe.seed, detail);
    final removeLabel = detail == null
        ? l10n.removeFromFavorites(style, recipe.seed)
        : l10n.removeFromFavoritesAmong(style, recipe.seed, detail);
    Widget tile({bool highlighted = false}) => ThumbnailTile(
      recipe: recipe,
      radius: PasteliaRadius.chip,
      semanticsLabel: label,
      onTap: onOpen,
      semanticActions: {
        if (index > 0)
          CustomSemanticsAction(label: l10n.moveEarlier): () =>
              onMove(index, index - 1),
        if (index < count - 1)
          CustomSemanticsAction(label: l10n.moveLater): () =>
              onMove(index, index + 1),
        CustomSemanticsAction(label: removeLabel): onRemove,
      },
      overlay: Stack(
        fit: StackFit.expand,
        children: [
          if (highlighted)
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(PasteliaRadius.chip),
                border: Border.all(color: t.ink, width: 2),
              ),
            ),
          if (editing)
            Positioned(
              top: 0,
              right: 0,
              child: _RemoveBadge(label: removeLabel, onPressed: onRemove),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => DragTarget<int>(
        onWillAcceptWithDetails: (details) => details.data != index,
        onAcceptWithDetails: (details) => onMove(details.data, index),
        builder: (context, candidates, _) => LongPressDraggable<int>(
          data: index,
          delay: const Duration(milliseconds: 350),
          onDragStarted: onDragStarted,
          onDragEnd: (_) => onDragEnded(),
          onDraggableCanceled: (_, _) => onDragEnded(),
          onDragUpdate: (details) => onDragUpdate(details.globalPosition),
          feedback: SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: Opacity(
              opacity: 0.92,
              child: ThumbnailTile(
                recipe: recipe,
                radius: PasteliaRadius.chip,
                semanticsLabel: label,
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: tile()),
          child: tile(highlighted: candidates.isNotEmpty),
        ),
      ),
    );
  }
}

class _RemoveBadge extends StatefulWidget {
  const _RemoveBadge({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  State<_RemoveBadge> createState() => _RemoveBadgeState();
}

class _RemoveBadgeState extends State<_RemoveBadge> {
  var _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(PasteliaRadius.chip),
      side: BorderSide(color: t.ink, width: _focused ? 3 : 1.5),
    );
    // An InkWell, so the keyboard reaches it too; its focus is a thicker line.
    return Semantics(
      container: true,
      button: true,
      focusable: true,
      focused: _focused,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPressed,
      child: SizedBox.square(
        dimension: kMinTarget,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: shape,
            onTap: widget.onPressed,
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: Center(
              child: Ink(
                width: 28,
                height: 28,
                decoration: ShapeDecoration(color: t.surface, shape: shape),
                child: Center(
                  child: PIcon(
                    PIcons.close,
                    size: 14,
                    color: t.ink,
                    strokeWidth: 2.4,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onBrowse});

  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    Widget slot({bool heart = false}) => Expanded(
      child: AspectRatio(
        aspectRatio: 111 / 226,
        child: Container(
          decoration: BoxDecoration(
            color: heart ? t.selectedFill : null,
            borderRadius: BorderRadius.circular(PasteliaRadius.chip),
          ),
          foregroundDecoration: DashedBorder(
            t.ink,
            radius: PasteliaRadius.chip,
          ),
          alignment: Alignment.center,
          child: heart
              ? PIcon(PIcons.heart, size: 30, color: t.ink, strokeWidth: 1.6)
              : null,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              slot(heart: true),
              const SizedBox(width: PasteliaSpace.xs),
              slot(),
              const SizedBox(width: PasteliaSpace.xs),
              slot(),
            ],
          ),
        ),
        const SizedBox(height: PasteliaSpace.lg),
        Semantics(
          header: true,
          child: Text(
            l10n.favoritesEmptyTitle,
            textAlign: TextAlign.center,
            style: PasteliaText.heading(t),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.favoritesEmptyBody,
          textAlign: TextAlign.center,
          style: PasteliaText.body(t),
        ),
        const SizedBox(height: 18),
        Center(
          child: PButton(label: l10n.goToGallery, onPressed: onBrowse),
        ),
      ],
    );
  }
}

class _RotationRow extends StatelessWidget {
  const _RotationRow({
    required this.settings,
    required this.favorites,
    required this.wallpaperState,
    required this.onTap,
  });

  final AppSettings settings;
  final Iterable<Recipe> favorites;
  final RotationWallpaperState? wallpaperState;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    int count() => rotationSummary(settings, favorites).count;
    final mode = switch ((settings.rotationMode, wallpaperState)) {
      (RotationMode.never, _) => l10n.rotationRowOff,
      (_, RotationWallpaperState.none) => l10n.rotationStatePending,
      (_, RotationWallpaperState.unknown) => l10n.rotationStateUnknown,
      (_, null) => l10n.rotationStateChecking,
      (RotationMode.daily, _) => l10n.rotationRowDaily(count()),
      (RotationMode.onUnlock, _) => l10n.rotationRowOnUnlock(count()),
    };
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(PasteliaRadius.card),
      side: BorderSide(color: t.line),
    );
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: '${l10n.rotationTitle}, $mode',
      onTap: onTap,
      child: Material(
        color: t.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                PIconTile(PIcons.repeat, size: 44),
                const SizedBox(width: PasteliaSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.rotationTitle,
                        style: PasteliaText.rowStrong(t),
                      ),
                      Text(mode, style: PasteliaText.caption(t)),
                    ],
                  ),
                ),
                PIcon(PIcons.chevron, size: 18, color: t.inkSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
