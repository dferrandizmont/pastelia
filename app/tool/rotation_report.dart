import 'dart:convert';
import 'dart:io';

typedef RotationEvent = Map<String, Object?>;
typedef Check = ({String name, bool pass, String detail});

Future<void> main(List<String> args) async {
  final attempts = args.length >= 2 ? int.tryParse(args[1]) : null;
  final limits = <String, double>{'peak-mib': 100, 'idle-mib': 80};
  var valid = attempts != null && attempts >= 0;
  for (final option in args.skip(2)) {
    final match = RegExp(r'^--(peak-mib|idle-mib)=(.+)$').firstMatch(option);
    final value = double.tryParse(match?.group(2) ?? '');
    if (match == null || value == null || !value.isFinite || value <= 0) {
      valid = false;
    } else {
      limits[match.group(1)!] = value;
    }
  }
  if (!valid) {
    stderr.writeln(
      'Uso: dart run tool/rotation_report.dart <events.jsonl> '
      '<desbloqueos observados> [--peak-mib=100] [--idle-mib=80]',
    );
    exitCode = 64;
    return;
  }
  try {
    final events = await File(args.first)
        .openRead()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.trim().isNotEmpty)
        .map((line) => jsonDecode(line) as RotationEvent)
        .toList();
    final checks = evaluateRotation(
      events,
      unlockAttempts: attempts!,
      peakLimitMiB: limits['peak-mib']!,
      idleLimitMiB: limits['idle-mib']!,
    );
    for (final check in checks) {
      stdout.writeln(
        '${check.pass ? 'PASS' : 'FAIL'} ${check.name} (${check.detail})',
      );
    }
    exitCode = checks.every((check) => check.pass) ? 0 : 1;
  } on Object catch (error) {
    stderr.writeln('FAIL Registro ilegible ($error)');
    exitCode = 1;
  }
}

List<Check> evaluateRotation(
  List<RotationEvent> events, {
  required int unlockAttempts,
  double peakLimitMiB = 100,
  double idleLimitMiB = 80,
}) {
  Iterable<RotationEvent> ofType(String type) =>
      events.where((event) => event['type'] == type);
  final allChanges = ofType('change').toList();
  final changes = allChanges.where(
    (event) => event['reason'] == 'day' || event['reason'] == 'unlock',
  );
  final completed = changes.where((event) => event['status'] == 'ok').toList();
  final unlocks = ofType('unlock').toList();
  final unlockIds = _ids(unlocks);
  final finishedUnlocks = completed.where(
    (event) => event['reason'] == 'unlock',
  );
  final finishedUnlockIds = _ids(finishedUnlocks);
  final daily = completed.where((event) => event['reason'] == 'day').length;
  final idleById = {
    for (final event in ofType('idle'))
      if (event['screenOn'] == true) event['id']: event['idlePssKiB'],
  };
  var screenOff = false;
  var offEvents = 0;
  var offChanges = 0;
  final currentUnlocks = <String>{};
  final deferredUnlocks = <String>{};
  final offUnlocks = <String>{};
  for (final event in events) {
    switch (event['type']) {
      case 'screen' when event['on'] is bool:
        screenOff = event['on'] == false;
        if (screenOff) {
          offEvents++;
          currentUnlocks.clear();
        }
      case 'unlock':
        if (event['id'] case final String id) {
          if (screenOff) {
            // USER_PRESENT may arrive before the display is ready to draw.
            (event['screenOn'] == false ? deferredUnlocks : offUnlocks).add(id);
          } else if (event['screenOn'] == true) {
            currentUnlocks.add(id);
          }
        }
      case 'unlock_deferred':
        if (event['id'] case final String id
            when !screenOff && currentUnlocks.contains(id)) {
          deferredUnlocks.add(id);
        }
      case 'change':
        final status = event['status'];
        if ((screenOff && status != 'screen_off') ||
            offUnlocks.contains(event['id']) ||
            (status == 'ok' &&
                event['reason'] == 'unlock' &&
                !currentUnlocks.contains(event['id']) &&
                !deferredUnlocks.contains(event['id'])) ||
            event['screenOnAtStart'] != true ||
            (event['fadeStartMs'] != null &&
                event['screenOnAtFadeStart'] != true) ||
            (status == 'ok' && event['screenOnAtEnd'] != true)) {
          offChanges++;
        }
    }
  }
  return [
    _range(
      'Inicio del fundido ≤ 250 ms',
      completed.map((event) => event['fadeStartMs']),
      0,
      250,
      'ms',
    ),
    _range(
      'Duración del fundido entre 900 y 1100 ms',
      completed.map((event) => event['fadeDurationMs']),
      900,
      1100,
      'ms',
    ),
    _range(
      'PSS de pico ≤ $peakLimitMiB MiB',
      completed.map((event) => event['peakPssKiB']),
      1,
      peakLimitMiB * 1024,
      'KiB',
    ),
    _range(
      'PSS en reposo ≤ $idleLimitMiB MiB',
      completed.map((event) => idleById[event['id']]),
      1,
      idleLimitMiB * 1024,
      'KiB',
    ),
    (
      name: '20/20 desbloqueos',
      pass:
          unlockAttempts == 20 &&
          unlocks.length == 20 &&
          unlockIds.length == 20 &&
          finishedUnlocks.length == 20 &&
          finishedUnlockIds.containsAll(unlockIds),
      detail:
          '$unlockAttempts observados, ${unlocks.length} recibidos, '
          '${finishedUnlockIds.intersection(unlockIds).length} completados',
    ),
    (
      name: 'Cero cambios con pantalla apagada',
      pass: offEvents > 0 && completed.isNotEmpty && offChanges == 0,
      detail: '$offChanges cambios, $offEvents apagados registrados',
    ),
    (
      name: 'Un cambio diario y cambios completos',
      pass:
          daily == 1 &&
          completed.length == changes.length &&
          _ids(completed).length == completed.length,
      detail:
          '$daily diarios, ${completed.length}/${changes.length} completados',
    ),
  ];
}

Set<String> _ids(Iterable<RotationEvent> events) => {
  for (final event in events)
    if (event['id'] case final String id) id,
};

Check _range(
  String name,
  Iterable<Object?> values,
  num lower,
  num upper,
  String unit,
) {
  final samples = values.toList();
  final present = samples.whereType<num>().where((value) => value.isFinite);
  return (
    name: name,
    pass:
        samples.isNotEmpty &&
        present.length == samples.length &&
        present.every((value) => value >= lower && value <= upper),
    detail: present.isEmpty
        ? 'sin muestras'
        : '${present.reduce((a, b) => a < b ? a : b)}–'
              '${present.reduce((a, b) => a > b ? a : b)} $unit, '
              '${present.length}/${samples.length} muestras',
  );
}
