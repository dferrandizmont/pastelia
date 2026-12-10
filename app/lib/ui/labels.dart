import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../catalog/color_family.dart';
import '../l10n/app_localizations.dart';

/// Visible name of a style. The ids are the registry's (`papel`, `vidrio`…).
String styleLabel(AppL10n l10n, String style) => switch (style) {
  'malla' => l10n.styleMalla,
  'papel' => l10n.styleRecorte,
  'modulo' => l10n.styleModulo,
  'relieve' => l10n.styleRelieve,
  'vidrio' => l10n.styleEsmerilado,
  'tinta' => l10n.styleTinta,
  'seda' => l10n.styleSeda,
  'capas' => l10n.styleCapas,
  'dunas' => l10n.styleDunas,
  'composicion' => l10n.styleComposicion,
  'bloques' => l10n.styleBloques,
  'organico' => l10n.styleOrganico,
  _ => style,
};

String familyLabel(AppL10n l10n, ColorFamily family) => switch (family) {
  ColorFamily.lilac => l10n.familyLilac,
  ColorFamily.pink => l10n.familyPink,
  ColorFamily.peach => l10n.familyPeach,
  ColorFamily.sand => l10n.familySand,
  ColorFamily.mint => l10n.familyMint,
  ColorFamily.aqua => l10n.familyAqua,
  ColorFamily.neutral => l10n.familyNeutral,
  ColorFamily.terrosa => l10n.familyTerrosa,
};

/// Family order in the gallery filter, as in the mockups, with neutral last.
const galleryFamilies = [
  ColorFamily.lilac,
  ColorFamily.pink,
  ColorFamily.mint,
  ColorFamily.sand,
  ColorFamily.peach,
  ColorFamily.aqua,
  ColorFamily.terrosa,
  ColorFamily.neutral,
];

/// A 0-1 value as a percentage in the format of the app's language.
String percentLabel(BuildContext context, double value) =>
    NumberFormat.percentPattern(Localizations.localeOf(context).toString())
        .format(value);
