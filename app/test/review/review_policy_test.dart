import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/review/civil_date.dart';
import 'package:pastelia/review/review_policy.dart';

void main() {
  final today = CivilDate(2026, 12, 8);
  const version = '1.1.0';

  /// A state where every rule is met: a long-ago first open, many days
  /// of use and no request yet.
  ReviewState ready({
    int daysSinceFirstOpen = 30,
    int openDays = 12,
    int requestCount = 0,
    int? daysSinceLastRequest,
    List<String> requestVersions = const <String>[],
    bool historyLost = false,
  }) => ReviewState(
    firstOpenDay: today.addDays(-daysSinceFirstOpen),
    lastOpenDay: today.addDays(-1),
    openDays: openDays,
    requestCount: requestCount,
    lastRequestDay: daysSinceLastRequest == null
        ? null
        : today.addDays(-daysSinceLastRequest),
    requestVersions: requestVersions,
    historyLost: historyLost,
  );

  bool shouldAsk(
    ReviewState state, {
    bool inWelcome = false,
    bool afterImport = false,
    bool inForeground = true,
    String appVersion = version,
  }) => ReviewPolicy.shouldAsk(
    state: state,
    today: today,
    appVersion: appVersion,
    inWelcome: inWelcome,
    afterImport: afterImport,
    inForeground: inForeground,
  );

  test('asks when every rule is met', () {
    expect(shouldAsk(ready()), isTrue);
  });

  test('does not ask before seven days from the first open', () {
    expect(shouldAsk(ready(daysSinceFirstOpen: 6)), isFalse);
    expect(shouldAsk(ready(daysSinceFirstOpen: 7)), isTrue);
  });

  test('does not ask without a first open', () {
    expect(shouldAsk(ReviewState.empty), isFalse);
  });

  test('does not ask with fewer than five days of use', () {
    expect(shouldAsk(ready(openDays: 4)), isFalse);
    expect(shouldAsk(ready(openDays: 5)), isTrue);
  });

  test('does not ask within ninety days of the last request', () {
    final state = ready(
      requestCount: 1,
      daysSinceLastRequest: 89,
      requestVersions: ['1.0.0'],
    );
    expect(shouldAsk(state), isFalse);
    expect(
      shouldAsk(
        ready(
          requestCount: 1,
          daysSinceLastRequest: 90,
          requestVersions: ['1.0.0'],
        ),
      ),
      isTrue,
    );
  });

  test('does not ask after three requests', () {
    expect(
      shouldAsk(
        ready(
          requestCount: 3,
          daysSinceLastRequest: 200,
          requestVersions: ['1.0.0'],
        ),
      ),
      isFalse,
    );
  });

  test('does not ask twice for the same version', () {
    expect(
      shouldAsk(
        ready(
          requestCount: 1,
          daysSinceLastRequest: 200,
          requestVersions: [version],
        ),
      ),
      isFalse,
    );
  });

  test('asks again for a new version', () {
    expect(
      shouldAsk(
        ready(
          requestCount: 1,
          daysSinceLastRequest: 200,
          requestVersions: ['1.0.0'],
        ),
      ),
      isTrue,
    );
  });

  test('a version that already asked does not ask again', () {
    // A asks, then B asks, then A comes back: A already asked.
    final state = ready(
      requestCount: 2,
      daysSinceLastRequest: 200,
      requestVersions: ['1.0.0', '1.1.0'],
    );
    expect(shouldAsk(state, appVersion: '1.0.0'), isFalse);
    expect(shouldAsk(state, appVersion: '1.1.0'), isFalse);
    expect(shouldAsk(state, appVersion: '1.2.0'), isTrue);
  });

  test('the sequence A, B and A does not ask twice in A', () {
    var state = ready();
    state = state.withRequestOn(today, '1.0.0');
    state = state.withRequestOn(today.addDays(100), '1.1.0');
    expect(state.requestVersions, ['1.0.0', '1.1.0']);
    // Ninety days after the last request, A comes back: it already asked.
    expect(
      ReviewPolicy.shouldAsk(
        state: state,
        today: today.addDays(200),
        appVersion: '1.0.0',
        inWelcome: false,
        afterImport: false,
        inForeground: true,
      ),
      isFalse,
    );
  });

  test('does not ask during the welcome', () {
    expect(shouldAsk(ready(), inWelcome: true), isFalse);
  });

  test('does not ask right after an import', () {
    expect(shouldAsk(ready(), afterImport: true), isFalse);
  });

  test('does not ask when the app is in the background', () {
    expect(shouldAsk(ready(), inForeground: false), isFalse);
  });

  test('does not ask when the history of requests was lost', () {
    expect(shouldAsk(ready(historyLost: true)), isFalse);
  });

  test('a day is counted once, however many times the app is opened', () {
    final state = ready().withOpenOn(today);
    expect(state.openDays, 13);
    expect(state.lastOpenDay, today);
    expect(state.firstOpenDay, today.addDays(-30));
    expect(state.withOpenOn(today).openDays, 13);
  });

  test('the first open is kept', () {
    final state = ReviewState.empty.withOpenOn(today);
    expect(state.firstOpenDay, today);
    expect(state.openDays, 1);
    expect(state.withOpenOn(today.addDays(3)).firstOpenDay, today);
  });

  test('a clock that goes back never counts the same day twice', () {
    final state = ReviewState.empty
        .withOpenOn(today)
        .withOpenOn(today.addDays(-2));
    expect(state.openDays, 1);
    expect(state.lastOpenDay, today);
  });

  test('a request keeps the days of use', () {
    final state = ready().withRequestOn(today, version);
    expect(state.requestCount, 1);
    expect(state.lastRequestDay, today);
    expect(state.lastRequestVersion, version);
    expect(state.requestVersions, [version]);
    expect(state.openDays, 12);
    expect(state.firstOpenDay, today.addDays(-30));
  });

  test('the versions that asked are kept apart', () {
    var state = ready();
    state = state.withRequestOn(today, '1.0.0');
    state = state.withRequestOn(today.addDays(100), '1.1.0');
    state = state.withRequestOn(today.addDays(200), '1.2.0');
    expect(state.requestVersions, ['1.0.0', '1.1.0', '1.2.0']);
    expect(state.lastRequestVersion, '1.2.0');
  });

  test('only the last three versions are kept', () {
    var state = ready();
    for (var i = 0; i < 4; i++) {
      state = state.withRequestOn(today.addDays(i), '1.0.$i');
    }
    expect(state.requestVersions, ['1.0.1', '1.0.2', '1.0.3']);
  });

  test('the state travels as a map and comes back the same', () {
    final state = ready()
        .withOpenOn(today)
        .withRequestOn(today, version);
    final copy = ReviewState.fromJson(state.toJson());
    expect(copy.firstOpenDay, state.firstOpenDay);
    expect(copy.lastOpenDay, state.lastOpenDay);
    expect(copy.openDays, state.openDays);
    expect(copy.requestCount, state.requestCount);
    expect(copy.lastRequestDay, state.lastRequestDay);
    expect(copy.lastRequestVersion, state.lastRequestVersion);
    expect(copy.requestVersions, state.requestVersions);
    expect(copy.historyLost, isFalse);
  });

  test('a history that does not make sense is a lost history', () {
    // A request without a day or without a version: the app cannot know
    // whether it already asked.
    final withoutDay = ReviewState.fromJson({
      'openDays': 12,
      'requestCount': 1,
      'lastRequestDay': null,
      'requestVersions': ['1.1.0'],
    });
    expect(withoutDay.historyLost, isTrue);

    final withoutVersion = ReviewState.fromJson({
      'openDays': 12,
      'requestCount': 1,
      'lastRequestDay': '2026-12-08',
      'requestVersions': <String>[],
    });
    expect(withoutVersion.historyLost, isTrue);

    // A request with no version at all, as the first versions of the file
    // wrote it.
    final legacy = ReviewState.fromJson({
      'openDays': 12,
      'requestCount': 1,
      'lastRequestDay': '2026-12-08',
      'lastRequestVersion': '1.1.0',
    });
    expect(legacy.historyLost, isFalse);
    expect(legacy.requestVersions, ['1.1.0']);
  });

  test('a lost history stays lost', () {
    final state = ready().withHistoryLost();
    expect(state.historyLost, isTrue);
    expect(state.openDays, 12);
    expect(ReviewState.fromJson(state.toJson()).historyLost, isTrue);
  });

  test('empty, blank and repeated versions block automatic requests', () {
    for (final versions in [
      [''],
      [' '],
      ['1.0.0', '1.0.0'],
    ]) {
      final invalid = ready(
        requestCount: versions.length,
        daysSinceLastRequest: 100,
        requestVersions: versions,
      );
      final decoded = ReviewState.fromJson(invalid.toJson());
      expect(decoded.historyLost, isTrue, reason: '$versions');
      expect(shouldAsk(decoded), isFalse, reason: '$versions');
    }

    final legacy = ReviewState.fromJson({
      'openDays': 12,
      'requestCount': 1,
      'lastRequestDay': '2026-09-01',
      'lastRequestVersion': '',
    });
    expect(legacy.historyLost, isTrue);
  });

  test('a day that cannot be read is refused', () {
    expect(
      () => ReviewState.fromJson({'openDays': 1, 'requestCount': 0, 'firstOpenDay': 'ayer'}),
      throwsFormatException,
    );
    expect(
      () => ReviewState.fromJson({'openDays': -1, 'requestCount': 0}),
      throwsFormatException,
    );
  });
}
