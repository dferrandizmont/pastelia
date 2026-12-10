import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Clock and icons in white, as a light launcher draws them over a dark
/// wallpaper. Only the simulation changes, never the wallpaper.
const _lightInk = Color(0xFFFFFFFF);
const _lightTile = Color(0x33FFFFFF);
const _lightTileBorder = Color(0x40FFFFFF);

/// An imitation of a launcher over the wallpaper: clock, date and icons.
class LauncherPreview extends StatelessWidget {
  const LauncherPreview({
    super.key,
    this.clockSize = 88,
    this.showApps = true,
    this.light = false,
  });

  final double clockSize;
  final bool showApps;

  /// Draws the clock and the icons light instead of dark, to check that they
  /// can still be read over this wallpaper.
  final bool light;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final t = PasteliaTokens.of(context);
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.MMMMEEEEd(locale).format(DateTime.now());
    // The sample time of the preview, written the way the language writes it.
    // It follows the phone's 12 or 24 hour preference. A lock screen clock
    // has no AM or PM beside it, so the 12 hour form is just h:mm.
    final sample = DateTime(2000, 1, 1, 10, 10);
    final clock = MediaQuery.alwaysUse24HourFormatOf(context)
        ? DateFormat.Hm(locale).format(sample)
        : DateFormat('h:mm', locale).format(sample);
    // The preview imitates the phone's own screen, so it ignores the app's
    // text scale and keeps the tone of the mockup in both themes.
    final ink = light ? _lightInk : t.previewInk;
    final tile = light ? _lightTile : t.previewTile;
    final tileBorder = light ? _lightTileBorder : t.previewTileBorder;
    final apps = [
      (PIcons.camera, l10n.sampleCamera),
      (PIcons.message, l10n.sampleMessages),
      (PIcons.phone, l10n.samplePhone),
      (PIcons.photos, l10n.samplePhotos),
    ];
    return MediaQuery.withNoTextScaling(
      child: Column(
        children: [
          Text(
            clock,
            style: PasteliaText.style(
              clockSize,
              clockSize,
              500,
              ink,
              letterSpacing: -clockSize * 0.04,
              tabularFigures: true,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            date,
            style: PasteliaText.style(clockSize > 80 ? 16 : 15, 22, 500, ink),
          ),
          if (showApps) ...[
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final (icon, name) in apps)
                  SizedBox(
                    width: 78,
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: tile,
                            borderRadius: BorderRadius.circular(
                              PasteliaRadius.tile,
                            ),
                            border: Border.all(color: tileBorder),
                          ),
                          alignment: Alignment.center,
                          child: PIcon(icon, size: 24, color: ink),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: PasteliaText.style(11, 14, 500, ink),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
