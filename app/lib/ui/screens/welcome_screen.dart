import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_scope.dart';
import '../../engine/recipe.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/controls.dart';
import '../widgets/icons.dart';
import '../widgets/wallpaper_view.dart';

/// First launch. It asks for nothing: no permissions, no account.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onStart});

  /// Called after the screen is marked as seen (or the attempt failed).
  final VoidCallback onStart;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static final _recipe = Recipe(seed: 6);
  var _starting = false;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await AppScope.of(context).settings
          .update((s) => s.copyWith(welcomeSeen: true));
    } on Object {
      // A read-only store cannot remember it. The app still opens.
    }
    if (mounted) widget.onStart();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final media = MediaQuery.of(context);
    final top = math.max(media.padding.top, 20.0) + 8;
    final direct = AppScope.of(context).wallpaperApplier.supportsDirectApply;
    final points = [
      (PIcons.shuffle, l10n.welcomeBrowseTitle, l10n.welcomeBrowseBody),
      (PIcons.sliders, l10n.welcomeTweakTitle, l10n.welcomeTweakBody),
      (
        PIcons.layers,
        l10n.welcomeApplyTitle,
        direct ? l10n.welcomeApplyBody : l10n.welcomeApplyBodyIos,
      ),
    ];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: wallpaperOverlayStyle,
      child: Scaffold(
        backgroundColor: t.placeholder,
        body: Stack(
          fit: StackFit.expand,
          children: [
            WallpaperView(recipe: _recipe, fade: false),
            Positioned(
              top: top,
              left: PasteliaSpace.edge,
              child: PTitleCard(l10n.appTitle),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: PBottomCard(
                maxHeightFactor: 0.9,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 6),
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.welcomeTitle,
                        style: PasteliaText.welcome(t),
                      ),
                    ),
                    const SizedBox(height: PasteliaSpace.lg),
                    for (final (icon, title, body) in points) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PIconTile(icon, size: 44),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: PasteliaText.style(
                                      16,
                                      22,
                                      600,
                                      t.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    body,
                                    style: PasteliaText.style(
                                      13.5,
                                      19,
                                      400,
                                      t.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: PasteliaSpace.md),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: PIcon(
                            PIcons.check,
                            size: 16,
                            color: t.ink,
                            strokeWidth: 2.6,
                          ),
                        ),
                        const SizedBox(width: PasteliaSpace.xs),
                        Expanded(
                          child: Text(
                            l10n.welcomeNoPermissions,
                            style: PasteliaText.style(
                              13,
                              19,
                              400,
                              t.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: PasteliaSpace.sm),
                    PButton(
                      label: l10n.welcomeStart,
                      busy: _starting,
                      onPressed: _start,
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
