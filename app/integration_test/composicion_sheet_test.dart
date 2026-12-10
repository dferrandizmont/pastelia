import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/png_export.dart';
import 'package:pastelia/render/style_renderer.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'exports 48 Composición candidates',
    timeout: const Timeout(Duration(minutes: 15)),
    (tester) async {
      await tester.runAsync(() async {
        // Android's app-specific external directory is accessible to adb
        // without granting storage permissions. Run with --no-uninstall.
        final root = Platform.isAndroid
            ? await getExternalStorageDirectory()
            : await getApplicationDocumentsDirectory();
        if (root == null) throw StateError('External storage is unavailable');
        final directory = await root.createTemp('composicion-sheet-');

        const width = 540;
        const height = 1206;
        const style = 'composicion';
        const engineVersion = 1;
        final renderer = await StyleRenderer.load(
          style,
          engineVersion: engineVersion,
        );
        final entries = <Map<String, Object>>[];
        for (var seed = 1; seed <= 48; seed++) {
          final recipe = Recipe(
            seed: seed,
            style: style,
            engineVersion: engineVersion,
          );
          final filename = '$seed.png';
          final png = File.fromUri(directory.uri.resolve(filename));
          final image = await renderer.renderImage(recipe, width, height);
          try {
            await png.writeAsBytes(await encodePng(image), flush: true);
          } finally {
            image.dispose();
          }
          entries.add({
            'seed': seed,
            'code': recipe.toCode(),
            'filename': filename,
          });
        }

        final index = File.fromUri(directory.uri.resolve('index.json'));
        await index.writeAsString(
          const JsonEncoder.withIndent('  ')
              .convert({'width': width, 'height': height, 'recipes': entries}),
          flush: true,
        );
        debugPrintSynchronously('COMPOSICION_SHEET_DIR=${directory.path}');
      });
    },
  );
}
