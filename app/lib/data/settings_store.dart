import 'dart:convert';
import 'dart:io';

import '../catalog/catalog.dart';
import '../catalog/color_family.dart';
import '../engine/recipe.dart';
import '../platform/wallpaper_target.dart';
import 'versioned_store.dart';

enum AppTheme { system, light, dark }

enum AppLanguage { system, es, en }

enum RotationMode { never, daily, onUnlock }

enum RotationSource { favorites, surprise }

const minRotationCount = 5;
const maxRotationCount = 50;
const defaultRotationCount = 14;

typedef LastApplied = ({Recipe recipe, WallpaperTarget target});
typedef GalleryPosition = ({
  int index,
  String? style,
  ColorFamily? family,
  String? code,

  /// The styles hidden in the mixed gallery this place belongs to, as
  /// [excludedStylesKey] writes them; empty when none, and always empty with
  /// a fixed [style].
  String excluded,
});

/// Most positions of other gallery filters kept next to [AppSettings.galleryPosition].
const maxGalleryFilterPositions = 32;

/// The key of a gallery filter (style, color family and, in the mixed
/// gallery, the hidden styles) in the saved positions. «All» and «all but
/// some» are different filters, each with its own place. Without hidden
/// styles the key is the one 1.3.0 wrote.
String galleryFilterKey(
  String? style,
  ColorFamily? family, [
  String excluded = '',
]) {
  final key = '${style ?? '*'}|${family?.name ?? '*'}';
  return style != null || excluded.isEmpty ? key : '$key|-$excluded';
}

/// The hidden styles as one stable string, for comparing and for keys.
String excludedStylesKey(Iterable<String> excluded) =>
    (excluded.toSet().toList()..sort()).join(',');

/// Where the places in [position] are filed: its own filter.
String galleryPositionKey(GalleryPosition position) =>
    galleryFilterKey(position.style, position.family, position.excluded);

final class AppSettings {
  AppSettings({
    this.theme = AppTheme.system,
    this.language = AppLanguage.system,
    this.welcomeSeen = false,
    this.rotationMode = RotationMode.never,
    this.rotationSource = RotationSource.favorites,
    int rotationCount = defaultRotationCount,
    this.rotationHintSeen = false,
    this.lastApplied,
    this.galleryPosition = (
      index: 0,
      style: null,
      family: null,
      code: null,
      excluded: '',
    ),
    List<GalleryPosition> galleryFilterPositions = const [],
    Iterable<String> excludedStyles = const [],
  }) : galleryFilterPositions = List.unmodifiable(galleryFilterPositions),
       excludedStyles = Catalog.normalizeExcluded(excludedStyles),
       rotationCount = rotationCount.clamp(minRotationCount, maxRotationCount);

  final AppTheme theme;
  final AppLanguage language;
  final bool welcomeSeen;
  final RotationMode rotationMode;
  final RotationSource rotationSource;
  final int rotationCount;

  /// The «rotate your favorites» hint after the first favorite was shown.
  final bool rotationHintSeen;
  final LastApplied? lastApplied;

  /// Where the gallery was left: the last place, in the filter it was in.
  /// 1.3.0 saved only this one, and 1.3.0 still reads it.
  final GalleryPosition galleryPosition;

  /// The place left in each gallery filter, the oldest first. A filter left
  /// at its start has none. [galleryPosition] holds the last one too, so the
  /// filter a 1.3.0 file was left in is still found without this list, and it
  /// wins over an older entry of the same filter.
  final List<GalleryPosition> galleryFilterPositions;

  /// The styles the person does not want to see in the mixed gallery, the
  /// Surprise rotation and «Sorpresa». Sorted, without repeats, never all of
  /// them. A file without it (1.3.0) hides none.
  final List<String> excludedStyles;

