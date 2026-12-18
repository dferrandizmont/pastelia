import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../data/settings_store.dart';
import '../../engine/recipe.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/wallpaper_applier.dart';
import '../../rotation/rotation_controller.dart';
import '../labels.dart';
import '../rotation_summary.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/thumbnail_tile.dart';
import 'detail_screen.dart';
import 'favorites_screen.dart';

/// Rotation settings. Reached from Favoritos once `kRotationEnabled` is on.
///
/// It explains the feature (an animated wallpaper that fades between
/// backgrounds), says how to switch it on, and lets the person choose when it
/// changes and where the backgrounds come from.
class RotationScreen extends StatefulWidget {
  const RotationScreen({
    super.key,
    this.openWallpaperPicker = openLiveWallpaperPicker,
    this.getWallpaperState = getRotationWallpaperState,
    this.getRecentRecipes = recentRotationRecipes,
  });

  final Future<bool> Function() openWallpaperPicker;

  final Future<RotationWallpaperState> Function() getWallpaperState;

  /// The last backgrounds the service showed, newest first.
  final Future<List<RecentRotationRecipe>> Function() getRecentRecipes;

  @override
  State<RotationScreen> createState() => _RotationScreenState();
}

class _RotationScreenState extends State<RotationScreen>
    with WidgetsBindingObserver {
  /// `null` until Android has answered.
  RotationWallpaperState? _wallpaperState;

  /// Only the newest answer about the wallpaper counts.
  var _wallpaperChecks = 0;

  /// This screen is the current route, not covered by another (the detail of
  /// a recent background, say).
  var _current = false;

  /// The mode seen last, to notice when the rotation is switched off or on.
  RotationMode? _mode;

  final _scroll = ScrollController();
  SettingsStore? _store;

  /// The count of the slider while it moves, until it is saved. Saving on
  /// every step would restart the rendering of the backgrounds each time.
  int? _draftCount;
  var _adjusting = false;
  Timer? _countTimer;

  /// A regeneration was asked for and has not ended yet.
  var _regenerating = false;

  /// The last backgrounds the service showed, newest first (at most six).
  List<RecentRotationRecipe> _recent = const [];
  var _recentLoads = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadRecent();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    _store = services.settings;
    _modeMayHaveChanged(services);
    // Asked when the screen opens and whenever it comes back to the front: the
    // detail of a recent background can set a still wallpaper over the
    // animated one without the app ever leaving the foreground.
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) unawaited(_checkWallpaper());
    _current = current;
  }

  /// Switching the rotation off empties what the service showed: the list is
  /// cleared and any answer still on its way is dropped, so it cannot come
  /// back when the rotation is switched on again. Switching it on asks again,
  /// once the controller has brought the files up to date.
  void _modeMayHaveChanged(AppServices services) {
    final mode = services.settings.value.rotationMode;
    final previous = _mode;
    _mode = mode;
    if (previous == null || previous == mode) return;
    if (mode == RotationMode.never) {
      _recentLoads++;
      _recent = const [];
    } else if (previous == RotationMode.never) {
      unawaited(_loadRecent(after: services.rotation?.synchronization));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // A step made with the keyboard or a screen reader is not lost if the
    // screen closes before the pause that saves it.
    if (_countTimer?.isActive ?? false) _commitCount();
    _countTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Back from the system wallpaper picker, the answer may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkWallpaper();
      _loadRecent();
    }
  }

  /// Asks the service for the backgrounds it showed last. Only the newest
  /// answer counts, and a failure leaves the row hidden. [after] holds the
  /// question until the controller has brought the service's files up to date.
  Future<void> _loadRecent({Future<void>? after}) async {
    final load = ++_recentLoads;
    var recent = const <RecentRotationRecipe>[];
    // Nothing is shown while the rotation is off, so there is nothing to ask.
    final off = _store?.value.rotationMode == RotationMode.never;
    if (!off && defaultTargetPlatform == TargetPlatform.android) {
      try {
        if (after != null) await after;
        recent = (await widget.getRecentRecipes()).take(_maxRecent).toList();
      } on Object {
        recent = const [];
      }
    }
    if (!mounted || load != _recentLoads) return;
    final same =
        recent.length == _recent.length &&
        [
          for (var i = 0; i < recent.length; i++)
            recent[i].recipe.toCode() == _recent[i].recipe.toCode(),
        ].every((equal) => equal);
    if (!same) setState(() => _recent = recent);
  }

  Future<void> _checkWallpaper() async {
    final check = ++_wallpaperChecks;
    var state = RotationWallpaperState.none;
    // The rotation is hidden on iOS, which has no animated wallpaper to ask.
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        state = await widget.getWallpaperState();
      } on Object {
        state = RotationWallpaperState.unknown;
      }
    }
    if (mounted && check == _wallpaperChecks && _wallpaperState != state) {
      setState(() => _wallpaperState = state);
    }
  }

  Future<void> _save(
    BuildContext context,
    AppSettings Function(AppSettings) change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppL10n.of(context).storageReadOnly;
    try {
      await AppScope.of(context).settings.update(change);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _countChanged(double value) {
    setState(() => _draftCount = value.round());
    // Dragging saves when the finger lifts. A step with the keyboard or a
    // screen reader has no end event, so it saves after a short pause.
    if (!_adjusting) {
      _countTimer?.cancel();
      _countTimer = Timer(const Duration(milliseconds: 600), _commitCount);
    }
  }

  void _countStarted(double _) {
    _adjusting = true;
    _countTimer?.cancel();
  }

  void _countEnded(double _) {
    _adjusting = false;
    _commitCount();
  }

  Future<void> _commitCount() async {
    _countTimer?.cancel();
    final count = _draftCount;
    final store = _store;
    if (count == null || store == null) return;
    if (count == store.value.rotationCount) {
      if (mounted) setState(() => _draftCount = null);
      return;
    }
    if (mounted) {
      await _save(context, (s) => s.copyWith(rotationCount: count));
    } else {
      // The screen is gone: save without a message to show.
      unawaited(
        store
            .update((s) => s.copyWith(rotationCount: count))
            .then<void>((_) {}, onError: (Object _) {}),
      );
      return;
    }
    // Stored, or refused by a read-only store: the slider follows the store.
    if (mounted && _draftCount == count) setState(() => _draftCount = null);
  }

  Future<void> _regenerate() async {
    final rotation = AppScope.of(context).rotation;
    if (rotation == null || _regenerating) return;
    final kind = rotation.regenerateKind;
    if (kind == RegenerateKind.nothingToRenew) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _RegenerateDialog(kind: kind),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final failure = AppL10n.of(context).rotationRegenerateFailed;
    setState(() => _regenerating = true);
    // The progress shows at the top, where the person was not looking.
    if (_scroll.hasClients) {
      unawaited(
        _scroll.animateTo(
          0,
          duration: shortDuration(context, 300),
          curve: Curves.easeOut,
        ),
      );
    }
    var result = RegenerateResult.failed;
    try {
      result = await rotation.regenerate();
    } on Object {
      // The controller logs its own failures; the person is told below.
    } finally {
      if (mounted) setState(() => _regenerating = false);
    }
    if (result == RegenerateResult.failed && mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  void _editFavorites() {
    Navigator.of(context).push(fadeRoute((_) => const FavoritesScreen()));
  }

  Future<void> _openPicker(BuildContext context) async {
    final services = AppScope.of(context);
    if (services.rotation?.firstQueuePublished.value != true ||
        services.settings.value.rotationMode == RotationMode.never) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final message = AppL10n.of(context).rotationPickerFailed;
    var opened = false;
    try {
      opened = await widget.openWallpaperPicker();
    } on Object {
      opened = false;
    }
    if (!opened && context.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final services = AppScope.of(context);
    final settings = services.settings.value;
    final rotation = services.rotation;
    final summary = rotationSummary(
      settings,
      services.favorites.value.map((favorite) => favorite.recipe),
      excludedVariants: rotation?.favoriteVariantExclusions.value ?? const {},
    );
    final shownCount = _draftCount ?? settings.rotationCount;
    // The count only matters where the backgrounds are new: Surprise, or
    // Favorites while there are none to rotate.
    final usesCount =
        summary.origin == RotationOrigin.surprise ||
        summary.origin == RotationOrigin.surpriseNoFavorites;
    final favorites = services.favorites;
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    return PStatusScrim(
      child: Scaffold(
        body: SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(
            PasteliaSpace.lg,
            top,
            20,
            media.padding.bottom + 24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PScreenHeader(title: l10n.rotationTitle),
              const SizedBox(height: 14),
              _IntroCard(
                mode: settings.rotationMode,
                wallpaperState: _wallpaperState,
                summary: summary,
                preparing:
                    services.rotation != null &&
                    services.rotation!.firstQueuePublished.value != true,
                progress: rotation?.progress,
                onOpenPicker:
                    services.rotation?.firstQueuePublished.value == true
                    ? () => _openPicker(context)
                    : null,
              ),
              if (settings.rotationMode != RotationMode.never &&
                  _recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                _RecentCard(
                  recent: _recent,
                  isFavorite: (recipe) => favorites.contains(recipe),
                  onOpen: (recipe) => DetailScreen.open(context, recipe),
                ),
              ],
              const SizedBox(height: 14),
              PCardGroup(
                title: l10n.rotationChange,
                children: [
                  PRadioRow(
                    label: l10n.rotationNever,
                    description: l10n.rotationNeverDesc,
                    selected: settings.rotationMode == RotationMode.never,
                    onTap: () => _save(
                      context,
                      (s) => s.copyWith(rotationMode: RotationMode.never),
                    ),
                  ),
                  PRadioRow(
                    label: l10n.rotationDaily,
                    description: l10n.rotationDailyDesc,
                    selected: settings.rotationMode == RotationMode.daily,
                    onTap: () => _save(
                      context,
                      (s) => s.copyWith(rotationMode: RotationMode.daily),
                    ),
                  ),
                  PRadioRow(
                    label: l10n.rotationOnUnlock,
                    description: l10n.rotationOnUnlockDesc,
                    selected: settings.rotationMode == RotationMode.onUnlock,
                    onTap: () => _save(
                      context,
                      (s) => s.copyWith(rotationMode: RotationMode.onUnlock),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              PCardGroup(
                title: l10n.rotationSource,
                children: [
                  PRadioRow(
                    label: l10n.rotationSourceFavorites,
                    description: l10n.rotationSourceFavoritesDesc,
                    selected:
                        settings.rotationSource == RotationSource.favorites,
                    onTap: () => _save(
                      context,
                      (s) =>
                          s.copyWith(rotationSource: RotationSource.favorites),
                    ),
                  ),
                  PRadioRow(
                    label: l10n.rotationSourceSurprise,
                    description:
                        '${l10n.rotationSourceSurpriseDesc(shownCount)}\n'
                        '${_filtersNow(l10n, settings)}',
                    selected:
                        settings.rotationSource == RotationSource.surprise,
                    onTap: () => _save(
                      context,
                      (s) =>
                          s.copyWith(rotationSource: RotationSource.surprise),
                    ),
                  ),
                  if (usesCount)
                    _CountRow(
                      count: shownCount,
                      selected:
                          settings.rotationSource == RotationSource.surprise,
                      noFavorites:
                          summary.origin ==
                              RotationOrigin.surpriseNoFavorites &&
                          settings.rotationSource == RotationSource.favorites,
                      onChangeStart: _countStarted,
                      onChanged: _countChanged,
                      onChangeEnd: _countEnded,
                    ),
                ],
              ),
              if (rotation != null) ...[
                const SizedBox(height: 14),
                PCardGroup(
                  title: l10n.rotationGenerateTitle,
                  children: [
                    ValueListenableBuilder<RotationProgress>(
                      valueListenable: rotation.progress,
                      builder: (context, progress, _) {
                        final busy = _regenerating || progress.isGenerating;
                        final on = settings.rotationMode != RotationMode.never;
                        return _GenerateRow(
                          kind: rotation.regenerateKind,
                          busy: busy,
                          rotationOn: on,
                          onPressed: on && !busy ? _regenerate : null,
                          onEditFavorites: _editFavorites,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The gallery's current style and color filters, which «Sorpresa» follows.
  static String _filtersNow(AppL10n l10n, AppSettings settings) {
    final position = settings.galleryPosition;
    final parts = [
      if (position.style != null) styleLabel(l10n, position.style!),
      // A fixed style has nothing left out.
      if (position.style == null && settings.excludedStyles.isNotEmpty)
        allButLabel(l10n, settings.excludedStyles),
      if (position.family != null) familyLabel(l10n, position.family!),
    ];
    return parts.isEmpty
        ? l10n.rotationFiltersNone
        : l10n.rotationFiltersNow(parts.join(' · '));
  }
}

/// What the rotation is, the two steps to get it going, and whether it is on.
class _IntroCard extends StatelessWidget {
  const _IntroCard({
    required this.mode,
    required this.wallpaperState,
    required this.summary,
    required this.preparing,
    required this.progress,
    required this.onOpenPicker,
  });

  final RotationMode mode;

  final RotationWallpaperState? wallpaperState;
  final RotationSummary summary;

  /// The first queue of backgrounds is not published yet, so the picker
  /// cannot open. The button says so, with a quiet spinner, instead of just
  /// looking disabled.
  final bool preparing;

  /// The rendering of the backgrounds, when the app can render them.
  final ValueListenable<RotationProgress>? progress;
  final VoidCallback? onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(PasteliaRadius.card),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(PasteliaSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ExcludeSemantics(child: PIconTile(PIcons.repeat, size: 44)),
                    const SizedBox(width: PasteliaSpace.sm),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.rotationIntroTitle,
                          style: PasteliaText.heading(t),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: PasteliaSpace.sm),
                Text(l10n.rotationIntroBody, style: PasteliaText.body(t)),
                const SizedBox(height: PasteliaSpace.sm),
                _Step(number: 1, text: l10n.rotationStep1),
                const SizedBox(height: PasteliaSpace.xs),
                _Step(number: 2, text: l10n.rotationStep2),
                if (mode != RotationMode.never &&
                    wallpaperState?.isApplied != true) ...[
                  const SizedBox(height: PasteliaSpace.sm),
                  // A live region, so TalkBack announces when it is ready.
                  Semantics(
                    liveRegion: true,
                    child: PButton(
                      primary: false,
                      height: kMinTarget,
                      busy: preparing,
                      label: preparing
                          ? l10n.rotationPreparing
                          : l10n.rotationSetWallpaper,
                      onPressed: onOpenPicker,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: t.line),
          _StateRow(
            mode: mode,
            wallpaperState: wallpaperState,
            summary: summary,
          ),
          if (progress case final progress?)
            ValueListenableBuilder<RotationProgress>(
              valueListenable: progress,
              builder: (context, value, _) => AnimatedSize(
                duration: shortDuration(context, 200),
                alignment: Alignment.topCenter,
                child: value.isGenerating
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Divider(height: 1, thickness: 1, color: t.line),
                          _ProgressRow(progress: value),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ),
        ],
      ),
    );
  }
}

/// «N of M» backgrounds made so far, with a bar. It shows while a batch is
/// rendering: the first one, a new count or a regeneration.
class _ProgressRow extends StatelessWidget {
  const _ProgressRow({required this.progress});

  final RotationProgress progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final known = progress.total > 0;
    final count = known
        ? l10n.rotationProgressCount(progress.done, progress.total)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PasteliaSpace.md,
        vertical: PasteliaSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                // Announced once, when the bar appears. The count is not live:
                // it would be read out again for every background.
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.rotationProgressTitle,
                    style: PasteliaText.rowStrong(t),
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: PasteliaSpace.sm),
                Text(
                  count,
                  style: PasteliaText.style(
                    14,
                    22,
                    600,
                    t.inkSecondary,
                    tabularFigures: true,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: PasteliaSpace.xs),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(PasteliaRadius.thumb),
              child: LinearProgressIndicator(
                value: known ? progress.done / progress.total : null,
                minHeight: 6,
                color: t.ink,
                backgroundColor: t.track,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How many new backgrounds to make, under the Surprise option it belongs to.
class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.count,
    required this.selected,
    required this.noFavorites,
    required this.onChangeStart,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final int count;

  /// Surprise is the chosen source, so the row shares its fill.
  final bool selected;

  /// Favorites is chosen but empty: the count still applies, and it says so.
  final bool noFavorites;
  final ValueChanged<double> onChangeStart;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    return Container(
      color: selected ? t.selectedFill : null,
      padding: const EdgeInsets.fromLTRB(
        PasteliaSpace.md,
        PasteliaSpace.sm,
        PasteliaSpace.md,
        PasteliaSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    l10n.rotationCountTitle,
                    style: PasteliaText.style(16, 22, 500, t.ink),
                  ),
                ),
                const SizedBox(width: PasteliaSpace.sm),
                Text(
                  '$count',
                  style: PasteliaText.style(
                    16,
                    22,
                    700,
                    t.ink,
                    tabularFigures: true,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            label: l10n.rotationCountTitle,
            child: SliderTheme(
              // The track starts under the text above it, not 22 px inside.
              data: SliderTheme.of(context).copyWith(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 14,
                ),
              ),
              child: Slider(
                value: count.toDouble(),
                min: minRotationCount.toDouble(),
                max: maxRotationCount.toDouble(),
                divisions: maxRotationCount - minRotationCount,
                onChangeStart: onChangeStart,
                onChanged: onChanged,
                onChangeEnd: onChangeEnd,
                semanticFormatterCallback: (value) =>
                    l10n.rotationCountValue(value.round()),
              ),
            ),
          ),
          Text(
            [
              if (noFavorites) l10n.rotationCountNoFavoritesNote,
              l10n.rotationCountHint,
            ].join(' '),
            style: PasteliaText.caption(t),
          ),
        ],
      ),
    );
  }
}

/// What the regenerate action does for the current source: a new batch, new
/// versions around the favorites, or nothing, which it explains instead of
/// offering a button that would only repeat the same backgrounds.
class _GenerateRow extends StatelessWidget {
  const _GenerateRow({
    required this.kind,
    required this.busy,
    required this.rotationOn,
    required this.onPressed,
    required this.onEditFavorites,
  });

  final RegenerateKind kind;
  final bool busy;
  final bool rotationOn;
  final VoidCallback? onPressed;
  final VoidCallback onEditFavorites;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    if (kind == RegenerateKind.nothingToRenew) {
      return Padding(
        padding: const EdgeInsets.all(PasteliaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.rotationNothingToRenew, style: PasteliaText.row(t)),
            const SizedBox(height: PasteliaSpace.xxs),
            Text(
              l10n.rotationNothingToRenewHint,
              style: PasteliaText.caption(t),
            ),
            const SizedBox(height: PasteliaSpace.sm),
            PButton(
              primary: false,
              height: 48,
              icon: PIcons.heart,
              label: l10n.rotationEditFavorites,
              onPressed: onEditFavorites,
            ),
          ],
        ),
      );
    }
    final renew = kind == RegenerateKind.renewVersions;
    return Padding(
      padding: const EdgeInsets.all(PasteliaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            renew ? l10n.rotationRenewDesc : l10n.rotationGenerateDesc,
            style: PasteliaText.caption(t),
          ),
          const SizedBox(height: PasteliaSpace.sm),
          PButton(
            primary: false,
            height: 48,
            icon: PIcons.refresh,
            busy: busy,
            label: renew ? l10n.rotationRenewVersions : l10n.rotationGenerate,
            onPressed: onPressed,
          ),
          if (!rotationOn) ...[
            const SizedBox(height: PasteliaSpace.xs),
            Text(
              l10n.rotationGenerateNeedsRotation,
              style: PasteliaText.caption(t),
            ),
          ],
        ],
      ),
    );
  }
}

/// Asks before the backgrounds made so far are thrown away.
class _RegenerateDialog extends StatelessWidget {
  const _RegenerateDialog({required this.kind});

  final RegenerateKind kind;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final renew = kind == RegenerateKind.renewVersions;
    return AlertDialog(
      title: Text(
        renew
            ? l10n.rotationRenewConfirmTitle
            : l10n.rotationGenerateConfirmTitle,
      ),
      content: Text(
        renew
            ? l10n.rotationRenewConfirmBody
            : l10n.rotationGenerateConfirmBody,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            renew ? l10n.rotationRenewConfirm : l10n.rotationGenerateConfirm,
          ),
        ),
      ],
    );
  }
}

/// How many recent backgrounds the row shows at most.
const _maxRecent = 6;

/// The last backgrounds the service showed, as tiles that open the detail
/// screen, where one can be saved to Favorites, tweaked or set. A small heart
/// marks the ones already saved.
class _RecentCard extends StatelessWidget {
  const _RecentCard({
    required this.recent,
    required this.isFavorite,
    required this.onOpen,
  });

  final List<RecentRotationRecipe> recent;
  final bool Function(Recipe recipe) isFavorite;
  final void Function(Recipe recipe) onOpen;

  /// Phone wallpaper proportions, and well over the 48 px touch target.
  static const _tileWidth = 72.0;
  static const _tileHeight = 128.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final shared = sharedLooks(recent.map((entry) => entry.recipe));
    return PCardGroup(
      title: l10n.rotationRecentTitle,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                PasteliaSpace.md,
                PasteliaSpace.md,
                PasteliaSpace.md,
                PasteliaSpace.sm,
              ),
              child: Text(
                l10n.rotationRecentDesc,
                style: PasteliaText.caption(t),
              ),
            ),
            SizedBox(
              height: _tileHeight + PasteliaSpace.md,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(
                  PasteliaSpace.md,
                  0,
                  PasteliaSpace.md,
                  PasteliaSpace.md,
                ),
                itemCount: recent.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: PasteliaSpace.xs),
                itemBuilder: (context, index) {
                  final recipe = recent[index].recipe;
                  final saved = isFavorite(recipe);
                  final style = styleLabel(l10n, recipe.style);
                  // Two recent backgrounds can share style and seed (the
                  // versions that fill out a single favorite do): then the
                  // label says what differs, and where each one is, as it
                  // does in Favorites.
                  final detail = shared.contains(recipeLook(recipe))
                      ? recipeDetail(l10n, recipe, index, recent.length)
                      : null;
                  final label = switch ((saved, detail)) {
                    (true, null) => l10n.rotationRecentOpenFavorite(
                      style,
                      recipe.seed,
                    ),
                    (true, final detail?) =>
                      l10n.rotationRecentOpenFavoriteAmong(
                        style,
                        recipe.seed,
                        detail,
                      ),
                    (false, null) => l10n.openWallpaper(style, recipe.seed),
                    (false, final detail?) => l10n.openWallpaperAmong(
                      style,
                      recipe.seed,
                      detail,
                    ),
                  };
                  return SizedBox(
                    width: _tileWidth,
                    child: ThumbnailTile(
                      key: ValueKey(recipe.toCode()),
                      recipe: recipe,
                      radius: PasteliaRadius.chip,
                      semanticsLabel: label,
                      onTap: () => onOpen(recipe),
                      overlay: saved ? const _SavedMark() : null,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A heart on a tile that is already in Favorites. The tile's own label says
/// so for screen readers.
class _SavedMark extends StatelessWidget {
  const _SavedMark();

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    return Positioned(
      top: PasteliaSpace.xxs,
      right: PasteliaSpace.xxs,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: t.surface,
              shape: BoxShape.circle,
              border: Border.all(color: t.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: PIcon(
                PIcons.heart,
                size: 14,
                color: t.favorite,
                fill: t.favorite,
                strokeWidth: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = PasteliaTokens.of(context);
    // The badge grows with the system text so the number never gets cut.
    final badge = MediaQuery.textScalerOf(context).scale(24);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Container(
            width: badge,
            height: badge,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: t.selectedFill,
              borderRadius: BorderRadius.circular(PasteliaRadius.chip),
            ),
            alignment: Alignment.center,
            child: Text(
              '$number',
              style: PasteliaText.style(13, 18, 700, t.ink),
            ),
          ),
        ),
        const SizedBox(width: PasteliaSpace.sm),
        Expanded(
          child: Text(text, style: PasteliaText.style(14, 21, 500, t.ink)),
        ),
      ],
    );
  }
}

/// The rotation's state: off, waiting for the animated wallpaper to be set, or
/// on. It only says «on» once Android confirms the wallpaper is applied.
class _StateRow extends StatelessWidget {
  const _StateRow({
    required this.mode,
    required this.wallpaperState,
    required this.summary,
  });

  final RotationMode mode;
  final RotationWallpaperState? wallpaperState;
  final RotationSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final frequency = switch (mode) {
      RotationMode.daily => l10n.rotationDaily,
      RotationMode.onUnlock => l10n.rotationOnUnlock,
      RotationMode.never => '',
    };
    final on = mode != RotationMode.never && wallpaperState?.isApplied == true;
    final (String title, String body) = switch ((mode, wallpaperState)) {
      (RotationMode.never, _) => (
        l10n.rotationStateOff,
        l10n.rotationStateOffBody,
      ),
      (_, RotationWallpaperState.unknown) => (
        l10n.rotationStateUnknown,
        l10n.rotationStateUnknownBody,
      ),
      (_, null) => (l10n.rotationStateChecking, l10n.rotationStateCheckingBody),
      (_, RotationWallpaperState.none) => (
        l10n.rotationStatePending,
        l10n.rotationStatePendingBody(frequency),
      ),
      (
        _,
        RotationWallpaperState.home ||
            RotationWallpaperState.lock ||
            RotationWallpaperState.both,
      ) =>
        (
          l10n.rotationStateOn,
          l10n.rotationStateOnBody(frequency, rotationCountText(l10n, summary)),
        ),
    };
    // Say it when only one screen changes (Android 14+ can tell; older
    // versions report «both»).
    final String? screens = mode == RotationMode.never
        ? null
        : switch (wallpaperState) {
            RotationWallpaperState.home => l10n.rotationStateOnlyHome,
            RotationWallpaperState.lock => l10n.rotationStateOnlyLock,
            _ => null,
          };
    return Semantics(
      container: true,
      liveRegion: true,
      label: screens == null ? '$title. $body' : '$title. $body. $screens',
      excludeSemantics: true,
      child: Container(
        color: on ? t.selectedFill : null,
        padding: const EdgeInsets.symmetric(
          horizontal: PasteliaSpace.md,
          vertical: PasteliaSpace.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: PIcon(
                on ? PIcons.check : PIcons.info,
                size: 18,
                color: t.ink,
                strokeWidth: 2.2,
              ),
            ),
            const SizedBox(width: PasteliaSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: PasteliaText.rowStrong(t)),
                  Text(body, style: PasteliaText.caption(t)),
                  if (screens != null)
                    Text(screens, style: PasteliaText.caption(t)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
