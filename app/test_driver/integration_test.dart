import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (Map<String, dynamic>? data) async {
    if (data == null) return;
    final payload = data['performance'];
    await writeResponseData(
      payload is Map<String, dynamic> ? payload : data,
      testOutputFilename: 'performance',
    );
  },
);
