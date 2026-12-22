import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../engine/oklab.dart';
import '../../engine/palette.dart';
import '../../engine/recipe.dart';
import '../../data/settings_store.dart';
import '../../engine/styles/styles.dart' as registry;
import '../../l10n/app_localizations.dart';
import '../../platform/wallpaper_applier.dart';
import '../../render/style_renderer.dart';
import '../labels.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/colors_shortcut.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/launcher_preview.dart';
import '../widgets/style_strip.dart';
import '../widgets/wallpaper_view.dart';
import 'all_styles_screen.dart';
import 'colors_screen.dart';
import 'rotation_screen.dart';

enum _Tab { style, retouch }

enum _Busy { none, applying, saving }

typedef _Status = ({String message, bool isError});

/// What «Otra versión» replaced: the whole recipe (palette and adjustments
/// included) and the edits of «Tus colores» it was drawn with.
typedef _Previous = ({Recipe recipe, ColorEdits? edits});

/// Builds the detail again from what [DetailScreen.open] kept. The platform
/// calls it through the restoration channel, so it is a top-level entry point.
/// Restored data can be unreadable (a damaged code, a style or a family this
/// version does not know): then the route closes itself, with no error screen.
@visibleForTesting
@pragma('vm:entry-point')
Route<void> restorableDetailRoute(BuildContext context, Object? arguments) {
  if (arguments is Map<Object?, Object?>) {
    final code = arguments['code'];
    final family = arguments['family'];
    if (code is String && (family == null || family is String)) {
      try {
        final recipe = Recipe.fromCode(code);
        final paletteFamily = family == null
            ? null
            : PaletteFamily.values.byName(family as String);
        if (registry.styleFor(
              recipe.style,
              engineVersion: recipe.engineVersion,
            ) !=
            null) {
          final edits = DetailScreen._handedEdits;
          DetailScreen._handedEdits = null;
          return fadeRoute(
            (_) => DetailScreen(
              recipe: recipe,
              catalogPaletteFamily: paletteFamily,
              colorEdits: edits,
            ),
          );
        }
      } on Object {
        // Falls through to closing the route.
      }
    }
  }
  return PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => const _CloseAtOnce(),
  );
}

/// Blank for one frame, then pops: what a restored route does when its data
/// cannot be read.
class _CloseAtOnce extends StatefulWidget {
  const _CloseAtOnce();

  @override
  State<_CloseAtOnce> createState() => _CloseAtOnceState();
}

