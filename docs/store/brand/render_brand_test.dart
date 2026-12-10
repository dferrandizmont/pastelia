// Renderiza con el motor real (shader de malla) las imágenes base de la marca.
// No es un test de la suite: `build.py` lo copia a `app/test/` mientras corre
// y lo borra después. Entrada por entorno:
//   BRAND_OUT   carpeta de salida
//   BRAND_JOBS  `nombre|código|ancho|alto` separados por comas
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/malla.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/malla_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('brand renders', () async {
    final out = Directory(Platform.environment['BRAND_OUT']!)
      ..createSync(recursive: true);
    final renderer = await MallaRenderer.load();
    for (final job in Platform.environment['BRAND_JOBS']!.split(',')) {
      final [name, code, w, h] = job.split('|');
      final image = await renderer.renderImage(
        fromRecipe(Recipe.fromCode(code)),
        int.parse(w),
        int.parse(h),
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${out.path}/$name.png').writeAsBytesSync(
        png!.buffer.asUint8List(),
      );
      image.dispose();
    }
  });
}
