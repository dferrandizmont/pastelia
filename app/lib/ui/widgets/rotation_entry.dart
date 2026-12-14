import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../data/settings_store.dart';
import '../../engine/recipe.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/wallpaper_applier.dart';
import '../rotation_summary.dart';
import '../theme/tokens.dart';
import 'controls.dart';
import 'icons.dart';

/// The row that opens the rotation screen, with a one-line status: off, not
/// set yet, or how often it changes and how many backgrounds it cycles.
///
/// It asks Android for the wallpaper state itself, whenever the screen it is
/// on becomes the current one again and whenever the app comes back to the
/// foreground, so it never claims the rotation is on without confirmation.
/// Settings and Favoritos both show it.
class RotationEntry extends StatefulWidget {
  const RotationEntry({
    super.key,
    required this.favorites,
    required this.onTap,
    this.getWallpaperState = getRotationWallpaperState,
  });

  /// The saved favorites, which decide how many backgrounds the rotation has.
  final Iterable<Recipe> favorites;
  final VoidCallback onTap;
  final Future<RotationWallpaperState> Function() getWallpaperState;

  @override
  State<RotationEntry> createState() => _RotationEntryState();
}

class _RotationEntryState extends State<RotationEntry>
    with WidgetsBindingObserver {
  RotationWallpaperState? _wallpaperState;
  var _current = false;
  var _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (current && !_current) unawaited(_check());
    _current = current;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _current) unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _check() async {
    final request = ++_request;
    final state = await widget.getWallpaperState();
    if (mounted && request == _request && state != _wallpaperState) {
      setState(() => _wallpaperState = state);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final services = AppScope.of(context);
    final settings = services.settings.value;
    int count() => rotationSummary(
      settings,
      widget.favorites,
      excludedVariants:
          services.rotation?.favoriteVariantExclusions.value ?? const {},
    ).count;
    final mode = switch ((settings.rotationMode, _wallpaperState)) {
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
      onTap: widget.onTap,
      child: Material(
        color: t.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: widget.onTap,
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
