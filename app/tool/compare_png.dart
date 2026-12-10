import 'dart:io';

import 'package:image/image.dart' as img;

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln('Uso: dart run tool/compare_png.dart <a.png> <b.png>');
    exitCode = 64;
    return;
  }
  try {
    await _compare(args[0], args[1]);
  } catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}

Future<void> _compare(String firstPath, String secondPath) async {
  final first = await _readRgba(firstPath);
  final second = await _readRgba(secondPath);
  if (first.width != second.width || first.height != second.height) {
    throw FormatException(
      'Tamaños distintos: ${first.width}×${first.height} y ${second.width}×${second.height}',
    );
  }

  final a = first.getBytes(order: img.ChannelOrder.rgba);
  final b = second.getBytes(order: img.ChannelOrder.rgba);
  final sums = List.filled(4, 0);
  final maxima = List.filled(4, 0);
  var exceeding = 0;
  for (var pixel = 0; pixel < a.length; pixel += 4) {
    var exceeds = false;
    for (var channel = 0; channel < 4; channel++) {
      final difference = (a[pixel + channel] - b[pixel + channel]).abs();
      sums[channel] += difference;
      if (difference > maxima[channel]) maxima[channel] = difference;
      exceeds |= difference > 2;
    }
    if (exceeds) exceeding++;
  }

  final pixels = first.width * first.height;
  const labels = ['R', 'G', 'B', 'A'];
  stdout.writeln('Canal   Media   Máxima');
  for (var i = 0; i < labels.length; i++) {
    final mean = (sums[i] / pixels).toStringAsFixed(4);
    stdout.writeln('${labels[i]}       $mean  ${maxima[i]}');
  }
  stdout.writeln(
    'Píxeles con algún canal > 2: ${(100 * exceeding / pixels).toStringAsFixed(4)} %',
  );
}

Future<img.Image> _readRgba(String path) async {
  final decoded = await img.decodePngFile(path);
  if (decoded == null) throw FormatException('PNG no válido: $path');
  return decoded.convert(
    format: img.Format.uint8,
    numChannels: 4,
    withPalette: false,
  );
}
