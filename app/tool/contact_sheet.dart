import 'dart:io';

import 'package:image/image.dart' as img;

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln(
      'dart run tool/contact_sheet.dart <png-directory> <output.jpg>',
    );
    exitCode = 64;
    return;
  }

  try {
    await _writeSheet(Directory(args[0]), File(args[1]));
  } on FileSystemException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}

Future<void> _writeSheet(Directory input, File output) async {
  const columns = 8;
  const rows = 6;
  const sourceWidth = 540;
  const sourceHeight = 1206;
  const tileWidth = sourceWidth ~/ 2;
  const tileHeight = sourceHeight ~/ 2;
  const gutter = 12;
  const labelHeight = 34;
  final sheet = img.Image(
    width: columns * (tileWidth + gutter) + gutter,
    height: rows * (tileHeight + labelHeight + gutter) + gutter,
  );
  img.fill(sheet, color: img.ColorRgb8(255, 255, 255));
  final font = img.arial24;
  final labelColor = img.ColorRgb8(32, 32, 32);

  for (var index = 0; index < columns * rows; index++) {
    final seed = '${index + 1}';
    final png = File.fromUri(input.uri.resolve('$seed.png'));
    final image = img.decodePng(await png.readAsBytes());
    if (image == null ||
        image.width != sourceWidth ||
        image.height != sourceHeight) {
      throw FormatException(
        'Expected a $sourceWidth×$sourceHeight PNG: ${png.path}',
      );
    }
    final tile = img.copyResize(
      image,
      width: tileWidth,
      interpolation: img.Interpolation.average,
    );
    final x = gutter + (index % columns) * (tileWidth + gutter);
    final y = gutter + (index ~/ columns) * (tileHeight + labelHeight + gutter);
    img.compositeImage(sheet, tile, dstX: x, dstY: y);

    final labelWidth = seed.codeUnits.fold<int>(
      0,
      (width, digit) => width + font.characters[digit]!.xAdvance,
    );
    img.drawString(
      sheet,
      seed,
      font: font,
      color: labelColor,
      x: x + (tileWidth - labelWidth) ~/ 2,
      y: y + tileHeight + 4,
    );
  }

  await output.writeAsBytes(img.encodeJpg(sheet, quality: 92));
}