  /// The place saved for the filter of [style], [family] and the hidden
  /// styles [excluded] (as [excludedStylesKey] writes them), if any.
  GalleryPosition? positionFor(
    String? style,
    ColorFamily? family, [
    String excluded = '',
  ]) {
    final key = galleryFilterKey(style, family, excluded);
    // The last place is always the newest of its filter, even when a 1.3.0
    // run moved it after the list was written.
    final last = galleryPosition;
    if (galleryPositionKey(last) == key) return last;
    for (final position in galleryFilterPositions.reversed) {
      if (galleryPositionKey(position) == key) return position;
    }
    return null;
  }

  /// [galleryFilterPositions] with [position] as the newest of its filter,
  /// to be saved together with it as the new [galleryPosition]. The place
  /// being replaced is folded in first: it is what a 1.3.0 file holds, and it
  /// would be lost for good when the gallery moves to another filter.
  /// A position at the start of its filter is not kept: it is the default.
  List<GalleryPosition> withFilterPosition(GalleryPosition position) {
    final byFilter = <String, GalleryPosition>{};
    for (final other in [
      ...galleryFilterPositions,
      if (galleryPosition.index > 0) galleryPosition,
    ]) {
      final key = galleryPositionKey(other);
      byFilter.remove(key);
      byFilter[key] = other;
    }
    final key = galleryPositionKey(position);
    byFilter.remove(key);
    if (position.index > 0) byFilter[key] = position;
    final kept = byFilter.values.toList();
    return kept.length <= maxGalleryFilterPositions
        ? kept
        : kept.sublist(kept.length - maxGalleryFilterPositions);
  }

  AppSettings copyWith({
    AppTheme? theme,
    AppLanguage? language,
    bool? welcomeSeen,
    RotationMode? rotationMode,
    RotationSource? rotationSource,
    int? rotationCount,
    bool? rotationHintSeen,
    LastApplied? lastApplied,
    GalleryPosition? galleryPosition,
    List<GalleryPosition>? galleryFilterPositions,
    Iterable<String>? excludedStyles,
  }) => AppSettings(
    theme: theme ?? this.theme,
    language: language ?? this.language,
    welcomeSeen: welcomeSeen ?? this.welcomeSeen,
    rotationMode: rotationMode ?? this.rotationMode,
    rotationSource: rotationSource ?? this.rotationSource,
    rotationCount: rotationCount ?? this.rotationCount,
    rotationHintSeen: rotationHintSeen ?? this.rotationHintSeen,
    lastApplied: lastApplied ?? this.lastApplied,
    galleryPosition: galleryPosition ?? this.galleryPosition,
    galleryFilterPositions:
        galleryFilterPositions ?? this.galleryFilterPositions,
    excludedStyles: excludedStyles ?? this.excludedStyles,
  );
}

final class SettingsStore extends VersionedStore<AppSettings> {
  SettingsStore._(super.file, super.value);

  SettingsStore.unavailable(Object error)
    : super(File('settings.json'), AppSettings(), error);

  static Future<SettingsStore> open(Directory documents) =>
      VersionedStore.openShared(
        File.fromUri(documents.uri.resolve('settings.json')),
        SettingsStore._,
        AppSettings(),
        _decode,
      );

  Future<void> update(AppSettings Function(AppSettings) change) =>
      commit(change);

  Future<void> recordApplied(Recipe recipe, WallpaperTarget target) => update(
    (settings) =>
        settings.copyWith(lastApplied: (recipe: recipe, target: target)),
  );

  @override
  String encode(AppSettings settings) => jsonEncode({
    'version': schemaVersion,
    'theme': settings.theme.name,
    'language': settings.language.name,
    'welcomeSeen': settings.welcomeSeen,
    'rotationMode': settings.rotationMode.name,
    'rotationSource': settings.rotationSource.name,
    'rotationCount': settings.rotationCount,
    'rotationHintSeen': settings.rotationHintSeen,
    'galleryPosition': _encodePosition(settings.galleryPosition),
    'galleryFilterPositions': [
      for (final position in settings.galleryFilterPositions)
        _encodePosition(position),
    ],
    if (settings.excludedStyles.isNotEmpty)
      'excludedStyles': settings.excludedStyles,
    if (settings.lastApplied case final applied?)
      'lastApplied': {
        'code': applied.recipe.toCode(),
        'target': applied.target.name,
      },
  });

