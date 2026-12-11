import 'dart:convert';
import 'dart:io';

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
});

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
    this.galleryPosition = (index: 0, style: null, family: null, code: null),
  }) : rotationCount = rotationCount.clamp(minRotationCount, maxRotationCount);

  final AppTheme theme;
  final AppLanguage language;
  final bool welcomeSeen;
  final RotationMode rotationMode;
  final RotationSource rotationSource;
  final int rotationCount;

  /// The «rotate your favorites» hint after the first favorite was shown.
  final bool rotationHintSeen;
  final LastApplied? lastApplied;
  final GalleryPosition galleryPosition;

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
    'galleryPosition': {
      'index': settings.galleryPosition.index,
      'style': settings.galleryPosition.style,
      'family': settings.galleryPosition.family?.name,
      'code': settings.galleryPosition.code,
    },
    if (settings.lastApplied case final applied?)
      'lastApplied': {
        'code': applied.recipe.toCode(),
        'target': applied.target.name,
      },
  });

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
      lastApplied: applied == null
          ? null
          : (
              recipe: Recipe.fromCode(applied['code']! as String),
              target: _readEnum(WallpaperTarget.values, applied['target']),
            ),
    );
  }

  static GalleryPosition _readGalleryPosition(Object? data) {
    if (data is! Map<String, Object?>) {
      return (index: 0, style: null, family: null, code: null);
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
    );
  }

  static E _readEnum<E extends Enum>(List<E> values, Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    throw FormatException('Invalid setting for ${values.first.runtimeType}');
  }
}
