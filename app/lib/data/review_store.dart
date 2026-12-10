import 'dart:convert';
import 'dart:io';

import '../platform/backup_exclusion.dart';
import '../review/civil_date.dart';
import '../review/review_policy.dart';
import 'versioned_store.dart';

/// The days Pastelia was opened and the reviews it asked for. It lives in
/// its own file, in its own directory: it is about this device and not
/// about the person's wallpapers, so it never travels in a backup.
final class ReviewStore extends VersionedStore<ReviewState> {
  ReviewStore._(super.file, super.value);

  /// The store when the device state cannot be safely read or written.
  ReviewStore.unavailable(Object error)
    : super(File('review.json'), ReviewState.empty.withHistoryLost(), error);

  /// The directory that holds the state of the device, inside the documents
  /// of the app. It is left out of the copies of iOS, so the days of use and
  /// the requests never travel to another phone.
  static const String directoryName = 'device-state';

  /// The file that holds the state.
  static const String fileName = 'review.json';

  static Future<ReviewStore> open(
    Directory documents, {
    Future<void> Function(String) excludeFromBackup = BackupExclusion.exclude,
  }) async {
    ReviewStore? store;
    try {
      final directory = Directory.fromUri(
        documents.uri.resolve('$directoryName/'),
      );
      await directory.create(recursive: true);
      // Exclude the directory before moving or writing any review history.
      await excludeFromBackup(directory.path);
      final file = File.fromUri(directory.uri.resolve(fileName));
      final legacy = File.fromUri(documents.uri.resolve(fileName));
      final hasConflictingHistory = await _migrateLegacy(legacy, file);
      store = await VersionedStore.openShared(
        file,
        ReviewStore._,
        ReviewState.empty,
        _decode,
      );
      if (store.isReadOnly) return store;
      if (!store.value.historyLost &&
          (hasConflictingHistory ||
              store.recoveredFromCorruption ||
              await directory.list(followLinks: false).any(
                (entry) => entry.path.startsWith('${file.path}.corrupt-'),
              ))) {
        // The quarantine file also blocks future opens if this write fails.
        await store.commit((state) => state.withHistoryLost());
      }
      if (hasConflictingHistory) {
        try {
          await legacy.delete();
        } on PathNotFoundException {
          // Another open finished the migration.
        }
      }
      return store;
    } on Object catch (error) {
      store?.dispose();
      return ReviewStore.unavailable(error);
    }
  }

  /// Moves the old file intact. If both files exist, leave the old one in
  /// place until the automatic requests are durably blocked.
  static Future<bool> _migrateLegacy(File legacy, File destination) async {
    if (!await legacy.exists()) return false;
    if (await destination.exists()) return legacy.exists();
    try {
      await legacy.rename(destination.path);
    } on PathNotFoundException {
      if (await legacy.exists()) rethrow;
    }
    return false;
  }

  /// Counts [today] as a day the app was opened.
  Future<void> recordOpen(CivilDate today) =>
      commit((state) => state.withOpenOn(today));

  /// Records that the store was asked for a review on [today].
  Future<void> recordRequest(CivilDate today, String version) =>
      commit((state) => state.withRequestOn(today, version));

  /// Restores the quota when a reserved request was cancelled before asking.
  Future<void> cancelRequest(ReviewState previous) => commit(
    (state) => ReviewState(
      firstOpenDay: state.firstOpenDay,
      lastOpenDay: state.lastOpenDay,
      openDays: state.openDays,
      requestCount: previous.requestCount,
      lastRequestDay: previous.lastRequestDay,
      requestVersions: previous.requestVersions,
      historyLost: state.historyLost,
    ),
  );

  @override
  String encode(ReviewState state) =>
      jsonEncode({'version': schemaVersion, ...state.toJson()});

  static ReviewState _decode(Map<String, Object?> json) =>
      ReviewState.fromJson(json);
}
