import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../catalog/catalog.dart';
import '../catalog/color_family.dart';
import '../data/atomic_file.dart';
import '../data/settings_store.dart';
import '../engine/recipe.dart';
import '../engine/rng.dart';

const _legacySurpriseQueueSize = 14;
final _queuePngName = RegExp(r'^[0-9a-f]{64}\.png$');

/// Selects the favorite recipes in queue order, adding variants when available.
///
/// [excludedVariants] are the codes of favorites that were removed and must not
/// come back as a version of another one. The queue publishes them in its
/// manifest, and everything that counts or shows the backgrounds of the
/// rotation passes the same set, so it never disagrees with what is played.
List<Recipe> favoriteRotationRecipes(
  Iterable<Recipe> favorites, {
  Set<String> excludedVariants = const {},
}) => _favoriteRecipes(favorites, 0, excludedVariants: excludedVariants);

/// Most removed versions kept in the manifest. A removed version can come
/// back through chains that are hard to predict (a refreshed version, a
/// favorite added and removed later), so none is dropped for being
/// unreachable: only the oldest ones go once the list is this long, far more
/// than anyone removes.
const kMaxFavoriteVariantExclusions = 256;

/// [exclusions] capped to the [kMaxFavoriteVariantExclusions] most recent
/// (insertion order).
Set<String> _cappedExclusions(Set<String> exclusions) {
  final overflow = exclusions.length - kMaxFavoriteVariantExclusions;
  if (overflow <= 0) return exclusions;
  return exclusions.skip(overflow).toSet();
}

List<Recipe> _favoriteRecipes(
  Iterable<Recipe> favorites,
  int generation, {
  Set<String> excludedVariants = const {},
}) {
  final recipes = favorites.take(30).toList();
  if (recipes.length >= 3) return recipes;

  final originalCount = recipes.length;
  final codes = {
    ...excludedVariants,
    ...recipes.map((recipe) => recipe.toCode()),
  };
  final variants = recipes.toList();
  var i = 0;
  while (recipes.length < 3 && variants.isNotEmpty) {
    var variant = variants[i].nextVersion(changePalette: false);
    while (variant != null && !codes.add(variant.toCode())) {
      variant = variant.nextVersion(changePalette: false);
    }
    if (variant == null) {
      variants.removeAt(i);
    } else {
      recipes.add(variant);
      variants[i] = variant;
      i++;
    }
    if (i == variants.length) i = 0;
  }
  if (generation == 0) return recipes;

  final refreshed = recipes.take(originalCount).toList();
  for (final recipe in recipes.skip(originalCount)) {
    final rng = Rng(
      recipe.seed ^ Rng(recipe.variant ^ generation).nextUint32(),
    );
    final palette = recipe.effectivePalette;
    for (var attempt = 0; attempt < 64; attempt++) {
      final seed = rng.nextUint32();
      if (seed == recipe.seed) continue;
      final variant = recipe
          .copyWith(
            seed: seed,
            paletteOverride: palette,
            organicoAccent: recipe.effectiveOrganicoAccent,
          )
          .anotherVersion(recipe.variant);
      if (variant == null) continue;
      if (codes.add(variant.toCode())) {
        refreshed.add(variant);
        break;
      }
    }
  }
  return refreshed;
}

typedef RotationPngRenderer = Future<Uint8List> Function(
  Recipe recipe,
  int width,
  int height,
);

typedef RotationManifestWriter = Future<bool> Function(
  File manifest,
  List<int> bytes, {
  required bool Function() canPublish,
});

/// Publishes queues for the wallpaper process. File names include
/// the render size, so the previous manifest stays usable during a refill.
final class RotationQueue {
  RotationQueue(
    Directory files,
    this._catalog,
    this._render, {
    this._writeManifest = writeAtomically,
  }) : _queue = Directory.fromUri(files.uri.resolve('rotation/queue/'));

  final Directory _queue;
  final Catalog _catalog;
  final RotationPngRenderer _render;
  final RotationManifestWriter _writeManifest;
  Future<void> _manifestUpdates = Future.value();
  Set<String> _excludedFavoriteVariants = const {};
  // Completed PNGs can survive a pause, even before the manifest commits.
  final _stagedHashes = <String, String>{};
  Object? _stagedRegeneration;

