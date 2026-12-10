import 'dart:async';

import 'package:in_app_review/in_app_review.dart';

import '../app/version.dart';
import '../data/review_store.dart';
import 'civil_date.dart';
import 'review_policy.dart';

/// The App Store id of Pastelia, for «Valorar Pastelia» in Ajustes.
const String pasteliaAppStoreId = '6844732031';

/// The Android package of Pastelia. The store page opens by the package of
/// the app, so this one is the page of Pastelia.
const String pasteliaAndroidPackage = 'es.pastelia.app';

/// The version of Pastelia that asks the store. Each marketing version asks once at
/// most; a new build of the same version does not ask again.
const String pasteliaReviewVersion = appVersion;

/// The store's review sheet, behind an interface so the tests use a fake.
abstract interface class StoreReviewPlatform {
  /// Whether this device can show the sheet at all (no Play Store, or a
  /// system too old for it).
  Future<bool> isAvailable();

  /// Asks the system to show its own review sheet. It may show nothing: the
  /// store decides, and the app never shows a dialog of its own.
  Future<void> requestReview();

  /// Opens the store page of the app, where a review can be written.
  Future<void> openStoreListing();
}

/// The `in_app_review` plugin: the sheet of the system (Play In-App Review on
/// Android, `SKStoreReviewController` on iOS) or the store page of Pastelia.
/// The app never opens a connection: the store does the talking.
final class PluginStoreReviewPlatform implements StoreReviewPlatform {
  const PluginStoreReviewPlatform();

  @override
  Future<bool> isAvailable() => InAppReview.instance.isAvailable();

  @override
  Future<void> requestReview() => InAppReview.instance.requestReview();

  @override
  Future<void> openStoreListing() =>
      InAppReview.instance.openStoreListing(appStoreId: pasteliaAppStoreId);
}

/// A platform that does nothing: for an app that cannot ask for anything.
final class _SilentStoreReviewPlatform implements StoreReviewPlatform {
  const _SilentStoreReviewPlatform();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<void> requestReview() async {}

  @override
  Future<void> openStoreListing() async {}
}

/// Counts the days the app is opened and, at a good moment, asks the store
/// for a review when [ReviewPolicy] allows it.
///
/// Nothing here ever shows an error: a failure only means the question is
/// not asked.
final class ReviewService {
  ReviewService({
    required this.store,
    required this.platform,
    this.appVersion = pasteliaReviewVersion,
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    bool Function()? inWelcome,
    this.enabled = true,
  }) : _clock = clock ?? DateTime.now,
       _delay = delay ?? _wait,
       _inWelcome = inWelcome ?? _never;

  /// A service that never asks for anything: for an app without a documents
  /// directory, and for the tests that do not care about the review.
  factory ReviewService.disabled() => ReviewService(
    store: ReviewStore.unavailable(StateError('The review service is off')),
    platform: const _SilentStoreReviewPlatform(),
    enabled: false,
  );

  /// The sheet is asked a moment after the wallpaper is confirmed, so the
  /// confirmation is already on screen when it appears.
  static const Duration requestDelay = Duration(milliseconds: 1500);

  /// Where the days of use and the requests are kept.
  final ReviewStore store;

  /// The store of the device: the sheet of the system or the store page.
  final StoreReviewPlatform platform;

  /// The version of Pastelia that asks the store.
  final String appVersion;

  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;
  final bool Function() _inWelcome;

  /// Whether the service can request a review automatically.
  final bool enabled;

  /// Whether the app is in the foreground right now. The store only shows
  /// its sheet while the person is looking at the app.
  bool inForeground = true;

  bool _quiet = false;

  // Every read-modify-write of the counters runs one after another, so two
  // triggers (or an open and a request) never work on a stale copy.
  Future<void> _tail = Future<void>.value();

  /// Counts today as a day the app was opened.
  Future<void> recordOpen() async {
    if (!enabled) return;
    try {
      await _serial(() => store.recordOpen(_today()));
    } on Object {
      // The counters are a convenience: a failed write changes nothing.
    }
  }

  /// A good moment (a wallpaper applied, a photo saved): asks the store for
  /// a review if the policy allows it.
  ///
  /// The sheet is asked after a moment, so the confirmation is already on
  /// screen when it appears. The request is only reserved after that wait,
  /// and only when the moment is still good: the person may have imported
  /// their favorites, gone back from the screen or left the app. When it is
  /// not, the quota of the person is not consumed.
  ///
  /// [stillWanted] is checked after the wait and again after reserving the
  /// request, since the screen that asked may have closed in the meantime.
  Future<void> maybeAskAfterSuccess({bool Function()? stillWanted}) async {
    if (!enabled) return;
    try {
      await _delay(requestDelay);
      if (!_stillGood(stillWanted)) return;
      final request = await _serial(() => _askIfAllowed(stillWanted));
      // The queue can keep recording days of use while the store responds.
      await request?.completion;
    } on Object {
      // Silent by design: a review is never worth an error.
    }
  }

  /// «Valorar Pastelia»: opens the store page of the app, where the review
  /// can be written. Ready for the button of Ajustes.
  Future<void> openStoreListing() async {
    try {
      await platform.openStoreListing();
    } on Object {
      // No store on this device: nothing to show.
    }
  }

  /// Called right after an import of favorites: the person is checking their
  /// data, so no review is asked in this session.
  void quietAfterImport() => _quiet = true;

  /// Closes the store. The service cannot be used afterwards.
  void dispose() => store.dispose();

  /// Whether the moment is still good after the wait: nobody imported their
  /// favorites, the welcome is over, the app is in the foreground and the
  /// screen that asked is still there.
  bool _stillGood(bool Function()? stillWanted) {
    if (_quiet) return false;
    if (_inWelcome()) return false;
    if (!inForeground) return false;
    if (stillWanted != null && !stillWanted()) return false;
    return true;
  }

  /// Reserves quota and starts the store call in the same queued job.
  Future<({Future<void> completion})?> _askIfAllowed(
    bool Function()? stillWanted,
  ) async {
    final today = _today();
    final state = store.value;
    final allowed = ReviewPolicy.shouldAsk(
      state: state,
      today: today,
      appVersion: appVersion,
      inWelcome: _inWelcome(),
      afterImport: _quiet,
      inForeground: inForeground,
    );
    if (!allowed) return null;
    if (!await platform.isAvailable()) return null;
    if (!_stillGood(stillWanted)) return null;
    // Written before asking: the store decides whether the sheet shows, and
    // a crash in between must not make us ask twice.
    await store.recordRequest(today, appVersion);
    var wanted = false;
    try {
      wanted = _stillGood(stillWanted);
    } finally {
      if (!wanted) await store.cancelRequest(state);
    }
    return wanted ? (completion: _requestReview()) : null;
  }

  Future<void> _requestReview() async {
    try {
      await platform.requestReview();
    } on Object {
      // The store was asked, so the reservation still counts.
    }
  }

  Future<T> _serial<T>(Future<T> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  CivilDate _today() => CivilDate.fromDateTime(_clock());

  static Future<void> _wait(Duration duration) =>
      Future<void>.delayed(duration);

  static bool _never() => false;
}
