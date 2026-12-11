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

/// Selects the favorite recipes in queue order, adding variants when available.
List<Recipe> favoriteRotationRecipes(Iterable<Recipe> favorites) =>
    _favoriteRecipes(favorites, 0);

List<Recipe> _favoriteRecipes(Iterable<Recipe> favorites, int generation) {
  final recipes = favorites.take(30).toList();
  if (recipes.length >= 3) return recipes;

  final originalCount = recipes.length;
  final codes = recipes.map((recipe) => recipe.toCode()).toSet();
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
      if (variant != null && codes.add(variant.toCode())) {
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

/// Publishes a complete queue for the wallpaper process. File names include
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
  // Completed PNGs can survive a pause, even before the manifest commits.
  final _stagedHashes = <String, String>{};
  Object? _stagedRegeneration;

  File get _manifest => File.fromUri(_queue.uri.resolve('manifest.json'));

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

  static int _nextCatalogIndex(Map<String, Object?> manifest) =>
      switch (manifest['nextCatalogIndex']) {
        final int value when value >= 0 => value,
        _ => 0,
      };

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
    // Legacy Surprise batches always had 14 entries and advanced the cursor.
    // A removal that switches from Favorites to Surprise must prune first.
    final wasSurprise = _wasSurprise(
      previous,
      entries.length,
      allowLegacy:
          effectiveSource == RotationSource.surprise && removedCode == null,
    );
    final List<Map<String, Object?>> kept;
    if (effectiveSource == RotationSource.favorites && !wasSurprise) {
      final codes = _favoriteRecipes(
        favorites,
        _favoriteGeneration(previous),
      ).map((recipe) => recipe.toCode()).toSet();
      kept = entries.where((entry) => codes.contains(entry['recipe'])).toList();
    } else if (effectiveSource == RotationSource.surprise && wasSurprise) {
      kept = removedCode == null
          ? entries
          : entries.where((entry) => entry['recipe'] != removedCode).toList();
    } else {
      kept = const [];
    }

    final pruned = kept.length != entries.length;
    if (preserveNonEmpty && pruned && kept.isEmpty) return;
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
    if (!pruned && excluded.length == exclusionsBefore) return;
    await _writeManifest(
      _manifest,
      utf8.encode(
        jsonEncode({
          ...previous,
          'source': effectiveSource.name,
          'queueRevision': _queueRevision(previous) + (pruned ? 1 : 0),
          if (excluded.isNotEmpty) 'surpriseExclusions': excluded.toList(),
          'entries': kept,
        }),
      ),
      canPublish: () => !cancelled(),
    );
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
    if (name is! String || !RegExp(r'^[0-9a-f]{64}\.png$').hasMatch(name)) {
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
    int count = defaultRotationCount,
    Object? regeneration,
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
      final previous = await _readManifest(_manifest);
      if (cancelled()) return;

      final previousEntries = _entries(previous);
      final previousCodes = previousEntries
          .map((entry) => entry['recipe'])
          .whereType<String>()
          .toList();
      final cachedHashes = {
        for (final entry in previousEntries) entry['file']: entry['sha256'],
        ..._stagedHashes,
      };
      final startIndex = _nextCatalogIndex(previous);
      var index = startIndex;
      var favoriteGeneration = _favoriteGeneration(previous);
      final surpriseExclusions = _surpriseExclusions(previous).toSet();
      final effectiveSource = _effectiveSource(source, favorites);
      final isSurprise = effectiveSource == RotationSource.surprise;
      final wasSurprise = _wasSurprise(
        previous,
        previousEntries.length,
        allowLegacy: true,
      );
      final List<Recipe> recipes;
      if (isSurprise) {
        final size = count.clamp(minRotationCount, maxRotationCount);
        // A legacy manifest without saved filters needs one fresh batch.
        final canKeep =
            regeneration == null &&
            wasSurprise &&
            previous['selectedSource'] == source.name &&
            previous.containsKey('style') &&
            previous.containsKey('family') &&
            previous['style'] == style &&
            previous['family'] == family?.name;
        final kept = canKeep
            ? previousCodes
                  .map(_decodeRecipe)
                  .whereType<Recipe>()
                  .take(size)
                  .toList()
            : <Recipe>[];
        recipes = kept;
        if (kept.length < size) {
          final (added, nextIndex) = await _surpriseRecipes(
            _catalog,
            index,
            style,
            family,
            size - kept.length,
            {...previousCodes, ...surpriseExclusions},
          );
          recipes.addAll(added);
          index = nextIndex;
        }
      } else {
        // A deferred prune leaves the outgoing Surprise batch published
        // until this manifest can carry its exclusions.
        if (wasSurprise) surpriseExclusions.addAll(previousCodes);
        var selected = _favoriteRecipes(favorites, favoriteGeneration);
        if (regeneration != null) {
          do {
            selected = _favoriteRecipes(favorites, ++favoriteGeneration);
          } while (selected
              .skip(favorites.length)
              .any((recipe) => previousCodes.contains(recipe.toCode())));
        }
        recipes = selected;
      }

      final planned =
          <({Recipe recipe, String code, File file, bool exists})>[];
      final previousByCode = {
        for (final entry in previousEntries) entry['recipe']: entry,
      };
      final generation = !isSurprise && favoriteGeneration > 0
          ? ':$favoriteGeneration'
          : '';
      // The bar counts the whole set: frames already on disk are done, so
      // growing 15 to 20 shows 15 of 20 rather than 0 of 5.
      var missing = 0;
      var done = 0;
      for (final recipe in recipes) {
        if (cancelled()) return;
        final code = recipe.toCode();
        final name =
            '${sha256.convert(utf8.encode('$width:$height:$code$generation'))}.png';
        final file = File.fromUri(_queue.uri.resolve(name));
        final exists =
            (regeneration == null || _stagedHashes.containsKey(name)) &&
            await file.exists();
        planned.add((recipe: recipe, code: code, file: file, exists: exists));
        if (exists) {
          done++;
        } else {
          missing++;
        }
      }
      final total = planned.length;

      if (cancelled()) return;
      await _deleteUnusedPngs({
        for (final entry in previousEntries) entry['file'],
        for (final frame in planned) frame.file.uri.pathSegments.last,
      });
      if (cancelled()) return;
      if (missing > 0) onProgress?.call(done, total);
      final entries = <Map<String, String>>[];
      for (final frame in planned) {
        // Give lifecycle events and the UI a turn between PNGs.
        await Future<void>.delayed(Duration.zero);
        if (cancelled()) return;
        final name = frame.file.uri.pathSegments.last;
        final String digest;
        if (frame.exists) {
          final cached = cachedHashes[name];
          digest = cached is String
              ? cached
              : (await sha256.bind(frame.file.openRead()).first).toString();
        } else {
          final png = await _render(frame.recipe, width, height);
          if (cancelled()) return;
          await writeAtomically(frame.file, png);
          digest = _stagedHashes[name] = sha256.convert(png).toString();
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
              'source': effectiveSource.name,
              'selectedSource': source.name,
              if (isSurprise) 'style': style,
              if (isSurprise) 'family': family?.name,
              if (favoriteGeneration > 0)
                'favoriteGeneration': favoriteGeneration,
              'queueRevision': _queueRevision(previous),
              if ((!isSurprise || index == startIndex) &&
                  surpriseExclusions.isNotEmpty)
                'surpriseExclusions': surpriseExclusions.toList(),
              'entries': entries,
            }),
          ),
          canPublish: () => !cancelled(),
        );
      });
      if (!published) return;
      _stagedHashes.clear();
      onPublished?.call();
      await _deleteUnusedPngs({for (final entry in entries) entry['file']});
    } finally {
      if (!published && retainInterruptedRenders?.call() != true) {
        await _discardStaged();
      }
    }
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
  int count,
  Set<String> seen,
) => Isolate.run(() {
  final recipes = <Recipe>[];
  while (recipes.length < count) {
    final recipe = catalog.recipeAt(index++, style: style, family: family);
    if (seen.add(recipe.toCode())) recipes.add(recipe);
  }
  return (recipes, index);
});
