import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/style_renderer.dart';

typedef _Tile = ({Recipe recipe, int column, int row});

void contactSheetTest(String style) => testContactSheet(style);

void testContactSheet(String style) {
  TestWidgetsFlutterBinding.ensureInitialized();

  final rows = Platform.environment['PASTELIA_CONTACT'] == '48' ? 8 : 4;
  test(
    'renders ${6 * rows} seeds of $style with the runtime shader',
    () async {
      const columns = 6;
      final folder = await Directory('build/contact/$style')
          .create(recursive: true);
      await _renderSheet(
        File('${folder.path}/sheet.png'),
        [
          for (var index = 0; index < columns * rows; index++)
            (
              recipe: Recipe(seed: index + 1, style: style),
              column: index % columns,
              row: index ~/ columns,
            ),
        ],
        columns: columns,
        rows: rows,
        writeTiles: true,
      );
    },
    skip: !const ['1', '48'].contains(Platform.environment['PASTELIA_CONTACT']),
  );
}

void testFeaturedContactSheet() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renders the featured recipes for the eleven new styles', () async {
    const rows = 4;
    final codes = jsonDecode(
      await File('assets/featured.json').readAsString(),
    ) as List<dynamic>;
    final byStyle = <String, List<Recipe>>{};
    for (final code in codes.cast<String>()) {
      final recipe = Recipe.fromCode(code);
      if (recipe.style == 'malla') continue;
      (byStyle[recipe.style] ??= []).add(recipe);
    }
    expect(byStyle, hasLength(11));
    for (final recipes in byStyle.values) {
      expect(recipes, hasLength(rows));
    }
    final folder = await Directory('build/contact').create(recursive: true);
    await _renderSheet(
      File('${folder.path}/destacados.png'),
      [
        for (final (column, recipes) in byStyle.values.indexed)
          for (final (row, recipe) in recipes.indexed)
            (recipe: recipe, column: column, row: row),
      ],
      columns: byStyle.length,
      rows: rows,
    );
  }, skip: Platform.environment['PASTELIA_CONTACT'] != 'featured');
}

Future<void> _renderSheet(
  File output,
  Iterable<_Tile> tiles, {
  required int columns,
  required int rows,
  bool writeTiles = false,
}) async {
  const width = 270;
  const height = 600;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final images = <ui.Image>[];
  ui.Picture? picture;
  try {
    for (final (:recipe, :column, :row) in tiles) {
      final renderer = await StyleRenderer.load(
        recipe.style,
        engineVersion: recipe.engineVersion,
      );
      final image = await renderer.renderImage(recipe, width, height);
      images.add(image);
      if (writeTiles) {
        await _writePng(
          image,
          File('${output.parent.path}/${recipe.seed}.png'),
        );
      }
      canvas.drawImage(
        image,
        ui.Offset((column * width).toDouble(), (row * height).toDouble()),
        ui.Paint(),
      );
    }
    picture = recorder.endRecording();
    final sheet = await picture.toImage(columns * width, rows * height);
    try {
      await _writePng(sheet, output);
    } finally {
      sheet.dispose();
    }
  } finally {
    (picture ?? recorder.endRecording()).dispose();
    for (final image in images) {
      image.dispose();
    }
  }
}

Future<void> _writePng(ui.Image image, File file) async {
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await file.writeAsBytes(
    png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
  );
}
