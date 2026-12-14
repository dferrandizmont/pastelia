import '../data/settings_store.dart';
import '../engine/recipe.dart';
import '../l10n/app_localizations.dart';
import '../rotation/rotation_queue.dart';

/// Where the backgrounds of the rotation end up coming from, once the favorites
/// are taken into account.
enum RotationOrigin {
  /// One background per favorite.
  favorites,

  /// One or two favorites, completed with other versions of them.
  favoritesPadded,

  /// New backgrounds from the gallery, with the gallery's filters.
  surprise,

  /// Favorites were chosen but there are none, so it falls back to Surprise.
  surpriseNoFavorites,
}

typedef RotationSummary = ({int count, RotationOrigin origin});

/// How many backgrounds the rotation will cycle through, and from where, for
/// the current settings and saved favorites.
///
/// [excludedVariants] are the removed favorites the queue will not bring back
/// as versions (`RotationController.favoriteVariantExclusions`); with them the
/// count is the one of the queue the service plays.
RotationSummary rotationSummary(
  AppSettings settings,
  Iterable<Recipe> favorites, {
  Set<String> excludedVariants = const {},
}) {
  if (settings.rotationSource == RotationSource.surprise) {
    return (count: settings.rotationCount, origin: RotationOrigin.surprise);
  }
  final count = favoriteRotationRecipes(
    favorites,
    excludedVariants: excludedVariants,
  ).length;
  if (count == 0) {
    return (
      count: settings.rotationCount,
      origin: RotationOrigin.surpriseNoFavorites,
    );
  }
  return (
    count: count,
    origin: count > favorites.take(30).length
        ? RotationOrigin.favoritesPadded
        : RotationOrigin.favorites,
  );
}

String rotationCountText(AppL10n l10n, RotationSummary summary) =>
    switch (summary.origin) {
      RotationOrigin.favorites => l10n.rotationCountFavorites(summary.count),
      RotationOrigin.favoritesPadded => l10n.rotationCountFavoritesPadded(
        summary.count,
      ),
      RotationOrigin.surprise => l10n.rotationCountSurprise(summary.count),
      RotationOrigin.surpriseNoFavorites => l10n.rotationCountNoFavorites(
        summary.count,
      ),
    };
