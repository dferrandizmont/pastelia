import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/wallpaper_applier.dart';
import '../labels.dart';
import '../rotation_summary.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';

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
  });

  final Future<bool> Function() openWallpaperPicker;

  final Future<RotationWallpaperState> Function() getWallpaperState;

  @override
  State<RotationScreen> createState() => _RotationScreenState();
}

class _RotationScreenState extends State<RotationScreen>
    with WidgetsBindingObserver {
  /// `null` until Android has answered.
  RotationWallpaperState? _wallpaperState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkWallpaper();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the system wallpaper picker, the answer may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkWallpaper();
  }

  Future<void> _checkWallpaper() async {
    var state = RotationWallpaperState.none;
    // The rotation is hidden on iOS, which has no animated wallpaper to ask.
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        state = await widget.getWallpaperState();
      } on Object {
        state = RotationWallpaperState.unknown;
      }
    }
    if (mounted && _wallpaperState != state) {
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
    final summary = rotationSummary(
      settings,
      services.favorites.value.map((favorite) => favorite.recipe),
    );
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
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
              PScreenHeader(title: l10n.rotationTitle),
              const SizedBox(height: 14),
              _IntroCard(
                mode: settings.rotationMode,
                wallpaperState: _wallpaperState,
                summary: summary,
                preparing:
                    services.rotation != null &&
                    services.rotation!.firstQueuePublished.value != true,
                onOpenPicker:
                    services.rotation?.firstQueuePublished.value == true
                    ? () => _openPicker(context)
                    : null,
              ),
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
                        '${l10n.rotationSourceSurpriseDesc}\n'
                        '${_filtersNow(l10n, settings.galleryPosition)}',
                    selected:
                        settings.rotationSource == RotationSource.surprise,
                    onTap: () => _save(
                      context,
                      (s) =>
                          s.copyWith(rotationSource: RotationSource.surprise),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The gallery's current style and color filters, which «Sorpresa» follows.
  static String _filtersNow(AppL10n l10n, GalleryPosition position) {
    final parts = [
      if (position.style != null) styleLabel(l10n, position.style!),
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
    required this.onOpenPicker,
  });

  final RotationMode mode;

  final RotationWallpaperState? wallpaperState;
  final RotationSummary summary;

  /// The first queue of backgrounds is not published yet, so the picker
  /// cannot open. The button says so, with a quiet spinner, instead of just
  /// looking disabled.
  final bool preparing;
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
        ],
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
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title. $body',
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
