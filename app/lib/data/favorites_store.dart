import 'dart:convert';
import 'dart:io';

import '../engine/recipe.dart';
import '../engine/styles/styles.dart';
import 'versioned_store.dart';

final class Favorite {
  const Favorite._(this.code, this.addedAt);

  final String code;
  final DateTime addedAt;

  Recipe get recipe => Recipe.fromCode(code);
}

final class _SkippedFavorite extends Favorite {
  const _SkippedFavorite(super.code, super.addedAt, this.raw) : super._();

  final Map<String, Object?> raw;
}

final class FavoriteRemoval {
  const FavoriteRemoval._(this.entry, this.index, this._expected);

  final Favorite entry;
  final int index;
  final List<Favorite> _expected;
}

final class FavoritesImportResult {
  const FavoritesImportResult._({
    required this.added,
    required this.alreadyPresent,
    required this.preservedUnreadable,
  });

  /// New favorites available in this version.
  final int added;

  /// Records whose code was already stored or appeared earlier in the backup.
  final int alreadyPresent;

  /// New records retained verbatim for a version that can read them.
  final int preservedUnreadable;
}

final class FavoritesImportException extends FormatException {
  const FavoritesImportException();
}

final class FavoritesStore extends VersionedStore<List<Favorite>> {
  FavoritesStore._(super.file, super.value, this._clock);

  FavoritesStore.unavailable(Object error)
    : _clock = DateTime.now,
      super(File('favorites.json'), const [], error);

  final DateTime Function() _clock;

  static Future<FavoritesStore> open(
    Directory documents, {
    DateTime Function()? clock,
  }) => VersionedStore.openShared(
    File.fromUri(documents.uri.resolve('favorites.json')),
    (file, value) => FavoritesStore._(file, value, clock ?? DateTime.now),
    const <Favorite>[],
    _decode,
  );

  @override
  List<Favorite> get value => List.unmodifiable(
    super.value.where((favorite) => favorite is! _SkippedFavorite),
  );

  bool contains(Recipe recipe) {
    final code = recipe.toCode();
    return value.any((favorite) => favorite.code == code);
  }

  Future<void> add(Recipe recipe) => commit((current) {
    if (!_isPublished(recipe)) return current;
    final code = recipe.toCode();
    if (current.any((favorite) => favorite.code == code)) return current;
    return List.unmodifiable([...current, Favorite._(code, _clock().toUtc())]);
  });

  Future<void> remove(Recipe recipe) async {
    await removeByCode(recipe.toCode());
  }

  /// Publishes dependent state before the removal becomes visible.
  Future<void> Function(
    String code,
    Iterable<Favorite> remaining,
    Future<void> Function() publish,
  )?
  publishRemoval;

  /// Removes the favorite with [code] and returns the information needed to
  /// undo it, including its position among hidden entries of newer versions.
  Future<FavoriteRemoval?> removeByCode(String code) async {
    FavoriteRemoval? removed;
    await commit(
      (current) {
        final index = current.indexWhere(
          (favorite) => favorite is! _SkippedFavorite && favorite.code == code,
        );
        if (index < 0) return current;
        final next = List<Favorite>.unmodifiable([...current]..removeAt(index));
        removed = FavoriteRemoval._(current[index], index, next);
        return next;
      },
      publishWith: (next, publish) {
        final publishRemoval = this.publishRemoval;
        if (publishRemoval == null) return publish();
        return publishRemoval(
          code,
          next.where((favorite) => favorite is! _SkippedFavorite),
          publish,
        );
      },
    );
    return removed;
  }

  /// Each successful write replaces the immutable persisted snapshot.
  bool canRestore(FavoriteRemoval removal) =>
      identical(super.value, removal._expected);

  /// Restores the entry only if the removal's snapshot is still current when
  /// the queued write reaches the store.
  Future<void> restore(FavoriteRemoval removal) => commit((current) {
    if (!identical(current, removal._expected)) return current;
    return List.unmodifiable(
      [...current]..insert(removal.index, removal.entry),
    );
  });