  static Map<String, Object?> _encodePosition(GalleryPosition position) => {
    'index': position.index,
    'style': position.style,
    'family': position.family?.name,
    'code': position.code,
    if (position.excluded.isNotEmpty) 'excluded': position.excluded.split(','),
  };

  static AppSettings _decode(Map<String, Object?> json) {
    final last = json['lastApplied'];
    if (last != null &&
        (last is! Map<String, Object?> || last['code'] is! String)) {
      throw const FormatException('Invalid last applied wallpaper');
    }
    if (json['welcomeSeen'] is! bool) {
      throw const FormatException('Invalid settings flags');
    }
    final applied = last as Map<String, Object?>?;
    return AppSettings(
      theme: _readEnum(AppTheme.values, json['theme']),
      language: _readEnum(AppLanguage.values, json['language']),
      welcomeSeen: json['welcomeSeen']! as bool,
      rotationMode: _readEnum(RotationMode.values, json['rotationMode']),
      rotationSource: switch (json['rotationSource']) {
        null || 'favorites' => RotationSource.favorites,
        'surprise' || 'selectedStyles' || 'all' => RotationSource.surprise,
        final source => _readEnum(RotationSource.values, source),
      },
      rotationCount: switch (json['rotationCount']) {
        final int count => count,
        _ => defaultRotationCount,
      },
      rotationHintSeen: json['rotationHintSeen'] == true,
      galleryPosition: _readGalleryPosition(json['galleryPosition']),
      galleryFilterPositions: _readFilterPositions(
        json['galleryFilterPositions'],
      ),
      excludedStyles: _readStyleIds(json['excludedStyles']),
      lastApplied: applied == null
          ? null
          : (
              recipe: Recipe.fromCode(applied['code']! as String),
              target: _readEnum(WallpaperTarget.values, applied['target']),
            ),
    );
  }

  /// The saved places of the filters. What cannot be read is dropped, never
  /// an error: the gallery only starts that filter at its beginning.
  static List<GalleryPosition> _readFilterPositions(Object? data) {
    if (data is! List<Object?>) return const [];
    final byFilter = <String, GalleryPosition>{};
    for (final item in data) {
      if (item is! Map<String, Object?>) continue;
      final position = _readGalleryPosition(item);
      if (position.index <= 0) continue;
      final key = galleryPositionKey(position);
      byFilter.remove(key);
      byFilter[key] = position;
    }
    final positions = byFilter.values.toList();
    return positions.length <= maxGalleryFilterPositions
        ? positions
        : positions.sublist(positions.length - maxGalleryFilterPositions);
  }

  /// The style ids of a saved list. What is not an id is dropped: a damaged
  /// list hides nothing rather than failing, and 1.3.0 files have none.
  static List<String> _readStyleIds(Object? data) => [
    if (data is List<Object?>) ...data.whereType<String>(),
  ];

  static GalleryPosition _readGalleryPosition(Object? data) {
    if (data is! Map<String, Object?>) {
      return (index: 0, style: null, family: null, code: null, excluded: '');
    }
    final index = data['index'];
    final style = data['style'];
    final familyName = data['family'];
    final family = ColorFamily.values.asNameMap()[familyName];
    final code = data['code'];
    final validIndex =
        index is int && index >= 0 && (familyName == null || family != null);
    return (
      index: validIndex ? index : 0,
      style: style is String ? style : null,
      family: family,
      code: validIndex && code is String ? code : null,
      // A fixed style has no hidden styles.
      excluded: style is String
          ? ''
          : excludedStylesKey(_readStyleIds(data['excluded'])),
    );
  }

  static E _readEnum<E extends Enum>(List<E> values, Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    throw FormatException('Invalid setting for ${values.first.runtimeType}');
  }
}
