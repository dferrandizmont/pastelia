import 'civil_date.dart';

/// What the app remembers to decide whether to ask the store for a review.
/// Only counters and days: nothing about the person or their wallpapers.
final class ReviewState {
  const ReviewState({
    this.firstOpenDay,
    this.lastOpenDay,
    this.openDays = 0,
    this.requestCount = 0,
    this.lastRequestDay,
    this.requestVersions = const <String>[],
    this.historyLost = false,
  });

  /// Nothing recorded yet: the app was never opened.
  static const ReviewState empty = ReviewState();

  /// The first day the app was opened (`null` until it is recorded).
  final CivilDate? firstOpenDay;

  /// The latest day the app was opened, to count each day only once.
  final CivilDate? lastOpenDay;

  /// How many distinct days the app has been opened on.
  final int openDays;

  /// How many times the store was asked to show its review sheet.
  final int requestCount;

  /// The day of the last request.
  final CivilDate? lastRequestDay;

  /// The versions of the app that asked for a review, the newest last. Only
  /// the last [ReviewPolicy.maxRequests] are kept: there are three requests
  /// at most, so three versions are enough to know them all.
  final List<String> requestVersions;

  /// The history of requests was lost or does not make sense: the app cannot
  /// know whether it already asked, so it does not ask again.
  final bool historyLost;

  /// The version that asked last, when it is known.
  String? get lastRequestVersion =>
      requestVersions.isEmpty ? null : requestVersions.last;

  /// Counts [today] as a day the app was opened (once per day) and fixes the
  /// first open. A clock that goes back never counts the same day twice.
  ReviewState withOpenOn(CivilDate today) {
    final last = lastOpenDay;
    final isNewDay = last == null || today.isAfter(last);
    return ReviewState(
      firstOpenDay: firstOpenDay ?? today,
      lastOpenDay: isNewDay ? today : last,
      openDays: isNewDay ? openDays + 1 : openDays,
      requestCount: requestCount,
      lastRequestDay: lastRequestDay,
      requestVersions: requestVersions,
      historyLost: historyLost,
    );
  }

  /// Records that the store was asked for a review on [today], for [version].
  ///
  /// The versions are kept apart: the same commercial version never asks
  /// twice, not even when another version asked in between.
  ReviewState withRequestOn(CivilDate today, String version) {
    final versions = [...requestVersions, version];
    // Only the last few versions are kept: there are three requests at
    // most, so three versions are enough to know them all.
    final kept = versions.length > ReviewPolicy.maxRequests
        ? versions.sublist(versions.length - ReviewPolicy.maxRequests)
        : versions;
    return ReviewState(
      firstOpenDay: firstOpenDay,
      lastOpenDay: lastOpenDay,
      openDays: openDays,
      requestCount: requestCount + 1,
      lastRequestDay: today,
      requestVersions: List.unmodifiable(kept),
      historyLost: historyLost,
    );
  }

  /// The history of requests is lost: the app does not know whether it
  /// already asked, so it does not ask again.
  ReviewState withHistoryLost() => ReviewState(
    firstOpenDay: firstOpenDay,
    lastOpenDay: lastOpenDay,
    openDays: openDays,
    requestCount: requestCount,
    lastRequestDay: lastRequestDay,
    requestVersions: requestVersions,
    historyLost: true,
  );

  /// The same state as a map, to be written to the file.
  Map<String, Object?> toJson() => {
    'firstOpenDay': firstOpenDay?.toIso(),
    'lastOpenDay': lastOpenDay?.toIso(),
    'openDays': openDays,
    'requestCount': requestCount,
    'lastRequestDay': lastRequestDay?.toIso(),
    'requestVersions': requestVersions,
    'historyLost': historyLost,
  };

