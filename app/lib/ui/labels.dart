import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../catalog/color_family.dart';
import '../engine/recipe.dart';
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
  'cantos' => l10n.styleCantos,
  'prisma' => l10n.stylePrisma,
  'terrazo' => l10n.styleTerrazo,
  _ => style,
};

/// «All but Terrazzo» for one style left out, «All but 2» for more.
String allButLabel(AppL10n l10n, List<String> excluded) => excluded.length == 1
    ? l10n.filterAllButStyle(styleLabel(l10n, excluded.single))
    : l10n.filterAllBut(excluded.length);

/// The label of the button that opens the list of styles left out.
String hideStylesLabel(AppL10n l10n, List<String> excluded) =>
    switch (excluded.length) {
      0 => l10n.filterHideStyles,
      1 => l10n.filterHideStylesOne(styleLabel(l10n, excluded.single)),
      _ => l10n.filterHideStylesCount(excluded.length),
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

/// What a screen reader would call a wallpaper when it has no more to say.
String recipeLook(Recipe recipe) => '${recipe.style}:${recipe.seed}';

/// The looks that more than one of [recipes] has, which need [recipeDetail]
/// to be told apart: another version, own colors or an adjustment of the same
/// style and seed.
Set<String> sharedLooks(Iterable<Recipe> recipes) {
  final seen = <String>{};
  final shared = <String>{};
  for (final recipe in recipes) {
    if (!seen.add(recipeLook(recipe))) shared.add(recipeLook(recipe));
  }
  return shared;
}

/// What tells a wallpaper from another with the same style and seed: its
/// version, own colors or adjustments, and always its place in the list.
String recipeDetail(AppL10n l10n, Recipe recipe, int index, int count) {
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
