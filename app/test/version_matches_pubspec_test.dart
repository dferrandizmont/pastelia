import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/version.dart';

void main() {
  test('appVersion and appBuild match pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\S+)\+(\d+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec)!;
    expect(appVersion, match.group(1));
    expect(appBuild, int.parse(match.group(2)!));
  });
}