  /// Both positions refer to items, with [to] the final index after the move.
  Future<void> move(int from, int to) => commit((current) {
    final visible = [
      for (var i = 0; i < current.length; i++)
        if (current[i] is! _SkippedFavorite) i,
    ];
    RangeError.checkValidIndex(from, visible, 'from');
    RangeError.checkValidIndex(to, visible, 'to');
    if (from == to) return current;
    final reordered = [for (final index in visible) current[index]];
    reordered.insert(to, reordered.removeAt(from));
    final next = [...current];
    for (var i = 0; i < visible.length; i++) {
      next[visible[i]] = reordered[i];
    }
    return List.unmodifiable(next);
  });

  /// Includes the hidden records this version cannot display.
  bool get hasExportableFavorites => super.value.isNotEmpty;

  String exportJson() => encode(super.value);

  /// Called after every valid import of a backup, even when it adds no
  /// favorite: an import is a moment of checking the data, not of using the
  /// app.
  void Function()? onImported;

  /// Validates the whole backup before appending any previously unseen recipe.
  Future<FavoritesImportResult> importJson(String source) async {
    final List<Favorite> incoming;
    try {
      incoming = _decode(decodeVersionedJson(source), importing: true);
    } on FormatException {
      throw const FavoritesImportException();
    }

    late FavoritesImportResult result;
    await commit((current) {
      final seen = {for (final favorite in current) favorite.code};
      final additions = <Favorite>[];
      var unreadable = 0;
      for (final favorite in incoming) {
        if (!seen.add(favorite.code)) continue;
        additions.add(favorite);
        if (favorite is _SkippedFavorite) unreadable++;
      }
      result = FavoritesImportResult._(
        added: additions.length - unreadable,
        alreadyPresent: incoming.length - additions.length,
        preservedUnreadable: unreadable,
      );
      return additions.isEmpty
          ? current
          : List.unmodifiable([...current, ...additions]);
    });
    // The import happened, even when it added nothing: the backup was
    // checked all the same.
    onImported?.call();
    return result;
  }

  @override
  String encode(List<Favorite> entries) => jsonEncode({
    'version': schemaVersion,
    'favorites': [
      for (final entry in entries)
        if (entry is _SkippedFavorite)
          entry.raw
        else
          {'code': entry.code, 'addedAt': entry.addedAt.toIso8601String()},
    ],
  });

  static List<Favorite> _decode(
    Map<String, Object?> json, {
    bool importing = false,
  }) {
    final entries = json['favorites'];
    if (entries is! List) throw const FormatException('Invalid favorites');
    final seen = <String>{};
    final favorites = <Favorite>[];
    for (final entry in entries) {
      if (entry is! Map<String, Object?> ||
          entry['code'] is! String ||
          entry['addedAt'] is! String) {
        throw const FormatException('Invalid favorite');
      }
      final timestamp = entry['addedAt']! as String;
      final addedAt = DateTime.tryParse(timestamp)?.toUtc();
      if (addedAt == null) {
        throw const FormatException('Invalid favorite timestamp');
      }
      final rawCode = entry['code']! as String;
      final recipe = _tryRecipe(rawCode);
      if (recipe == null &&
          importing &&
          !Recipe.hasUnsupportedCodePrefix(rawCode)) {
        throw const FormatException('Invalid favorite recipe');
      }
      if (recipe == null || !_isPublished(recipe)) {
        favorites.add(_SkippedFavorite(rawCode, addedAt, entry));
      } else {
        final code = recipe.toCode();
        if (importing || seen.add(code)) {
          favorites.add(Favorite._(code, addedAt));
        }
      }
    }
    return List.unmodifiable(favorites);
  }

  static bool _isPublished(Recipe recipe) =>
      styleFor(recipe.style, engineVersion: recipe.engineVersion)!.available;

  static Recipe? _tryRecipe(String code) {
    try {
      return Recipe.fromCode(code);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
