import '../palette.dart';
import 'bloques.dart';
import 'cantos.dart';
import 'capas.dart';
import 'composicion.dart';
import 'dunas.dart';
import 'malla.dart';
import 'modulo.dart';
import 'organico.dart';
import 'papel.dart';
import 'prisma.dart';
import 'relieve.dart';
import 'seda.dart';
import 'style_generator.dart';
import 'terrazo.dart';
import 'tinta.dart';
import 'vidrio.dart';

final class Style {
  const Style(
    this.generator, {
    required this.codePrefix,
    this.available = true,
    this.defaultPaletteFamily,
  });

  final StyleGenerator generator;
  final String codePrefix;
  final bool available;
  final PaletteFamily? defaultPaletteFamily;

  String get id => generator.id;
  int get engineVersion => generator.engineVersion;
}

// Keep older entries here when adding a version, with the current one last.
const _versions = [
  Style(MallaGenerator(), codePrefix: 'm'),
  Style(PapelGenerator(), codePrefix: 'rc'),
  Style(ModuloGenerator(), codePrefix: 'mo'),
  Style(RelieveGenerator(), codePrefix: 're'),
  Style(VidrioGenerator(), codePrefix: 'vi'),
  Style(TintaGenerator(), codePrefix: 'ti'),
  Style(SedaGenerator(), codePrefix: 'se'),
  Style(CapasGenerator(), codePrefix: 'ca'),
  Style(DunasGenerator(), codePrefix: 'du'),
  Style(ComposicionGenerator(), codePrefix: 'co'),
  Style(BloquesGenerator(), codePrefix: 'bl'),
  Style(
    OrganicoGenerator(),
    codePrefix: 'or',
    defaultPaletteFamily: PaletteFamily.terrosa,
  ),
  Style(CantosGenerator(), codePrefix: 'ct'),
  Style(PrismaGenerator(), codePrefix: 'pr'),
  Style(TerrazoGenerator(), codePrefix: 'te'),
];

final _current = {for (final style in _versions) style.id: style};

/// Current engine version of each published style, in gallery order.
final Map<String, Style> styles = Map.unmodifiable({
  for (final style in _current.values)
    if (style.available) style.id: style,
});

final _byCodePrefix = {
  for (final style in _versions)
    '${style.codePrefix}${style.engineVersion}': style,
};

Style? styleForCodePrefix(String prefix) => _byCodePrefix[prefix];

Style? styleFor(String id, {int? engineVersion}) {
  final current = _current[id];
  if (engineVersion == null || current?.engineVersion == engineVersion) {
    return current;
  }
  for (final style in _versions) {
    if (style.id == id && style.engineVersion == engineVersion) return style;
  }
  return null;
}