  File get _manifest => File.fromUri(_queue.uri.resolve('manifest.json'));

  /// The codes of removed favorites that cannot come back as a version.
  Set<String> get excludedFavoriteVariants => _excludedFavoriteVariants;

  bool canRenewFavoriteVersions(List<Recipe> favorites) =>
      favoriteRotationRecipes(
        favorites,
        excludedVariants: _excludedFavoriteVariants,
      ).length >
      favorites.length;

  static RotationSource _effectiveSource(
    RotationSource source,
    List<Recipe> favorites,
  ) => favorites.isEmpty ? RotationSource.surprise : source;

  static List<Map<String, Object?>> _entries(Map<String, Object?> manifest) => [
    if (manifest['entries'] case final List<Object?> entries)
      ...entries.whereType<Map<String, Object?>>(),
  ];

  static Iterable<String> _surpriseExclusions(Map<String, Object?> manifest) =>
      switch (manifest['surpriseExclusions']) {
        final List<Object?> codes => codes.whereType<String>(),
        _ => const [],
      };

  static Set<String> _favoriteVariantExclusions(
    Map<String, Object?> manifest,
  ) => switch (manifest['favoriteVariantExclusions']) {
    final List<Object?> codes => codes.whereType<String>().toSet(),
    _ => {},
  };

  static int _nextCatalogIndex(Map<String, Object?> manifest) =>
      switch (manifest['nextCatalogIndex']) {
        final int value when value >= 0 => value,
        _ => 0,
      };

  int _surpriseStartIndex(
    Map<String, Object?> previous,
    String? style,
    ColorFamily? family,
  ) {
    final index = _nextCatalogIndex(previous);
    if (index == 0 || previous.containsKey('catalogStyleCount')) return index;

    // Through 1.3.0 the mixed catalog had 12 slots, or 11 for pastel.
    // Favorites manifests did not keep the last Surprise filters.
    final oldStyle = previous.containsKey('style') ? previous['style'] : style;
    if (oldStyle != null) return index;
    final oldFamily = previous.containsKey('family')
        ? ColorFamily.values.asNameMap()[previous['family']]
        : family;
    final oldLength = oldFamily == null || oldFamily == ColorFamily.terrosa
        ? 12
        : 11;
    final newLength = _catalog.cycleLength(family: oldFamily);
    // Resume just after the last scanned slot, including any newly appended
    // styles in that cycle. Earlier cycles of old styles are already used.
    final last = index - 1;
    return (last ~/ oldLength) * newLength + last % oldLength + 1;
  }

  static int _favoriteGeneration(Map<String, Object?> manifest) =>
      switch (manifest['favoriteGeneration']) {
        final int value when value > 0 => value,
        _ => 0,
      };

  static bool _wasSurprise(
    Map<String, Object?> manifest,
    int entryCount, {
    required bool allowLegacy,
  }) {
    final source = manifest['source'];
    return source == RotationSource.surprise.name ||
        (source == null &&
            allowLegacy &&
            entryCount == _legacySurpriseQueueSize &&
            _nextCatalogIndex(manifest) >= _legacySurpriseQueueSize);
  }

  static bool _switchesFromSurprise(
    RotationSource source,
    List<Recipe> favorites,
    Map<String, Object?> previous,
    int entryCount,
  ) =>
      source == RotationSource.favorites &&
      favorites.isNotEmpty &&
      (entryCount > 0 || previous['lastFavoriteRemoval'] == true) &&
      _wasSurprise(previous, entryCount, allowLegacy: true);

  Future<void> _updateManifest(Future<void> Function() update) {
    final write = _manifestUpdates.then((_) => update());
    _manifestUpdates = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return write;
  }