  /// A missing field falls back to «nothing recorded»: a bad value never
  /// breaks the app, it only delays the question.
  ///
  /// The counter, the day and the versions have to agree. A history that
  /// does not make sense is a history that is lost: the state remembers it
  /// and the app stops asking, instead of asking again right away.
  factory ReviewState.fromJson(Map<String, Object?> json) {
    CivilDate? day(Object? value) {
      if (value == null) return null;
      if (value is! String) throw const FormatException('Invalid review day');
      try {
        return CivilDate.parse(value);
      } on FormatException {
        throw const FormatException('Invalid review day');
      }
    }

    int count(Object? value, String name) {
      if (value is! int || value < 0) {
        throw FormatException('Invalid review $name');
      }
      return value;
    }

    final version = json['lastRequestVersion'];
    if (version != null && version is! String) {
      throw const FormatException('Invalid review version');
    }
    final lost = json['historyLost'];
    if (lost != null && lost is! bool) {
      throw const FormatException('Invalid review history');
    }
    final requestCount = count(json['requestCount'], 'requests');
    final lastRequestDay = day(json['lastRequestDay']);
    final versions = _versions(json['requestVersions'], version);
    // The counter, the day and the versions tell the same story: every
    // request has a day and a version, and no request has none.
    final coherent = requestCount == 0
        ? lastRequestDay == null && versions.isEmpty
        : lastRequestDay != null &&
              versions.length == requestCount &&
              versions.every((version) => version.trim().isNotEmpty) &&
              versions.toSet().length == versions.length;
    return ReviewState(
      firstOpenDay: day(json['firstOpenDay']),
      lastOpenDay: day(json['lastOpenDay']),
      openDays: count(json['openDays'], 'open days'),
      requestCount: requestCount,
      lastRequestDay: lastRequestDay,
      requestVersions: versions,
      historyLost: lost == true || !coherent,
    );
  }

  /// The versions that asked for a review. The first versions of the app
  /// only kept the last one, so it is still read.
  static List<String> _versions(Object? value, Object? last) {
    if (value == null) {
      return last is String ? List.unmodifiable([last]) : const <String>[];
    }
    if (value is! List) {
      throw const FormatException('Invalid review versions');
    }
    final versions = <String>[];
    for (final entry in value) {
      if (entry is! String) {
        throw const FormatException('Invalid review versions');
      }
      versions.add(entry);
    }
    return List.unmodifiable(versions);
  }
}

/// When Pastelia may ask the store for a review. Pure: the caller gives the
/// facts.
///
/// The rules (all must hold):
/// - the app was first opened at least [minDaysSinceFirstOpen] days ago;
/// - it was opened on at least [minOpenDays] distinct days;
/// - fewer than [maxRequests] requests so far, none yet for this version of
///   the app and at least [minDaysBetweenRequests] days since the last one;
/// - not during the welcome, not right after an import of favorites, not in
///   the background and not with a lost history of requests.
abstract final class ReviewPolicy {
  static const int minDaysSinceFirstOpen = 7;
  static const int minOpenDays = 5;
  static const int minDaysBetweenRequests = 90;
  static const int maxRequests = 3;

  /// Whether the store may be asked for a review right now.
  static bool shouldAsk({
    required ReviewState state,
    required CivilDate today,
    required String appVersion,
    required bool inWelcome,
    required bool afterImport,
    required bool inForeground,
  }) {
    if (inWelcome || afterImport) return false;
    if (!inForeground) return false;
    // The history of requests is lost: the app cannot know whether it
    // already asked, so it does not ask at all.
    if (state.historyLost) return false;
    final first = state.firstOpenDay;
    if (first == null ||
        today.differenceInDays(first) < minDaysSinceFirstOpen) {
      return false;
    }
    if (state.openDays < minOpenDays) return false;
    if (state.requestCount >= maxRequests) return false;
    // One request per version of the app: every version that already asked
    // is remembered, not only the last one.
    if (state.requestVersions.contains(appVersion)) return false;
    final last = state.lastRequestDay;
    if (last != null && today.differenceInDays(last) < minDaysBetweenRequests) {
      return false;
    }
    return true;
  }
}
