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

const surpriseQueueSize = 14;

/// Selects the favorite recipes in queue order, adding variants when available.
List<Recipe> favoriteRotationRecipes(Iterable<Recipe> favorites) {
  final recipes = favorites.take(30).toList();
  if (recipes.length >= 3) return recipes;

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
  return recipes;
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
  }) => _updateManifest(() async {
    if (cancelled()) return;
    final previous = await _readManifest(_manifest);
    final entries = _entries(previous);
    final effectiveSource = _effectiveSource(source, favorites);
    final previousSource = previous['source'];
    // Legacy Surprise batches always had 14 entries and advanced the cursor.
    // A removal that switches from Favorites to Surprise must prune first.
    final wasSurprise =
        previousSource == RotationSource.surprise.name ||
        (previousSource == null &&
            effectiveSource == RotationSource.surprise &&
            removedCode == null &&
            entries.length == surpriseQueueSize &&
            _nextCatalogIndex(previous) >= surpriseQueueSize);
    final List<Map<String, Object?>> kept;
    if (effectiveSource == RotationSource.favorites && !wasSurprise) {
      final codes = favoriteRotationRecipes(favorites)
          .map((recipe) => recipe.toCode())
          .toSet();
      kept = entries.where((entry) => codes.contains(entry['recipe'])).toList();
    } else if (effectiveSource == RotationSource.surprise && wasSurprise) {
      kept = removedCode == null
          ? entries
          : entries.where((entry) => entry['recipe'] != removedCode).toList();
    } else {
      kept = const [];
    }

    final pruned = kept.length != entries.length;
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
    void Function()? onPublished,
  }) async {
    final manifest = _manifest;
    final previous = await _readManifest(manifest);
    if (cancelled()) return;

    final previousEntries = _entries(previous);
    final cachedHashes = {
      for (final entry in previousEntries) entry['file']: entry['sha256'],
    };
    var index = _nextCatalogIndex(previous);
    final surpriseExclusions = _surpriseExclusions(previous).toList();
    final List<Recipe> recipes;
    final effectiveSource = _effectiveSource(source, favorites);
    if (effectiveSource == RotationSource.favorites) {
      recipes = favoriteRotationRecipes(favorites);
    } else {
      final result = await _surpriseRecipes(_catalog, index, style, family, {
        ...previousEntries.map((entry) => entry['recipe']).whereType<String>(),
        ...surpriseExclusions,
      });
      (recipes, index) = result;
    }

    final entries = <Map<String, String>>[];
    final created = <File>[];
    var published = false;
    try {
      for (final recipe in recipes) {
        // Give the UI a turn between PNGs, including batches with cache hits.
        await Future<void>.delayed(Duration.zero);
        if (cancelled()) return;
        final code = recipe.toCode();
        final name =
            '${sha256.convert(utf8.encode('$width:$height:$code'))}.png';
        final file = File.fromUri(_queue.uri.resolve(name));
        final exists = await file.exists();
        if (cancelled()) return;
        if (!exists) {
          final png = await _render(recipe, width, height);
          if (cancelled()) return;
          await writeAtomically(file, png);
          created.add(file);
        }
        final cached = exists ? cachedHashes[name] : null;
        final digest = cached is String
            ? cached
            : (await sha256.bind(file.openRead()).first).toString();
        entries.add({'file': name, 'recipe': code, 'sha256': digest});
      }

      await _updateManifest(() async {
        if (cancelled()) return;
        published = await _writeManifest(
          manifest,
          utf8.encode(
            jsonEncode({
              'width': width,
              'height': height,
              'nextCatalogIndex': index,
              'source': effectiveSource.name,
              'queueRevision': _queueRevision(previous),
              if (effectiveSource == RotationSource.favorites &&
                  surpriseExclusions.isNotEmpty)
                'surpriseExclusions': surpriseExclusions,
              'entries': entries,
            }),
          ),
          canPublish: () => !cancelled(),
        );
      });
      if (!published) return;
      onPublished?.call();
      final keep = {for (final entry in entries) entry['file']};
      await for (final file in _queue.list(followLinks: false)) {
        final name = file.uri.pathSegments.last;
        if (file is File && name.endsWith('.png') && !keep.contains(name)) {
          await _delete(file);
        }
      }
    } finally {
      if (!published) {
        for (final file in created) {
          await _delete(file);
        }
      }
    }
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
  Set<String> seen,
) => Isolate.run(() {
  final recipes = <Recipe>[];
  while (recipes.length < surpriseQueueSize) {
    final recipe = catalog.recipeAt(index++, style: style, family: family);
    if (seen.add(recipe.toCode())) recipes.add(recipe);
  }
  return (recipes, index);
});