  /// Publishes the compatible subset without waiting for any PNG renders.
  Future<void> prune({
    required RotationSource source,
    required List<Recipe> favorites,
    required bool Function() cancelled,
    String? removedCode,
    bool preserveNonEmpty = false,
  }) => _updateManifest(() async {
    if (cancelled()) return;
    final previous = await _readManifest(_manifest);
    final entries = _entries(previous);
    final effectiveSource = _effectiveSource(source, favorites);
    final switchingFromSurprise = _switchesFromSurprise(
      source,
      favorites,
      previous,
      entries.length,
    );
    _excludedFavoriteVariants = _favoriteVariantExclusions(previous);
    if (removedCode == null && switchingFromSurprise) return;
    final previousExclusions = _excludedFavoriteVariants;
    var variantExclusions = {...previousExclusions};
    if (removedCode != null) variantExclusions.add(removedCode);
    // Legacy Surprise batches always had 14 entries and advanced the cursor.
    // A removal that switches from Favorites to Surprise must prune first.
    final wasSurprise = _wasSurprise(
      previous,
      entries.length,
      allowLegacy:
          switchingFromSurprise ||
          (effectiveSource == RotationSource.surprise && removedCode == null),
    );
    final keepSurprise =
        wasSurprise &&
        (effectiveSource == RotationSource.surprise || switchingFromSurprise);
    final publishedSource = keepSurprise
        ? RotationSource.surprise
        : effectiveSource;
    final List<Map<String, Object?>> kept;
    if (effectiveSource == RotationSource.favorites && !wasSurprise) {
      final codes = _favoriteRecipes(
        favorites,
        _favoriteGeneration(previous),
        excludedVariants: variantExclusions,
      ).map((recipe) => recipe.toCode()).toSet();
      kept = entries.where((entry) => codes.contains(entry['recipe'])).toList();
    } else if (keepSurprise) {
      kept = removedCode == null
          ? entries
          : entries.where((entry) => entry['recipe'] != removedCode).toList();
    } else {
      kept = const [];
    }

    final pruned = kept.length != entries.length;
    if (preserveNonEmpty && pruned && kept.isEmpty) return;
    variantExclusions = _cappedExclusions(variantExclusions);
    final exclusionsChanged =
        variantExclusions.length != previousExclusions.length ||
        !variantExclusions.containsAll(previousExclusions);
    final excluded = _surpriseExclusions(previous).toSet();
    final exclusionsBefore = excluded.length;
    if (pruned) {
      final keptCodes = {for (final entry in kept) entry['recipe']};
      excluded.addAll(
        entries
            .map((entry) => entry['recipe'])
            .whereType<String>()
            .where((code) => !keptCodes.contains(code)),
      );
    }
    if (removedCode != null) excluded.add(removedCode);
    if (!pruned && !exclusionsChanged && excluded.length == exclusionsBefore) {
      return;
    }
    final lastFavoriteRemoval =
        removedCode != null &&
        source == RotationSource.favorites &&
        favorites.isEmpty &&
        !wasSurprise &&
        pruned;
    final published = await _writeManifest(
      _manifest,
      utf8.encode(
        jsonEncode({
          for (final MapEntry(:key, :value) in previous.entries)
            // Dropped when none of them can matter any more.
            if (key != 'favoriteVariantExclusions') key: value,
          'source': publishedSource.name,
          'queueRevision': _queueRevision(previous) + (pruned ? 1 : 0),
          if (lastFavoriteRemoval || previous['lastFavoriteRemoval'] == true)
            'lastFavoriteRemoval':
                lastFavoriteRemoval ||
                (!pruned && publishedSource == RotationSource.surprise),
          if (excluded.isNotEmpty) 'surpriseExclusions': excluded.toList(),
          if (variantExclusions.isNotEmpty)
            'favoriteVariantExclusions': variantExclusions.toList(),
          'entries': kept,
        }),
      ),
      canPublish: () => !cancelled(),
    );
    if (published) _excludedFavoriteVariants = variantExclusions;
  });

  static int _queueRevision(Map<String, Object?> manifest) =>
      switch (manifest['queueRevision']) {
        final int value => value,
        _ => 0,
      };

  Future<bool> hasPublishedEntries() async {
    final manifest = await _readManifest(_manifest);
    final entries = manifest['entries'];
    if (entries is! List<Object?> || entries.isEmpty) return false;
    final first = entries.first;
    if (first is! Map<String, Object?>) return false;
    final name = first['file'];
    if (name is! String || !_queuePngName.hasMatch(name)) {
      return false;
    }
    return File.fromUri(_queue.uri.resolve(name)).exists();
  }

