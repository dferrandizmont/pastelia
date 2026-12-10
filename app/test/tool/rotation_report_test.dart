import 'package:flutter_test/flutter_test.dart';

import '../../tool/rotation_report.dart';

List<RotationEvent> capture() => [
  {'type': 'screen', 'on': false},
  {'type': 'screen', 'on': true},
  for (var i = 0; i <= 20; i++) ...[
    if (i < 20) {'type': 'unlock', 'id': '$i', 'screenOn': true},
    {
      'type': 'change',
      'id': '$i',
      'reason': i < 20 ? 'unlock' : 'day',
      'status': 'ok',
      'screenOnAtStart': true,
      'screenOnAtFadeStart': true,
      'screenOnAtEnd': true,
      'fadeStartMs': 250,
      'fadeDurationMs': 1000,
      'peakPssKiB': 100 * 1024,
    },
    {'type': 'idle', 'id': '$i', 'screenOn': true, 'idlePssKiB': 80 * 1024},
  ],
];

void main() {
  test('accepts a complete capture at the default limits', () {
    final checks = evaluateRotation(capture(), unlockAttempts: 20);
    expect(checks.where((check) => !check.pass), isEmpty);
  });

  test('custom PSS limits are independent', () {
    final checks = evaluateRotation(
      capture(),
      unlockAttempts: 20,
      peakLimitMiB: 99,
      idleLimitMiB: 79,
    );
    expect(checks.where((check) => !check.pass).map((check) => check.name), [
      'PSS de pico ≤ 99.0 MiB',
      'PSS en reposo ≤ 79.0 MiB',
    ]);
  });

  test(
    'rejects successful changes with no screen-on event after screen-off',
    () {
      final events = capture()..removeAt(1);
      final checks = evaluateRotation(events, unlockAttempts: 20);
      expect(checks.where((check) => !check.pass).map((check) => check.name), [
        'Cero cambios con pantalla apagada',
      ]);
    },
  );

  test(
    'rejects an unlock reporting screen-on during a screen-off interval',
    () {
      final events = capture()
        ..removeAt(1)
        ..insert(2, {'type': 'screen', 'on': true});
      final checks = evaluateRotation(events, unlockAttempts: 20);
      expect(checks.where((check) => !check.pass).map((check) => check.name), [
        'Cero cambios con pantalla apagada',
      ]);
    },
  );

  test('accepts receiving an unlock before the display is ready', () {
    final events = capture()
      ..removeAt(1)
      ..insert(2, {'type': 'screen', 'on': true});
    events[1]['screenOn'] = false;
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(checks.where((check) => !check.pass), isEmpty);
  });

  test('rejects completing an unlock carried over without a deferral', () {
    final events = capture()
      ..insertAll(3, [
        {'type': 'screen', 'on': false},
        {'type': 'screen', 'on': true},
      ]);
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(checks.where((check) => !check.pass).map((check) => check.name), [
      'Cero cambios con pantalla apagada',
    ]);
  });

  test('allows a deferred unlock to finish when the lock screen returns', () {
    final events = capture()
      ..insertAll(3, [
        {'type': 'unlock_deferred', 'id': '0'},
        {'type': 'screen', 'on': false},
        {'type': 'screen', 'on': true},
      ]);
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(checks.where((check) => !check.pass), isEmpty);
  });

  test('rejects drawing a deferred unlock while the screen is off', () {
    final events = capture()
      ..insertAll(3, [
        {'type': 'unlock_deferred', 'id': '0'},
        {'type': 'screen', 'on': false},
      ])
      ..insert(6, {'type': 'screen', 'on': true});
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(checks.where((check) => !check.pass).map((check) => check.name), [
      'Cero cambios con pantalla apagada',
    ]);
  });

  test('allows an in-flight unlock to be cancelled on screen-off', () {
    final events = capture()..insert(3, {'type': 'screen', 'on': false});
    events[4]['status'] = 'screen_off';
    events[4]['screenOnAtEnd'] = false;
    events.insert(5, {'type': 'screen', 'on': true});
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(
      checks
          .singleWhere(
            (check) => check.name == 'Cero cambios con pantalla apagada',
          )
          .pass,
      isTrue,
    );
  });

  test('rejects late fades, missing idle samples and off-screen changes', () {
    final events = capture();
    final change = events.firstWhere((event) => event['type'] == 'change');
    change['fadeStartMs'] = 251;
    change['fadeDurationMs'] = 1150;
    change['screenOnAtEnd'] = false;
    events.removeWhere(
      (event) => event['type'] == 'idle' && event['id'] == '0',
    );
    final checks = evaluateRotation(events, unlockAttempts: 20);
    expect(checks.where((check) => !check.pass).map((check) => check.name), [
      'Inicio del fundido ≤ 250 ms',
      'Duración del fundido entre 900 y 1100 ms',
      'PSS en reposo ≤ 80.0 MiB',
      'Cero cambios con pantalla apagada',
    ]);
  });

  test(
    'requires 20 distinct unlocks, a daily change and a screen-off event',
    () {
      final events = capture()
        ..removeWhere(
          (event) => event['type'] == 'screen' || event['reason'] == 'day',
        );
      final lastUnlock = events.lastWhere((event) => event['type'] == 'unlock');
      lastUnlock['id'] = '0';
      final checks = evaluateRotation(events, unlockAttempts: 20);
      expect(checks.where((check) => !check.pass).map((check) => check.name), [
        '20/20 desbloqueos',
        'Cero cambios con pantalla apagada',
        'Un cambio diario y cambios completos',
      ]);
    },
  );
}