class _CloseAtOnceState extends State<_CloseAtOnce> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The wallpaper full screen and a cream card that stands apart from it.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.recipe,
    this.catalogPaletteFamily,
    this.colorEdits,
    this.styles,
    this.loadRenderer = StyleRenderer.load,
  });

  /// The edits of «Tus colores» that [recipe] was drawn with, when it comes
  /// from there (the gallery's shortcut), so the squares of the header count
  /// the colors that were chosen and a new editor starts from them.
  final ColorEdits? colorEdits;

  /// Passes [colorEdits] to the route built by [restorableDetailRoute] while
  /// [open] pushes it. They cannot be restored with the route, only handed on.
  static ColorEdits? _handedEdits;

  /// Opens the detail so that it comes back after the system recreates the
  /// app (a change of theme or system font, or a process killed in the
  /// background): only the recipe and the family are kept.
  static void open(
    BuildContext context,
    Recipe recipe, {
    PaletteFamily? catalogPaletteFamily,
    ColorEdits? colorEdits,
  }) {
    _handedEdits = colorEdits;
    try {
      Navigator.of(context).restorablePush<void>(
        restorableDetailRoute,
        arguments: <String, Object?>{
          'code': recipe.toCode(),
          'family': catalogPaletteFamily?.name,
        },
      );
    } finally {
      _handedEdits = null;
    }
  }

  final Recipe recipe;

  /// The family when the gallery supplied an explicit palette for a filter.
  final PaletteFamily? catalogPaletteFamily;

  /// Styles offered in the strip. The registry's by default.
  @visibleForTesting
  final List<registry.Style>? styles;

  @visibleForTesting
  final Future<StyleRenderer> Function(String id, {int? engineVersion})
  loadRenderer;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> with RestorationMixin {
  late Recipe _shown = widget.recipe;

  /// The recipe on screen, kept for the system to restore, so a recreated app
  /// comes back to the wallpaper as it was edited and not as it was opened.
  final _code = RestorableString('');

  var _restored = false;

  Recipe get _recipe => _shown;
  set _recipe(Recipe recipe) {
    _shown = recipe;
    if (_restored) _code.value = recipe.toCode();
  }

  @override
  String? get restorationId => 'detail';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_code, 'code');
    _restored = true;
    final saved = _code.value;
    if (saved.isNotEmpty) {
      try {
        _shown = Recipe.fromCode(saved);
        return;
      } on Object {
        // Unreadable: keep the recipe the route was opened with.
      }
    }
    _code.value = _shown.toCode();
  }

  @override
  void dispose() {
    _afterSavedSheet?.cancel();
    _code.dispose();
    super.dispose();
  }

  /// «Conservar estos colores»: «Otra versión» changes the composition and
  /// leaves the colors alone. It starts on for an explicit palette reopened
  /// outside the gallery (it may come from Your colors) and the user can turn
  /// it on for any wallpaper. It lives with this screen: it is not saved, so a
  /// wallpaper opened later starts from what it is, not from a past choice.
  bool get _keepColorsAtOpening =>
      widget.recipe.paletteOverride != null &&
      widget.catalogPaletteFamily == null;
  late var _keepColors = _keepColorsAtOpening;
  late ColorEdits? _colorEdits = widget.colorEdits;
  var _preview = true;

  /// Whether the simulated clock and icons are drawn light. It only changes
  /// the simulation, never the wallpaper or what is applied.
  var _previewLight = false;
  var _tab = _Tab.style;
  var _target = WallpaperTarget.both;
  var _busy = _Busy.none;
  var _noMoreVersions = false;
  var _saved = false;

  /// The one step «Volver al anterior» goes back: set by «Otra versión» and
  /// dropped by any other change, so it never jumps over an edit.
  _Previous? _previous;
  var _cardAside = false;
  var _cardHeight = 0.0;
  _Status? _status;

  /// Nothing that changes the recipe may run while it is being exported: the
  /// answer would be about one wallpaper and the screen would show another.
  bool get _idle => _busy == _Busy.none;

  AppServices get _services => AppScope.of(context);

  @override
  void initState() {
    super.initState();
    // Load every style now, so a tap on the strip draws on the next frame.
    for (final style in registry.styles.values.where((s) => s.available)) {
      unawaited(
        StyleRenderer.load(
          style.id,
          engineVersion: style.engineVersion,
        ).then<void>((_) {}, onError: (Object _) {}),
      );
    }
  }

  bool get _drawable =>
      !debugUnbuiltStyles.contains(_recipe.style) &&
      registry
          .styleFor(_recipe.style, engineVersion: _recipe.engineVersion)!
          .available;

  void _cardMeasured(double height) {
    if ((height - _cardHeight).abs() > 0.5) {
      setState(() => _cardHeight = height);
    }
  }

  void _setTab(_Tab tab) => setState(() => _tab = tab);

  void _setTarget(WallpaperTarget target) => setState(() => _target = target);

  void _setRecipe(Recipe recipe) {
    if (!_idle) return;
    setState(() {
      _recipe = recipe;
      _previous = null;
      _status = null;
    });
  }

  void _selectStyle(String id) {
    if (!_idle || id == _recipe.style) return;
    setState(() {
      _recipe = _recipeForStyle(id);
      _previous = null;
      _noMoreVersions = false;
      _status = null;
    });
  }

  Recipe _recipeForStyle(String id) => _recipe.withStylePinned(id);

  void _setKeepColors(bool keep) => setState(() {
    _keepColors = keep;
    // Another version may exist now that the palette stays, or not.
    _noMoreVersions = false;
    _status = null;
  });

  /// «Otra versión» on the instructions that follow «Guardar en Fotos» puts
  /// the main sheet back, whose «Guardar en Fotos» sits where that button was:
  /// a second quick tap would save the new version at once. For this long
  /// after the switch the main button ignores taps (QA 1.3.0, F1 on iOS).
  static const _switchGuard = Duration(milliseconds: 400);
  Timer? _afterSavedSheet;

  bool get _applyGuarded => _afterSavedSheet?.isActive ?? false;

  /// «Otra versión» taps that arrived before the first one was drawn. Each
  /// one counts: they are applied in order, one per frame, so a tap made while
  /// the previous version is still being rendered is never lost (QA 1.3.0, R1).
  var _pendingVersions = 0;
  var _drainingVersions = false;

  void _anotherVersion() {
    if (!_idle) return;
    _pendingVersions++;
    if (_drainingVersions) return;
    _drainingVersions = true;
    unawaited(_drainVersions());
  }

  Future<void> _drainVersions() async {
    try {
      // The first tap is applied at once, in the tap itself.
      while (mounted && _pendingVersions > 0) {
        _pendingVersions--;
        if (!_idle || _noMoreVersions) break;
        _applyAnotherVersion();
        // Let this version be drawn before the next tap is applied.
        await WidgetsBinding.instance.endOfFrame;
      }
    } finally {
      _pendingVersions = 0;
      _drainingVersions = false;
    }
  }

  void _applyAnotherVersion() {
    if (_saved) {
      _afterSavedSheet?.cancel();
      _afterSavedSheet = Timer(_switchGuard, () {});
    }
    final changePalette = !_keepColors;
    final next = _recipe.nextVersion(
      changePalette: changePalette,
      generatedFamily: _recipe.style == widget.recipe.style
          ? widget.catalogPaletteFamily
          : null,
    );
    if (next == null) {
      setState(() {
        _noMoreVersions = true;
        _status = (message: AppL10n.of(context).noMoreVersions, isError: true);
      });
      return;
    }
    setState(() {
      _previous = (recipe: _recipe, edits: _colorEdits);
      _recipe = next;
      // New colors are no longer the ones typed in Your colors.
      if (changePalette) _colorEdits = null;
      _status = null;
      _saved = false;
    });
  }

  /// The squares of the header: as many as the colors the person chose in
  /// Your colors, not the six the engine derives from them (QA 1.3.0, F8).
  List<OkLch> _headerColors(Recipe recipe) {
    final chosen = _colorEdits?.colors.length ?? 4;
    return recipe.effectivePalette.take(chosen).toList();
  }

  void _undoVersion() {
    final previous = _previous;
    if (!_idle || previous == null || _drainingVersions) return;
    setState(() {
      _recipe = previous.recipe;
      _colorEdits = previous.edits;
      _previous = null;
      // The one it came back to had a next version: this one.
      _noMoreVersions = false;
      _status = null;
    });
  }

  /// Whether what is on screen is, to the last character of its code, the
  /// recipe the detail was opened with.
  bool get _isOriginal => _recipe.toCode() == widget.recipe.toCode();

  /// «Volver al original»: the recipe the detail opened with, whole (variant,
  /// palette, Orgánico's accent, adjustments), and the state of the editor
  /// that came with it. Going back by the strip would not do: choosing a style
  /// again starts at variant zero. It is not «Volver al anterior», which only
  /// takes back the last «Otra versión», nor «Restablecer», which only puts the
  /// three adjustments back to their defaults.
  void _backToOriginal() {
    if (!_idle || _drainingVersions || _isOriginal) return;
    setState(() {
      _recipe = widget.recipe;
      _colorEdits = widget.colorEdits;
      _keepColors = _keepColorsAtOpening;
      _previous = null;
      _noMoreVersions = false;
      _status = null;
    });
  }

  /// «Ver todos»: the grid of every style with these colors. Choosing one
  /// comes back with that style; closing it leaves the recipe as it was.
  Future<void> _viewAllStyles() async {
    if (!_idle) return;
    final id = await Navigator.of(context).push<String>(
      fadeRoute(
        (_) => AllStylesScreen(
          recipe: _recipe,
          colors: _headerColors(_recipe),
          recipeForStyle: _recipeForStyle,
          styles: widget.styles,
        ),
      ),
    );
    if (id != null && mounted) _selectStyle(id);
  }

  Future<void> _copyRecipe() async {
    final l10n = AppL10n.of(context);
    _Status status;
    try {
      await Clipboard.setData(ClipboardData(text: _recipe.toCode()));
      status = (message: l10n.recipeCopied, isError: false);
    } on Object {
      status = (message: l10n.recipeCopyFailed, isError: true);
    }
    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _openColors() async {
    if (!_idle) return;
    ColorEdits? edits;
    final result = await Navigator.of(context).push<Recipe>(
      fadeRoute(
        (_) => ColorsScreen(
          recipe: _recipe,
          edits: _colorEdits,
          onConfirm: (value) => edits = value,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        if (identical(result, _recipe)) return;
        _colorEdits = edits;
        _recipe = result;
        // Colors the user just chose are colors to keep.
        _keepColors = true;
        _previous = null;
        _status = null;
        // Whether another version exists depends on the palette, which is new.
        _noMoreVersions = false;
      });
    }
  }

  Future<void> _toggleFavorite() async {
    final favorites = _services.favorites;
    final l10n = AppL10n.of(context);
    try {
      if (favorites.contains(_recipe)) {
        await favorites.remove(_recipe);
      } else {
        await favorites.add(_recipe);
        if (mounted) unawaited(_hintRotation());
      }
    } on Object {
      if (!mounted) return;
      setState(
        () => _status = (message: l10n.favoriteUpdateFailed, isError: true),
      );
    }
  }

  /// After the very first favorite, once, tells Android users the favorites
  /// can be rotated as the wallpaper. Not when the rotation is already on.
  Future<void> _hintRotation() async {
    final services = _services;
    final settings = services.settings;
    if (!services.showRotationSettings ||
        settings.isReadOnly ||
        settings.value.rotationHintSeen ||
        settings.value.rotationMode != RotationMode.never ||
        services.favorites.value.length != 1) {
      return;
    }
    final l10n = AppL10n.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final media = MediaQuery.of(context);
    final wide =
        media.size.shortestSide >= 600 && media.size.width > media.size.height;
    try {
      await settings.update((s) => s.copyWith(rotationHintSeen: true));
    } on Object {
      // Without a saved «seen», it would come back with every favorite.
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.rotationHint),
          // An action keeps a SnackBar open until it is dismissed, unless it
          // is told not to.
          persist: false,
          duration: const Duration(seconds: 10),
          // Above the card, so «Aplicar» is not covered while it is up.
          margin: EdgeInsets.fromLTRB(
            PasteliaSpace.edge,
            0,
            PasteliaSpace.edge,
            (_cardAside || wide ? 0 : _cardHeight) + PasteliaSpace.edge,
          ),
          action: SnackBarAction(
            label: l10n.rotationHintAction,
            onPressed: () =>
                navigator.push(fadeRoute((_) => const RotationScreen())),
          ),
        ),
      );
  }

  String _errorMessage(AppL10n l10n, Object error) {
    if (error is WallpaperException) {
      return switch (error.code) {
        WallpaperError.denied => l10n.errorDenied,
        WallpaperError.io => l10n.errorIo,
        WallpaperError.unsupported => l10n.errorUnsupported,
        WallpaperError.unavailable => l10n.errorUnavailable,
        WallpaperError.invalidArguments ||
        WallpaperError.unknown => l10n.errorUnknown,
      };
    }
    return l10n.errorUnknown;
  }

  Future<void> _apply() async {
    // Two taps before the next frame must not start two exports, nor the
    // second tap of «Otra versión» that lands here after the sheet switched.
    if (!_idle || _applyGuarded) return;
    final l10n = AppL10n.of(context);
    final view = View.of(context);
    final target = _target;
    setState(() {
      _busy = _Busy.applying;
      _status = null;
    });
    _Status? status;
    var saved = _saved;
    try {
      final outcome = await _services.wallpaperApplier.apply(
        _recipe,
        target: target,
        view: view,
      );
      // A good moment to ask the store for a review, if the policy allows it.
      // The screen may be gone when the sheet would appear: then the review
      // is not asked and the quota is not consumed.
      unawaited(
        _services.review.maybeAskAfterSuccess(
          stillWanted: () =>
              mounted && ModalRoute.of(context)?.isCurrent == true,
        ),
      );
      switch (outcome) {
        case WallpaperOutcome.applied:
          status = (
            message: switch (target) {
              WallpaperTarget.home => l10n.appliedHome,
              WallpaperTarget.lock => l10n.appliedLock,
              WallpaperTarget.both => l10n.appliedBoth,
            },
            isError: false,
          );
        case WallpaperOutcome.appliedButNotRecorded:
          status = (message: l10n.appliedNotRecorded, isError: false);
        case WallpaperOutcome.saved:
          saved = true;
      }
    } on Object catch (error) {
      status = (message: _errorMessage(l10n, error), isError: true);
    }
    if (!mounted) return;
    setState(() {
      _busy = _Busy.none;
      _status = status;
      _saved = saved;
    });
  }

  Future<void> _saveImage() async {
    if (!_idle) return;
    final l10n = AppL10n.of(context);
    final view = View.of(context);
    setState(() {
      _busy = _Busy.saving;
      _status = null;
    });
    _Status status;
    try {
      await _services.wallpaperApplier.save(_recipe, view: view);
      // A good moment to ask the store for a review, if the policy allows it.
      // The screen may be gone when the sheet would appear: then the review
      // is not asked and the quota is not consumed.
      unawaited(
        _services.review.maybeAskAfterSuccess(
          stillWanted: () =>
              mounted && ModalRoute.of(context)?.isCurrent == true,
        ),
      );
      status = (message: l10n.imageSaved, isError: false);
    } on Object catch (error) {
      status = (message: _errorMessage(l10n, error), isError: true);
    }
    if (!mounted) return;
    setState(() {
      _busy = _Busy.none;
      _status = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final favorite = _services.favorites.contains(_recipe);
    // A tablet held wide: the card stands at the right, as tall as it needs,
    // so the style strip and «Aplicar» show without a second scroll.
    final wide =
        media.size.shortestSide >= 600 && media.size.width > media.size.height;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Status bar icons stay dark over the pastel wallpaper in both themes.
      value: wallpaperOverlayStyle,
      child: Scaffold(
        backgroundColor: t.placeholder,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Only the canvas is hidden from screen readers (inside the view),
            // so the notice of a style that is not ready stays readable.
            WallpaperView(
              recipe: _recipe,
              loadRenderer: widget.loadRenderer,
              // The notice and its button stay between the buttons on top and
              // the card, whatever its real height.
              noticeInsets: EdgeInsets.only(
                top: top + kMinTarget + PasteliaSpace.xs,
                bottom: _cardAside || wide ? 0 : _cardHeight,
                right: wide && !_cardAside ? 440 + PasteliaSpace.edge : 0,
              ),
            ),
            if (_preview)
              Positioned(
                top: top + 68,
                left: 0,
                right: 0,
                child: ExcludeSemantics(
                  child: IgnorePointer(
                    child: LauncherPreview(light: _previewLight),
                  ),
                ),
              ),
            Positioned(
              top: top,
              left: PasteliaSpace.edge,
              right: PasteliaSpace.edge,
              child: Row(
                children: [
                  PIconButton(
                    icon: PIcons.back,
                    label: l10n.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  // First of the group, so nothing else moves when the
                  // preview is switched on or off.
                  if (_preview) ...[
                    PIconButton(
                      icon: PIcons.contrast,
                      label: l10n.previewToneLight,
                      style: _previewLight
                          ? PIconButtonStyle.inverted
                          : PIconButtonStyle.surface,
                      selected: _previewLight,
                      onPressed: () =>
                          setState(() => _previewLight = !_previewLight),
                    ),
                    const SizedBox(width: PasteliaSpace.xs),
                  ],
                  PIconButton(
                    icon: _cardAside ? PIcons.chevronUp : PIcons.chevronDown,
                    label: _cardAside ? l10n.showCard : l10n.hideCard,
                    style: _cardAside
                        ? PIconButtonStyle.inverted
                        : PIconButtonStyle.surface,
                    selected: _cardAside,
                    onPressed: () => setState(() => _cardAside = !_cardAside),
                  ),
                  const SizedBox(width: PasteliaSpace.xs),
                  PIconButton(
                    icon: PIcons.eye,
                    label: l10n.previewToggle,
                    style: _preview
                        ? PIconButtonStyle.inverted
                        : PIconButtonStyle.surface,
                    selected: _preview,
                    onPressed: () => setState(() => _preview = !_preview),
                  ),
                  const SizedBox(width: PasteliaSpace.xs),
                  PIconButton(
                    icon: PIcons.heart,
                    label: favorite ? l10n.removeFavorite : l10n.addFavorite,
                    fill: favorite ? t.favorite : null,
                    iconColor: favorite ? t.favorite : null,
                    onPressed: _busy == _Busy.none ? _toggleFavorite : null,
                  ),
                ],
              ),
            ),
            // The card can be put aside to see the whole wallpaper. It stays out
            // of the tree, so nothing behind it is reached by accident.
            if (!_cardAside)
              Align(
                alignment: wide
                    ? Alignment.bottomRight
                    : Alignment.bottomCenter,
                child: _Measured(
                  onHeight: _cardMeasured,
                  child: PBottomCard(
                    atEnd: wide,
                    maxHeightFactor: wide ? 1 : 0.82,
                    // Room above for the buttons and a notice with its button.
                    reserveTop: wide
                        ? top +
                              kMinTarget +
                              PasteliaSpace.xs +
                              2 * PasteliaSpace.edge
                        : top + kMinTarget + PasteliaSpace.xs + 170,
                    footer: _saved ? null : _ApplyFooter(state: this),
                    child: _saved
                        ? _SavedPanel(state: this)
                        : _MainPanel(state: this),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Reports the height of its child after each frame it changes in.
class _Measured extends StatelessWidget {
  const _Measured({required this.onHeight, required this.child});

  final ValueChanged<double> onHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) onHeight(box.size.height);
    });
    return child;
  }
}

/// Name, palette, seed and the two quick actions.
class _Header extends StatelessWidget {
  const _Header({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final recipe = state._recipe;
    final idle = state._busy == _Busy.none;
    return Row(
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
                  ColorsShortcut(
                    colors: state._headerColors(recipe),
                    label: l10n.yourColors,
                    onPressed: idle && state._drawable
                        ? state._openColors
                        : null,
                  ),
                  const SizedBox(width: PasteliaSpace.xs),
                  Flexible(
                    child: Text(
                      recipe.variant == 0
                          ? l10n.seedLabel(recipe.seed)
                          : l10n.seedVersionLabel(recipe.seed, recipe.variant),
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
        PIconButton(
          icon: PIcons.refresh,
          label: l10n.anotherVersion,
          style: PIconButtonStyle.outline,
          onPressed: idle && !state._noMoreVersions && state._drawable
              ? state._anotherVersion
              : null,
        ),
        // Where the main button already saves to Photos (iOS) a second
        // export button would only repeat it.
        if (state._services.wallpaperApplier.supportsDirectApply) ...[
          const SizedBox(width: PasteliaSpace.xs),
          PIconButton(
            icon: PIcons.download,
            label: l10n.saveImage,
            style: PIconButtonStyle.outline,
            busy: state._busy == _Busy.saving,
            onPressed: idle && state._drawable ? state._saveImage : null,
          ),
        ],
      ],
    );
  }
}

class _MainPanel extends StatelessWidget {
  const _MainPanel({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final idle = state._busy == _Busy.none;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(state: state),
        const SizedBox(height: PasteliaSpace.xs),
        _VersionOptions(state: state),
        const SizedBox(height: PasteliaSpace.sm),
        PSegmented<_Tab>(
          value: state._tab,
          onChanged: state._setTab,
          options: [
            (value: _Tab.style, label: l10n.styleTab),
            (value: _Tab.retouch, label: l10n.retouch),
          ],
        ),
        const SizedBox(height: PasteliaSpace.sm),
        switch (state._tab) {
          _Tab.style => StyleStrip(
            recipe: state._recipe,
            recipeForStyle: state._recipeForStyle,
            styles: state.widget.styles,
            enabled: idle,
            onSelected: state._selectStyle,
            onViewAll: state._viewAllStyles,
          ),
          _Tab.retouch => _RetouchPanel(state: state),
        },
      ],
    );
  }
}

/// What the card is for: where to apply the wallpaper, the button that does it
/// and how it went. It stays below the scrolling part of the card, so on a
/// small phone the button is whole at first sight (QA 1.4.0, F2).
class _ApplyFooter extends StatelessWidget {
  const _ApplyFooter({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final idle = state._busy == _Busy.none;
    final direct = state._services.wallpaperApplier.supportsDirectApply;
    final status = state._status;
    final target = state._target;
    final applyLabel = state._busy == _Busy.applying
        ? (direct ? l10n.applying : l10n.savingToPhotos)
        : direct
        ? switch (target) {
            WallpaperTarget.home => l10n.applyHome,
            WallpaperTarget.lock => l10n.applyLock,
            WallpaperTarget.both => l10n.applyBoth,
          }
        : l10n.saveToPhotos;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status != null) ...[
          PStatusLine(message: status.message, isError: status.isError),
          const SizedBox(height: PasteliaSpace.sm),
        ],
        if (direct) ...[
          PSegmented<WallpaperTarget>(
            groupLabel: l10n.applyTo,
            value: target,
            onChanged: idle ? state._setTarget : null,
            options: [
              (value: WallpaperTarget.home, label: l10n.targetHome),
              (value: WallpaperTarget.lock, label: l10n.targetLock),
              (value: WallpaperTarget.both, label: l10n.targetBoth),
            ],
          ),
          const SizedBox(height: PasteliaSpace.sm),
        ],
        PButton(
          label: applyLabel,
          busy: state._busy == _Busy.applying,
          onPressed: idle && state._drawable ? state._apply : null,
        ),
      ],
    );
  }
}

/// «Conservar estos colores»: a checkbox next to «Otra versión». On, the next
/// versions change the composition and keep the palette, also for a plain
/// gallery wallpaper. The whole row is the target (48 dp at least), and its
/// text wraps with large type.
class _KeepColors extends StatelessWidget {
  const _KeepColors({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final keep = state._keepColors;
    void toggle() => state._setKeepColors(!keep);
    return Semantics(
      container: true,
      checked: keep,
      label: l10n.keepColors,
      hint: keep ? l10n.keepColorsOnHint : l10n.keepColorsOffHint,
      excludeSemantics: true,
      onTap: toggle,
      child: InkWell(
        onTap: toggle,
        borderRadius: BorderRadius.circular(PasteliaRadius.chip),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              PCheckMark(selected: keep),
              const SizedBox(width: PasteliaSpace.sm),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    l10n.keepColors,
                    style: PasteliaText.style(14, 20, 600, t.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Conservar estos colores» and «Volver al anterior» in one row, so the card
/// leaves room for the styles and the apply button on a small phone (QA 1.4.0,
/// F2). The way back is on only while the last change was «Otra versión». Its
/// place is always taken, dimmed when there is nothing to go back to: the card
/// is anchored at the bottom, so a button that grew in would push «Otra
/// versión» and the checkbox up under the finger of a second quick tap (QA
/// 1.3.0, F1).
class _VersionOptions extends StatelessWidget {
  const _VersionOptions({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: _KeepColors(state: state)),
      const SizedBox(width: PasteliaSpace.xs),
      PIconButton(
        icon: PIcons.undo,
        label: AppL10n.of(context).backToPrevious,
        style: PIconButtonStyle.outline,
        onPressed: state._previous != null && state._idle
            ? state._undoVersion
            : null,
      ),
    ],
  );
}

class _RetouchPanel extends StatelessWidget {
  const _RetouchPanel({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final recipe = state._recipe;
    final base = Recipe(seed: recipe.seed, style: recipe.style);
    final isDefault =
        recipe.softness == base.softness &&
        recipe.grain == base.grain &&
        recipe.amount == base.amount;
    final sliders = [
      _RetouchSlider(
        label: l10n.softness,
        value: recipe.softness,
        onChanged: state._idle
            ? (v) => state._setRecipe(recipe.copyWith(softness: v))
            : null,
      ),
      _RetouchSlider(
        label: l10n.grain,
        value: recipe.grain,
        onChanged: state._idle
            ? (v) => state._setRecipe(recipe.copyWith(grain: v))
            : null,
      ),
      _RetouchSlider(
        label: l10n.amount,
        value: recipe.amount,
        onChanged: state._idle
            ? (v) => state._setRecipe(recipe.copyWith(amount: v))
            : null,
      ),
    ];
    // Three columns as in the mockup, one under another with large text.
    final stacked = MediaQuery.textScalerOf(context).scale(12) > 14.5;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stacked)
          ...sliders
        else
          Row(
            children: [
              for (var i = 0; i < sliders.length; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                Expanded(child: sliders[i]),
              ],
            ],
          ),
        const SizedBox(height: PasteliaSpace.xs),
        Row(
          children: [
            Expanded(
              child: PButton(
                primary: false,
                height: kMinTarget,
                icon: PIcons.layers,
                label: l10n.yourColors,
                onPressed: state._busy == _Busy.none && state._drawable
                    ? state._openColors
                    : null,
              ),
            ),
            const SizedBox(width: PasteliaSpace.xs),
            Expanded(
              child: PButton(
                primary: false,
                height: kMinTarget,
                label: l10n.reset,
                onPressed: isDefault || !state._idle
                    ? null
                    : () => state._setRecipe(
                        recipe.copyWith(
                          softness: base.softness,
                          grain: base.grain,
                          amount: base.amount,
                        ),
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: PasteliaSpace.xs),
        // «Volver al original» sits beside «Copiar receta», both without an
        // icon so the pair is alike (they stack on large text), so the card is
        // no taller than before. Its place is always taken, dimmed while there
        // is nothing to go back to, so nothing below it jumps when it comes on.
        PButtonPair(
          first: PButton(
            primary: false,
            height: kMinTarget,
            label: l10n.backToOriginal,
            semanticsHint: l10n.backToOriginalHint,
            onPressed: state._idle && !state._isOriginal
                ? state._backToOriginal
                : null,
          ),
          second: PButton(
            primary: false,
            height: kMinTarget,
            label: l10n.copyRecipe,
            onPressed: state._idle && state._drawable
                ? state._copyRecipe
                : null,
          ),
        ),
      ],
    );
  }
}

class _RetouchSlider extends StatelessWidget {
  const _RetouchSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    final percent = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    ).format((value * 100).round());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PasteliaText.style(12, 16, 600, t.ink),
                ),
              ),
              Text(
                percent,
                style: PasteliaText.style(
                  12,
                  16,
                  500,
                  t.inkSecondary,
                  tabularFigures: true,
                ),
              ),
            ],
          ),
        ),
        Semantics(
          label: label,
          child: Slider(
            value: value,
            onChanged: onChanged,
            semanticFormatterCallback: (v) => percentLabel(context, v),
          ),
        ),
      ],
    );
  }
}

/// The instructions that follow «Guardar en Fotos» on iOS.
class _SavedPanel extends StatelessWidget {
  const _SavedPanel({required this.state});

  final _DetailScreenState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final steps = [l10n.savedStep1, l10n.savedStep2, l10n.savedStep3];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: t.primary,
                borderRadius: BorderRadius.circular(PasteliaRadius.button),
              ),
              alignment: Alignment.center,
              child: PIcon(
                PIcons.check,
                size: 24,
                color: t.onPrimary,
                strokeWidth: 2.4,
              ),
            ),
            const SizedBox(width: PasteliaSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(l10n.savedTitle, style: PasteliaText.title(t)),
                  ),
                  Text(l10n.savedSubtitle, style: PasteliaText.caption(t)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < steps.length; i++)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kMinTarget),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    border: Border.all(color: t.ink, width: 1.5),
                    borderRadius: BorderRadius.circular(PasteliaRadius.chip),
                  ),
                  alignment: Alignment.center,
                  child: ExcludeSemantics(
                    child: Text(
                      '${i + 1}',
                      style: PasteliaText.style(14, 18, 700, t.ink),
                    ),
                  ),
                ),
                const SizedBox(width: PasteliaSpace.sm),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: _BoldText(
                      steps[i],
                      style: PasteliaText.style(14.5, 20, 400, t.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (state._status case final status?) ...[
          PStatusLine(message: status.message, isError: status.isError),
          const SizedBox(height: 10),
        ],
        _KeepColors(state: state),
        const SizedBox(height: PasteliaSpace.xxs),
        Row(
          children: [
            Expanded(
              child: PButton(
                primary: false,
                label: l10n.anotherVersion,
                onPressed: state._noMoreVersions || !state._drawable
                    ? null
                    : state._anotherVersion,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PButton(
                label: l10n.done,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Renders `**bold**` spans from a localized string.
class _BoldText extends StatelessWidget {
  const _BoldText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final parts = text.split('**');
    final bold = PasteliaText.emphasized(style);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (var i = 0; i < parts.length; i++)
            TextSpan(text: parts[i], style: i.isOdd ? bold : null),
        ],
      ),
    );
  }
}