  Future<void> rebuild({
    required RotationSource source,
    required List<Recipe> favorites,
    required String? style,
    required ColorFamily? family,
    required int width,
    required int height,
    required bool Function() cancelled,
    List<String> excluded = const [],
    int count = defaultRotationCount,
    Object? regeneration,
    bool Function()? paused,
    bool Function()? retainInterruptedRenders,
    void Function(int done, int total)? onProgress,
    void Function()? onPublished,
  }) async {
    bool stopped() => cancelled() || paused?.call() == true;
    final previous = await _readManifest(_manifest);
    if (cancelled()) return;
    final entryCount = _entries(previous).length;
    final firstSurprise =
        _effectiveSource(source, favorites) == RotationSource.surprise &&
        previous['lastFavoriteRemoval'] == true &&
        entryCount == 0;
    // An empty queue left by a removal shows the retired favorite until
    // something replaces it, so the first new favorite crosses a pause too.
    final removalPending =
        previous['lastFavoriteRemoval'] == true && entryCount == 0;
    final firstFavorite =
        (!stopped() || removalPending) &&
        _switchesFromSurprise(source, favorites, previous, entryCount);

    // Let the first PNG commit through a lifecycle pause. The remainder of
    // the batch can resume later from the published entries and cursor.
    if (firstSurprise || firstFavorite) {
      final published = await _rebuild(
        previous: previous,
        source: source,
        favorites: favorites,
        style: style,
        family: family,
        excluded: excluded,
        width: width,
        height: height,
        count: 1,
        firstOnly: true,
        regeneration: regeneration,
        cancelled: cancelled,
        onPublished: onPublished,
      );
      if (!published) return;
      regeneration = null;
    }
    if (stopped()) return;
    await _rebuild(
      previous: firstSurprise || firstFavorite
          ? await _readManifest(_manifest)
          : previous,
      source: source,
      favorites: favorites,
      style: style,
      family: family,
      excluded: excluded,
      width: width,
      height: height,
      count: count.clamp(minRotationCount, maxRotationCount),
      regeneration: regeneration,
      cancelled: stopped,
      retainInterruptedRenders: retainInterruptedRenders,
      onProgress: onProgress,
      onPublished: onPublished,
    );
  }

