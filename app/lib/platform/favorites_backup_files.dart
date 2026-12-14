import 'dart:convert';

import 'package:flutter/services.dart';

enum FavoritesBackupFileError { tooLarge, notText, busy, unavailable, io }

final class FavoritesBackupFileException implements Exception {
  const FavoritesBackupFileException(this.code);

  final FavoritesBackupFileError code;

  @override
  String toString() => 'FavoritesBackupFileException(${code.name})';
}

sealed class RecoveredFavoritesBackup {
  const RecoveredFavoritesBackup();
}

final class RecoveredFavoritesBackupOpen extends RecoveredFavoritesBackup {
  const RecoveredFavoritesBackupOpen(this.json);

  final String json;
}

final class RecoveredFavoritesBackupSave extends RecoveredFavoritesBackup {
  const RecoveredFavoritesBackupSave();
}

/// Reads and writes Favorites backups through the system document picker.
final class FavoritesBackupFiles {
  const FavoritesBackupFiles();

  static const maxBackupBytes = 2 * 1024 * 1024;
  static const _channel = MethodChannel('es.pastelia.app/favorites_backup');
  static final _nonText = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]');

  /// Returns true once the backup is saved, or null if the picker is canceled.
  /// [baseName] comes from the app's language (for example
  /// `pastelia-favorites`); the date is added after it.
  Future<bool?> save(
    String json, {
    DateTime? date,
    String baseName = 'pastelia-favorites',
  }) async {
    final bytes = utf8.encode(json);
    if (bytes.length > maxBackupBytes) {
      throw const FavoritesBackupFileException(
        FavoritesBackupFileError.tooLarge,
      );
    }
    final day = date ?? DateTime.now();
    final year = day.year.toString().padLeft(4, '0');
    final month = day.month.toString().padLeft(2, '0');
    final dateOfMonth = day.day.toString().padLeft(2, '0');
    final saved = await _invoke<bool>('save', {
      'name': '$baseName-$year-$month-$dateOfMonth.json',
      'bytes': bytes,
    });
    if (saved == false) {
      throw const FavoritesBackupFileException(FavoritesBackupFileError.io);
    }
    return saved;
  }

  /// Returns the selected UTF-8 text, or null if the picker is canceled.
  Future<String?> open() async {
    final bytes = await _invoke<Uint8List>('open', {
      'maxBytes': maxBackupBytes,
    });
    return bytes == null ? null : _decode(bytes);
  }

  /// Recovers a picker result lost when Android recreated the activity.
  ///
  /// An outstanding selection can complete this future after the picker closes.
  /// Returns null if there is no lost result or the picker was canceled.
  Future<RecoveredFavoritesBackup?> recoverLostSelection() async {
    final result = await _invoke<Object>('recoverLostSelection');
    return switch (result) {
      Uint8List bytes => RecoveredFavoritesBackupOpen(_decode(bytes)),
      true => const RecoveredFavoritesBackupSave(),
      null => null,
      _ => throw const FavoritesBackupFileException(
        FavoritesBackupFileError.io,
      ),
    };
  }

  static String _decode(Uint8List bytes) {
    if (bytes.length > maxBackupBytes) {
      throw const FavoritesBackupFileException(
        FavoritesBackupFileError.tooLarge,
      );
    }
    try {
      final text = utf8.decode(bytes);
      if (!_nonText.hasMatch(text)) return text;
    } on FormatException {
      // Invalid UTF-8 is reported as a file error, before JSON validation.
    }
    throw const FavoritesBackupFileException(FavoritesBackupFileError.notText);
  }

  static Future<T?> _invoke<T>(
    String method, [
    Map<String, Object>? args,
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (error) {
      throw FavoritesBackupFileException(switch (error.code) {
        'TOO_LARGE' => FavoritesBackupFileError.tooLarge,
        'BUSY' => FavoritesBackupFileError.busy,
        'UNAVAILABLE' => FavoritesBackupFileError.unavailable,
        _ => FavoritesBackupFileError.io,
      });
    } on MissingPluginException {
      throw const FavoritesBackupFileException(
        FavoritesBackupFileError.unavailable,
      );
    }
  }
}
