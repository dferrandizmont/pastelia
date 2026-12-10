import 'dart:io';

import 'package:flutter/services.dart';

/// Keeps a file or a directory out of the copies of the system.
///
/// The copies of iOS include the documents directory of the app, so the
/// state of the device (the days of use and the requests) would travel to
/// another phone. Android does not copy it: its rules only carry the
/// favorites and the settings.
final class BackupExclusion {
  const BackupExclusion._();

  /// The channel of the app: the only thing iOS has to do is mark a path.
  static const MethodChannel _channel = MethodChannel('es.pastelia.app/backup');

  /// Marks [path] so the copies of the system leave it out.
  ///
  /// A failure is reported to the caller so it can leave the store disabled.
  static Future<void> exclude(String path) async {
    if (!Platform.isIOS) return;
    await _channel.invokeMethod<void>('excludeFromBackup', path);
  }
}
