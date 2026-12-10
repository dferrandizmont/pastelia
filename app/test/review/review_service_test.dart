import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/data/review_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/review/civil_date.dart';
import 'package:pastelia/review/review_service.dart';

/// A store that answers what the test wants it to answer.
final class FakeStoreReviewPlatform implements StoreReviewPlatform {
  FakeStoreReviewPlatform({this.available = true, this.onRequest});

  bool available;
  var requests = 0;
  var listings = 0;

  /// Called when the store is asked, before the count goes up.
  final void Function()? onRequest;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<void> requestReview() async {
    onRequest?.call();
    requests++;
  }

  @override
  Future<void> openStoreListing() async => listings++;
}

/// A platform that always fails, like a device with no store.
final class _BrokenStoreReviewPlatform implements StoreReviewPlatform {
  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> requestReview() async => throw StateError('no store');

  @override
  Future<void> openStoreListing() async => throw StateError('no store');
}

void main() {
  late Directory directory;
  late ReviewStore store;
  late List<Duration> delays;

  final today = CivilDate(2026, 12, 8);
  const version = '1.1.0';

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('review-service-');
    store = await ReviewStore.open(directory);
    delays = [];
  });
  tearDown(() async {
    store.dispose();
    await directory.delete(recursive: true);
  });

  /// A service whose clock is fixed and that never waits.
  ReviewService service(
    StoreReviewPlatform platform, {
    bool inWelcome = false,
    DateTime? now,
    Future<void> Function(Duration)? delay,
  }) => ReviewService(
    store: store,
    platform: platform,
    appVersion: version,
    clock: () => now ?? DateTime(2026, 12, 8, 10),
    delay: delay ?? (duration) async => delays.add(duration),
    inWelcome: () => inWelcome,
  );

  /// A state where every rule is met: a long-ago first open and many days
  /// of use.
  Future<void> prime() async {
    await store.recordOpen(today.addDays(-30));
    for (var i = 1; i < 12; i++) {
      await store.recordOpen(today.addDays(-30 + i));
    }
  }

  test('asks the store when the policy allows it', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    await service(platform).maybeAskAfterSuccess();
    expect(platform.requests, 1);
    expect(store.value.requestCount, 1);
    expect(store.value.lastRequestVersion, version);
    expect(store.value.lastRequestDay, today);
  });

  test('does not ask when the policy forbids it', () async {
    final platform = FakeStoreReviewPlatform();
    // Never opened: no days of use yet.
    await service(platform).maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('does not ask twice for the same version', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 1);
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 1);
    expect(store.value.requestCount, 1);
  });

  test('asks again after ninety days and in a new version', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    await service(platform).maybeAskAfterSuccess();
    expect(platform.requests, 1);

    // Ninety days later, still in the same version: the store is not asked.
    await service(platform, now: DateTime(2027, 3, 8, 10)).maybeAskAfterSuccess();
    expect(platform.requests, 1);

    // In another version of the app, it is asked again.
    final later = ReviewService(
      store: store,
      platform: platform,
      appVersion: '1.2.0',
      clock: () => DateTime(2027, 3, 8, 10),
      delay: (duration) async {},
    );
    await later.maybeAskAfterSuccess();
    expect(platform.requests, 2);
    expect(store.value.requestCount, 2);
    expect(store.value.lastRequestVersion, '1.2.0');
  });

  test('does not ask during the welcome', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    await service(platform, inWelcome: true).maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('does not ask right after an import', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    reviews.quietAfterImport();
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('does not ask when the store cannot show its sheet', () async {
    final platform = FakeStoreReviewPlatform(available: false);
    await prime();
    await service(platform).maybeAskAfterSuccess();
    expect(platform.requests, 0);
    // Nothing was counted: the store may ask later.
    expect(store.value.requestCount, 0);
  });

  test('does not ask when the app is in the background', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    reviews.inForeground = false;
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('the sheet is asked after a moment, so the confirmation is on screen', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    await service(platform).maybeAskAfterSuccess();
    expect(delays, [ReviewService.requestDelay]);
    expect(ReviewService.requestDelay, greaterThan(Duration.zero));
    expect(platform.requests, 1);
  });

  test('the request is written before the store is asked', () async {
    await prime();
    var written = 0;
    final platform = FakeStoreReviewPlatform(
      onRequest: () => written = store.value.requestCount,
    );
    await service(platform).maybeAskAfterSuccess();
    expect(written, 1);
    expect(platform.requests, 1);
  });

  for (final imported in [false, true]) {
    final cancellation = imported ? 'an import' : 'leaving the screen';
    test('$cancellation during the reservation write keeps the quota', () async {
      await prime();
      await store.recordRequest(today.addDays(-100), '1.0.0');
      final file = File.fromUri(
        directory.uri.resolve('device-state/review.json'),
      );
      final before = await file.readAsString();
      final platform = FakeStoreReviewPlatform();
      final reviews = service(platform);
      var onScreen = true;
      var reserved = false;
      store.addListener(() {
        // The atomic write has finished, but recordRequest is still pending.
        if (store.value.requestCount != 2 || reserved) return;
        reserved = true;
        if (imported) {
          reviews.quietAfterImport();
        } else {
          onScreen = false;
        }
      });

      await reviews.maybeAskAfterSuccess(stillWanted: () => onScreen);
      expect(reserved, isTrue);
      expect(platform.requests, 0);
      expect(store.value.requestCount, 1);
      expect(store.value.lastRequestDay, today.addDays(-100));
      expect(store.value.requestVersions, ['1.0.0']);
      expect(await file.readAsString(), before);

      await reviews.maybeAskAfterSuccess(stillWanted: () => true);
      expect(platform.requests, imported ? 0 : 1);
    });
  }

  test('a screen that goes away during the wait keeps the quota', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    var onScreen = true;
    final reviews = ReviewService(
      store: store,
      platform: platform,
      appVersion: version,
      clock: () => DateTime(2026, 12, 8, 10),
      // The person goes back while the service waits.
      delay: (duration) async {
        onScreen = false;
      },
    );
    await reviews.maybeAskAfterSuccess(stillWanted: () => onScreen);
    expect(platform.requests, 0);
    // The quota of the person is not consumed.
    expect(store.value.requestCount, 0);
  });

  test('an import during the wait keeps the quota', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    late ReviewService reviews;
    reviews = ReviewService(
      store: store,
      platform: platform,
      appVersion: version,
      clock: () => DateTime(2026, 12, 8, 10),
      // The person imports their favorites while the service waits.
      delay: (duration) async {
        reviews.quietAfterImport();
      },
    );
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('the app leaving the foreground during the wait keeps the quota', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    late ReviewService reviews;
    reviews = ReviewService(
      store: store,
      platform: platform,
      appVersion: version,
      clock: () => DateTime(2026, 12, 8, 10),
      // The person leaves the app while the service waits.
      delay: (duration) async {
        reviews.inForeground = false;
      },
    );
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('an import of favorites silences the review, even with nothing new', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    final favorites = await FavoritesStore.open(directory);
    addTearDown(favorites.dispose);
    // The app does the same when it starts.
    favorites.onImported = reviews.quietAfterImport;

    final recipes = [for (var i = 0; i < 10; i++) Recipe(seed: 10 + i)];
    for (final recipe in recipes.take(9)) {
      await favorites.add(recipe);
    }
    final date = DateTime.utc(2026, 12, 4, 10);
    String backup(List<Recipe> entries) => jsonEncode({
      'version': 1,
      'favorites': [
        for (final recipe in entries)
          {'code': recipe.toCode(), 'addedAt': date.toIso8601String()},
      ],
    });

    // A backup of ten favorites, nine of them already there: the import
    // adds one, and the review is not asked.
    await favorites.importJson(backup(recipes));
    expect(favorites.value, hasLength(10));
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('an import that adds nothing still silences the review', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    final favorites = await FavoritesStore.open(directory);
    addTearDown(favorites.dispose);
    favorites.onImported = reviews.quietAfterImport;

    final recipe = Recipe(seed: 10);
    await favorites.add(recipe);
    final date = DateTime.utc(2026, 12, 4, 10);
    await favorites.importJson(
      jsonEncode({
        'version': 1,
        'favorites': [
          {'code': recipe.toCode(), 'addedAt': date.toIso8601String()},
        ],
      }),
    );
    expect(favorites.value, hasLength(1));
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 0);
    expect(store.value.requestCount, 0);
  });

  test('a damaged backup does not silence the review', () async {
    final platform = FakeStoreReviewPlatform();
    await prime();
    final reviews = service(platform);
    final favorites = await FavoritesStore.open(directory);
    addTearDown(favorites.dispose);
    favorites.onImported = reviews.quietAfterImport;

    await expectLater(
      favorites.importJson('{"version":1,"favorites":['),
      throwsFormatException,
    );
    await reviews.maybeAskAfterSuccess();
    expect(platform.requests, 1);
  });

  test('opens the store listing for the «Valorar Pastelia» button', () async {
    final platform = FakeStoreReviewPlatform();
    await service(platform).openStoreListing();
    expect(platform.listings, 1);
  });

  test('a failure of the store is never shown', () async {
    await prime();
    final reviews = ReviewService(
      store: store,
      platform: _BrokenStoreReviewPlatform(),
      appVersion: version,
      clock: () => DateTime(2026, 12, 8, 10),
      delay: (duration) async {},
    );
    await reviews.maybeAskAfterSuccess();
    await reviews.openStoreListing();
    expect(store.value.requestCount, 1);
  });

  test('the days of use are counted once per day', () async {
    final reviews = service(FakeStoreReviewPlatform());
    await reviews.recordOpen();
    expect(store.value.openDays, 1);
    await reviews.recordOpen();
    expect(store.value.openDays, 1);
  });

  test('a disabled service never asks for anything', () async {
    final platform = FakeStoreReviewPlatform();
    final reviews = ReviewService.disabled();
    addTearDown(reviews.dispose);
    await reviews.recordOpen();
    await reviews.maybeAskAfterSuccess();
    await reviews.openStoreListing();
    expect(platform.requests, 0);
    expect(platform.listings, 0);
  });
}