  Future<bool> _rebuild({
    required Map<String, Object?> previous,
    required RotationSource source,
    required List<Recipe> favorites,
    required String? style,
    required ColorFamily? family,
    required List<String> excluded,
    required int width,
    required int height,
    required int count,
    required Object? regeneration,
    required bool Function() cancelled,
    bool firstOnly = false,
    bool Function()? retainInterruptedRenders,
    void Function(int done, int total)? onProgress,
    void Function()? onPublished,
  }) async {
    var published = false;
    try {
      if (!identical(_stagedRegeneration, regeneration)) {
        await _discardStaged();
        _stagedRegeneration = regeneration;
      }
      if (cancelled()) return false;

      final previousEntries = _entries(previous);
      final previousCodes = previousEntries
          .map((entry) => entry['recipe'])
          .whereType<String>()
          .toList();
      final cachedHashes = {
        for (final entry in previousEntries) entry['file']: entry['sha256'],
        ..._stagedHashes,
      };
      var favoriteGeneration = _favoriteGeneration(previous);
      final surpriseExclusions = _surpriseExclusions(previous).toSet();
      final variantExclusions = _favoriteVariantExclusions(previous);
      final effectiveSource = _effectiveSource(source, favorites);
      final isSurprise = effectiveSource == RotationSource.surprise;
      final startIndex = isSurprise
          ? _surpriseStartIndex(previous, style, family)
          : _nextCatalogIndex(previous);
      var index = startIndex;
      final wasSurprise = _wasSurprise(
        previous,
        previousEntries.length,
        allowLegacy: true,
      );
      final List<Recipe> recipes;
      if (isSurprise) {
        // A legacy manifest without saved filters needs one fresh batch.
        final canKeep =
            regeneration == null &&
            wasSurprise &&
            previous['selectedSource'] == source.name &&
            previous.containsKey('style') &&
            previous.containsKey('family') &&
            previous['style'] == style &&
            previous['family'] == family?.name &&
            // A manifest without the list (1.3.0) hid no style.
            _sameStyles(previous['excluded'], excluded);
        final kept = canKeep
            ? previousCodes
                  .map(_decodeRecipe)
                  .whereType<Recipe>()
                  .take(count)
                  .toList()
            : <Recipe>[];
        recipes = kept;
        if (kept.length < count) {
          final (added, nextIndex) = await _surpriseRecipes(
            _catalog,
            index,
            style,
            family,
            excluded,
            count - kept.length,
            {...previousCodes, ...surpriseExclusions},
          );
          recipes.addAll(added);
          index = nextIndex;
        }
      } else {
        // A deferred prune leaves the outgoing Surprise batch published
        // until this manifest can carry its exclusions.
        if (wasSurprise) surpriseExclusions.addAll(previousCodes);
        List<Recipe> select(int generation) => _favoriteRecipes(
          favorites,
          generation,
          excludedVariants: variantExclusions,
        );
        var selected = select(favoriteGeneration);
        if (regeneration != null && selected.length > favorites.length) {
          do {
            selected = select(++favoriteGeneration);
          } while (selected
              .skip(favorites.length)
              .any((recipe) => previousCodes.contains(recipe.toCode())));
        }
        recipes = firstOnly ? selected.take(1).toList() : selected;
      }

      final planned =
          <({Recipe recipe, String code, File file, bool exists})>[];
      final previousByCode = {
        for (final entry in previousEntries) entry['recipe']: entry,
      };
      final sameSize =
          previous['width'] == width && previous['height'] == height;
      // The bar counts the whole set: frames already on disk are done, so
      // growing 15 to 20 shows 15 of 20 rather than 0 of 5.
      var missing = 0;
      var done = 0;
      for (final recipe in recipes) {
        if (cancelled()) return false;
        final code = recipe.toCode();
        final previousFile = previousByCode[code]?['file'];
        // Existing Favorites queues may include a generation in the PNG names.
        // Keep a PNG when its recipe and dimensions still match.
        final name =
            !isSurprise &&
                !wasSurprise &&
                sameSize &&
                previousFile is String &&
                _queuePngName.hasMatch(previousFile)
            ? previousFile
            : '${sha256.convert(utf8.encode('$width:$height:$code'))}.png';
        final file = File.fromUri(_queue.uri.resolve(name));
        final exists =
            (!isSurprise ||
                regeneration == null ||
                _stagedHashes.containsKey(name)) &&
            await file.exists();
        planned.add((recipe: recipe, code: code, file: file, exists: exists));
        if (exists) {
          done++;
        } else {
          missing++;
        }
      }
      final total = planned.length;

      if (cancelled()) return false;
      if (!firstOnly) {
        await _deleteUnusedPngs({
          for (final entry in previousEntries) entry['file'],
          for (final frame in planned) frame.file.uri.pathSegments.last,
        });
      }
      if (cancelled()) return false;
      if (missing > 0) onProgress?.call(done, total);
      final entries = <Map<String, String>>[];
      for (final frame in planned) {
        // Give lifecycle events and the UI a turn between PNGs.
        if (!firstOnly) await Future<void>.delayed(Duration.zero);
        if (cancelled()) return false;
        final name = frame.file.uri.pathSegments.last;
        final String digest;
        if (frame.exists) {
          final cached = cachedHashes[name];
          digest = cached is String
              ? cached
              : (await sha256.bind(frame.file.openRead()).first).toString();
        } else {
          final png = await _render(frame.recipe, width, height);
          if (cancelled()) return false;
          await writeAtomically(frame.file, png);
          digest = _stagedHashes[name] = await _digest(png);
          done++;
          if (!cancelled()) onProgress?.call(done, total);
        }
        final previousEntry = previousByCode[frame.code];
        // Older saved frames only identify the wallpaper by its original
        // filename. Keep that alias across repeated Favorites regenerations.
        final legacyFile =
            previousEntry?['legacyFile'] ?? previousEntry?['file'];
        entries.add({
          'file': name,
          'recipe': frame.code,
          'sha256': digest,
          if (!isSurprise && legacyFile is String && legacyFile != name)
            'legacyFile': legacyFile,
        });
      }

      await _updateManifest(() async {
        if (cancelled()) return;
        published = await _writeManifest(
          _manifest,
          utf8.encode(
            jsonEncode({
              'width': width,
              'height': height,
              'nextCatalogIndex': index,
              if (isSurprise)
                'catalogStyleCount': Catalog.styles.length
              else if (previous.containsKey('catalogStyleCount'))
                'catalogStyleCount': previous['catalogStyleCount'],
              'source': effectiveSource.name,
              'selectedSource': source.name,
              if (isSurprise) 'style': style,
              if (isSurprise) 'family': family?.name,
              if (isSurprise && excluded.isNotEmpty)
                'excluded': (excluded.toSet().toList()..sort()),
              if (favoriteGeneration > 0)
                'favoriteGeneration': favoriteGeneration,
              'queueRevision': _queueRevision(previous),
              // The replacement can be a new favorite if it was added
              // before the first Surprise PNG could be published.
              if (previous['lastFavoriteRemoval'] == true)
                'lastFavoriteRemoval': true,
              if ((firstOnly || !isSurprise || index == startIndex) &&
                  surpriseExclusions.isNotEmpty)
                'surpriseExclusions': surpriseExclusions.toList(),
              if (variantExclusions.isNotEmpty)
                'favoriteVariantExclusions': variantExclusions.toList(),
              'entries': entries,
            }),
          ),
          canPublish: () => !cancelled(),
        );
      });
      if (!published) return false;
      _stagedHashes.clear();
      onPublished?.call();
      await _deleteUnusedPngs({for (final entry in entries) entry['file']});
      return true;
    } finally {
      if (!published && retainInterruptedRenders?.call() != true) {
        await _discardStaged();
      }
    }
  }

