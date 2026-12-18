import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/style_renderer.dart';

typedef _Tile = ({Recipe recipe, int column, int row});

void contactSheetTest(String style, {List<Recipe> userRecipes = const []}) =>
    testContactSheet(style, userRecipes: userRecipes);

void testContactSheet(String style, {List<Recipe> userRecipes = const []}) {
  TestWidgetsFlutterBinding.ensureInitialized();

  const columns = 6;
  final rows = Platform.environment['PASTELIA_CONTACT'] == '48' ? 8 : 4;
  final enabled = const [
    '1',
    '48',
  ].contains(Platform.environment['PASTELIA_CONTACT']);
  final seeds = [
    for (var i = 0; i < columns * rows; i++) Recipe(seed: i + 1, style: style),
  ];
  List<_Tile> grid(List<Recipe> recipes) => [
    for (final (index, recipe) in recipes.indexed)
      (recipe: recipe, column: index % columns, row: index ~/ columns),
  ];
  test('renders ${6 * rows} seeds of $style with the runtime shader', () async {
    final folder = await Directory('build/contact/$style')
        .create(recursive: true);
    await _renderSheet(
      File('${folder.path}/sheet.png'),
      grid(seeds),
      columns: columns,
      rows: rows,
      writeTiles: true,
    );
  }, skip: !enabled);
  if (userRecipes.isEmpty) return;
  test('renders user palettes and native-size thumbnails of $style', () async {
    final folder = await Directory('build/contact/$style')
        .create(recursive: true);
    final userRows = (userRecipes.length + columns - 1) ~/ columns;
    await _renderSheet(
      File('${folder.path}/user.png'),
      grid(userRecipes),
      columns: columns,
      rows: userRows,
    );
    await _renderSheet(
      File('${folder.path}/thumbnails.png'),
      grid([...seeds, ...userRecipes]),
      columns: columns,
      rows: rows + userRows,
      width: 42,
      height: 88,
    );
  }, skip: !enabled);
}

void testUserContactSheet(String style, List<Recipe> recipes) {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renders six user palettes of $style with the runtime shader', () async {
    const columns = 3;
    expect(recipes, hasLength(6));
    final folder = await Directory('build/contact/$style')
        .create(recursive: true);
    await _renderSheet(
      File('${folder.path}/sheet-user.png'),
      [
        for (final (index, recipe) in recipes.indexed)
          (recipe: recipe, column: index % columns, row: index ~/ columns),
      ],
      columns: columns,
      rows: 2,
    );
  }, skip: Platform.environment['PASTELIA_CONTACT'] != '1');
}

void testFeaturedContactSheet() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('renders 14 columns of featured recipes', () async {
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
    expect(byStyle, hasLength(14));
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
  int width = 270,
  int height = 600,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final images = <ui.Image>[];
  ui.Picture? picture;
  try {
    for (final (:recipe, :column, :row) in tiles) {
      final renderer = await StyleRenderer.load(
        recipe.style,
        engineVersion: recipe.engineVersion,
        allowUnavailable: true,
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