  static bool _sameStyles(Object? saved, List<String> excluded) {
    final styles = switch (saved) {
      final List<Object?> ids => ids.whereType<String>().toSet(),
      _ => <String>{},
    };
    return styles.length == excluded.length && styles.containsAll(excluded);
  }

  static Recipe? _decodeRecipe(String code) {
    try {
      return Recipe.fromCode(code);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  Future<void> _deleteUnusedPngs(Set<Object?> keep) async {
    if (await _queue.exists()) {
      await for (final file in _queue.list(followLinks: false)) {
        final name = file.uri.pathSegments.last;
        if (file is File && name.endsWith('.png') && !keep.contains(name)) {
          await _delete(file);
        }
      }
    }
    _stagedHashes.removeWhere((name, _) => !keep.contains(name));
  }

  Future<void> _discardStaged() async {
    if (_stagedHashes.isEmpty) return;
    final published = {
      for (final entry in _entries(await _readManifest(_manifest)))
        entry['file'],
    };
    for (final name in _stagedHashes.keys) {
      if (!published.contains(name)) {
        await _delete(File.fromUri(_queue.uri.resolve(name)));
      }
    }
    _stagedHashes.clear();
  }

  static Future<Map<String, Object?>> _readManifest(File file) async {
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) return decoded;
    } on PathNotFoundException {
      // The first refill has no manifest yet.
    } on FormatException {
      // Replace a damaged manifest after rebuilding the queue.
    }
    return const {};
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on PathNotFoundException {
      // Already removed.
    }
  }
}

Future<(List<Recipe>, int)> _surpriseRecipes(
  Catalog catalog,
  int index,
  String? style,
  ColorFamily? family,
  List<String> excluded,
  int count,
  Set<String> seen,
) => Isolate.run(() {
  final recipes = <Recipe>[];
  while (recipes.length < count) {
    final recipe = catalog.recipeAt(
      index++,
      style: style,
      family: family,
      excluded: excluded,
    );
    if (seen.add(recipe.toCode())) recipes.add(recipe);
  }
  return (recipes, index);
});

/// The hash of a PNG of several megabytes, off the UI thread.
Future<String> _digest(Uint8List png) =>
    Isolate.run(() => sha256.convert(png).toString());
