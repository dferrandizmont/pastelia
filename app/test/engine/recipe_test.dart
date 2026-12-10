import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/palette.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/engine/styles/styles.dart';

void main() {
  test('defaults fit a short code', () {
    final recipe = Recipe(seed: 1);
    expect(recipe.toCode(), 'm1-00000001-d');
    expect(Recipe.fromCode(recipe.toCode()).toJson(), recipe.toJson());
  });

  test('the featured Malla literals keep their code and default recipe', () {
    const featured = [
      'm1-00000001-d',
      'm1-00000002-d',
      'm1-00000003-d',
      'm1-00000004-d',
      'm1-00000005-d',
      'm1-00000006-d',
      'm1-00000007-d',
      'm1-00000008-d',
      'm1-00000009-d',
      'm1-0000000a-d',
      'm1-0000000b-d',
      'm1-0000000c-d',
      'm1-0000000d-d',
      'm1-0000000e-d',
      'm1-0000000f-d',
      'm1-00000010-d',
      'm1-00000011-d',
      'm1-00000012-d',
      'm1-00000013-d',
      'm1-00000014-d',
      'm1-00000015-d',
      'm1-00000016-d',
      'm1-00000017-d',
      'm1-00000018-d',
    ];
    for (final (index, code) in featured.indexed) {
      final recipe = Recipe.fromCode(code);
      expect(recipe.toCode(), code);
      expect(recipe.toJson(), {
        'engineVersion': 1,
        'style': 'malla',
        'seed': index + 1,
        'softness': .6,
        'grain': .35,
        'amount': .5,
      });
    }
  });

  test('each style round-trips both the default and extended payload', () {
    const prefixes = {
      'malla': 'm1',
      'papel': 'rc1',
      'modulo': 'mo1',
      'relieve': 're1',
      'vidrio': 'vi1',
      'tinta': 'ti1',
      'seda': 'se1',
      'capas': 'ca1',
      'dunas': 'du1',
      'composicion': 'co1',
      'bloques': 'bl1',
      'organico': 'or1',
    };
    for (final MapEntry(key: style, value: prefix) in prefixes.entries) {
      final simple = Recipe(seed: 0xfedcba98, style: style);
      final customized = simple.copyWith(
        softness: .13,
        grain: .24,
        amount: .75,
        variant: style == 'malla' ? 42 : 0,
        paletteFamily: PaletteFamily.terrosa,
        paletteOverride: const [OkLch(.85, .045, 140)],
      );
      expect(simple.toCode(), '$prefix-fedcba98-d');
      for (final recipe in [simple, customized]) {
        final code = recipe.toCode();
        expect(code, startsWith('$prefix-fedcba98-'));
        expect(Recipe.fromCode(code).toCode(), code);
        expect(Recipe.fromCode(code).toJson(), recipe.toJson());
        expect(Recipe.fromJson(recipe.toJson()).toCode(), code);
      }
      if (const ['dunas', 'composicion', 'organico'].contains(style)) {
        expect(customized.anotherVersion(0)?.toCode(), customized.toCode());
        expect(customized.anotherVersion(42)?.variant, 42);
      } else if (!styles[style]!.available) {
        expect(customized.anotherVersion(0), isNull);
        expect(customized.anotherVersion(42), isNull);
      }
    }
  });

  test('legacy JSON without a style is Malla', () {
    final recipe = Recipe.fromJson({'seed': 7, 'engineVersion': 1});
    expect(recipe.style, 'malla');
    expect(recipe.toCode(), 'm1-00000007-d');
  });

  test('withStyle preserves colors, seed and settings', () {
    for (final original in [
      Recipe(seed: 7, softness: .23, grain: .49, amount: .81, variant: 42),
      Recipe(seed: 9, paletteFamily: PaletteFamily.terrosa),
      Recipe(seed: 12, paletteOverride: const [OkLch(.85, .075, 19)]),
    ]) {
      final changed = original.withStyle('vidrio');
      expect(changed.toJson(), {
        ...original.toJson()..remove('variant'),
        'style': 'vidrio',
      });
      expect(
        changed.fittedPalette.map((c) => (c.l, c.c, c.h)),
        original.fittedPalette.map((c) => (c.l, c.c, c.h)),
      );
      expect(original.withStyle('malla'), same(original));
    }
    expect(() => Recipe(seed: 1).withStyle('desconocido'), throwsArgumentError);
  });

  test('withStylePinned keeps the effective pigments across style changes', () {
    Iterable<(double, double, double)> pigments(List<OkLch> palette) =>
        palette.map((color) => (color.l, color.c, color.h));

    for (final original in [
      Recipe(seed: 9, softness: .23, grain: .49, amount: .81, variant: 42),
      Recipe(style: 'capas', seed: 9),
      Recipe(style: 'dunas', seed: 2),
      Recipe(style: 'organico', seed: 7, variant: 3),
      Recipe(seed: 12, paletteOverride: const [OkLch(.85, .3, 19)]),
    ]) {
      expect(original.withStylePinned(original.style), same(original));
      for (final style in Recipe.supportedStyles.where(
        (id) => id != original.style,
      )) {
        final changed = original.withStylePinned(style);
        expect(changed.style, style);
        expect(changed.engineVersion, styles[style]!.engineVersion);
        expect(changed.seed, original.seed);
        expect(changed.softness, original.softness);
        expect(changed.grain, original.grain);
        expect(changed.amount, original.amount);
        expect(changed.variant, 0);
        expect(changed.effectivePaletteFamily, isNull);
        final expected = pigments(original.effectivePalette);
        expect(pigments(changed.paletteOverride!), expected);
        expect(pigments(changed.effectivePalette), expected);
        expect(
          pigments(Recipe.fromCode(changed.toCode()).effectivePalette),
          expected,
        );
      }
    }
    expect(Recipe(seed: 9).withStyle('organico').paletteOverride, isNull);
    expect(
      () => Recipe(seed: 9).withStylePinned('desconocido'),
      throwsArgumentError,
    );
  });

  test('new palettes replay deterministically and respect their family', () {
    const size = (width: 270.0, height: 600.0);
    final originals = [
      for (final style in Recipe.supportedStyles) Recipe(style: style, seed: 1),
      Recipe(style: 'dunas', seed: 2),
      Recipe(style: 'capas', seed: 9),
      Recipe(seed: 0xFFFFFFFF, paletteFamily: PaletteFamily.terrosa),
    ];
    for (final original in originals) {
      final generator = styles[original.style]!.generator;
      final earthy = colorFamilyOf(original) == ColorFamily.terrosa;
      var current = original;
      var repeated = Recipe.fromCode(original.toCode());
      for (var n = 1; n <= 12; n++) {
        final reason = '${original.toCode()}, variant $n';
        final next = current.nextVersion(changePalette: true)!;
        repeated = repeated.nextVersion(changePalette: true)!;
        expect(next.variant, n, reason: reason);
        expect(next.seed, original.seed, reason: reason);
        expect(next.paletteFamily, original.paletteFamily, reason: reason);
        expect(next.paletteOverride, isNotNull, reason: reason);
        expect(next.toCode(), repeated.toCode(), reason: reason);
        expect(
          samePalette(next.effectivePalette, current.effectivePalette),
          isFalse,
          reason: reason,
        );
        if (earthy) {
          expect(colorFamilyOf(next), ColorFamily.terrosa, reason: reason);
        } else {
          expect(
            colorFamilyOf(next),
            isNot(ColorFamily.terrosa),
            reason: reason,
          );
        }
        final palette = next.effectivePalette;
        for (final (index, color) in palette.indexed) {
          final lab = color.toLab();
          expect(isInSrgbGamut(lab.toLinearSrgb()), isTrue, reason: reason);
          for (final previous in palette.take(index)) {
            expect(
              lab.distanceSquared(previous.toLab()),
              greaterThanOrEqualTo(.04 * .04),
              reason: reason,
            );
          }
        }
        final restored = Recipe.fromCode(next.toCode());
        expect(colorFamilyOf(restored), colorFamilyOf(next), reason: reason);
        expect(
          generator.uniformsFor(restored, size),
          generator.uniformsFor(next, size),
          reason: reason,
        );
        current = next;
      }
    }
  });

  test('Tinta variants 1 and 2 change at least one of the two active inks', () {
    final original = Recipe.fromCode('ti1-00000006-IA');
    final first = original.nextVersion(changePalette: true)!;
    final second = first.nextVersion(changePalette: true)!;
    final generator = styles['tinta']!.generator;
    const canvas = (width: 270.0, height: 600.0);

    // The ink colors begin after the size, settings and paper. This seed
    // prints with two plates, so the third uniform color is unused.
    expect(first.variant, 1);
    expect(second.variant, 2);
    expect(
      generator.uniformsFor(second, canvas).sublist(7, 13),
      isNot(generator.uniformsFor(first, canvas).sublist(7, 13)),
    );
  });

  test(
    'automatic variants change painted pigments and pin safely to Malla',
    () {
      const canvas = (width: 9.0, height: 20.0);
      for (final style in styles.values) {
        Set<(double, double, double)> pigments(Recipe recipe) => style.generator
            .paintedPigmentsFor(recipe, canvas)
            .map((lab) => (lab.l, lab.a, lab.b))
            .toSet();

        for (final family in PaletteFamily.values) {
          for (var seed = 0; seed < 32; seed++) {
            var current = Recipe(
              style: style.id,
              seed: seed,
              amount: const [0.0, 0.5, 1.0][seed % 3],
              paletteFamily: family,
            );
            for (var n = 1; n <= 3; n++) {
              final reason = '${style.id}, $family, seed $seed, variant $n';
              final next = current.nextVersion(changePalette: true);
              expect(next, isNotNull, reason: reason);
              final actual = pigments(next!);
              expect(
                actual.difference(pigments(current)),
                isNotEmpty,
                reason: reason,
              );
              expect(
                actual.difference(pigments(current.copyWith(variant: n))),
                isNotEmpty,
                reason: reason,
              );

              final mesh = next.withStylePinned('malla').copyWith(variant: 0);
              final palette = mesh.effectivePalette;
              final base = mallaComposition(mesh.seed, mesh.variant, palette);
              expect(
                fitsMallaLayout(base.layout, palette),
                isTrue,
                reason: reason,
              );
              current = next;
            }
          }
        }
      }
    },
  );

  test('Composición automatic variants keep both background fields light', () {
    final original = Recipe.fromCode('co1-00000003-d');
    final next = original.nextVersion(changePalette: true)!;
    final generator = styles['composicion']!.generator;
    const canvas = (width: 270.0, height: 600.0);
    final replay = Recipe.fromCode(next.toCode());
    final uniforms = generator.uniformsFor(replay, canvas);
    expect(replay.variant, 1);
    expect(uniforms[10], greaterThanOrEqualTo(.82));
    expect(uniforms[13], greaterThanOrEqualTo(.82));

    final explicit = original.copyWith(
      paletteOverride: [TerrosaTone.salviaOsc.color, TerrosaTone.rosaC.color],
      variant: 1,
    );
    for (final recipe in [
      explicit,
      explicit.nextVersion(changePalette: false)!,
    ]) {
      final replay = Recipe.fromCode(recipe.toCode());
      final uniforms = generator.uniformsFor(replay, canvas);
      expect([
        uniforms[10],
        uniforms[13],
      ], contains(TerrosaTone.salviaOsc.color.l));
    }
  });

  test('issued Malla codes keep their original palette across variants', () {
    const originalCode = 'm1-00000007-d';
    const variantCode = 'm1-00000007-EAAAACo';
    final original = Recipe.fromCode(originalCode);
    final variant = Recipe.fromCode(variantCode);
    expect(variant.variant, 42);
    expect(variant.paletteOverride, isNull);
    expect(
      samePalette(variant.effectivePalette, original.effectivePalette),
      isTrue,
    );
    expect(original.anotherVersion(42)!.toCode(), variantCode);
    final newVariant = original.nextVersion(changePalette: true)!;
    expect(newVariant.toCode(), isNot(original.toCode()));
    expect(original.toCode(), originalCode);
    expect(variant.toCode(), variantCode);
    expect(
      variant.copyWith(variant: 0xFFFFFFFF).nextVersion(changePalette: true),
      isNull,
    );
  });

  test('literal historical codes keep their settings and palette', () {
    const settingsCode = 'm1-1234abcd-Bz_QAAAAAAAAP-AAAAAAAAA_8AAAAAAAAA';
    const paletteCode =
        'm1-0000002a-CT_AAAAAAAAAP-wAAAAAAAA_sAAAAAAAAEBAAAAA'
        'AAAAP-oAAAAAAAA_oAAAAAAAAEBwAAAAAAAA';
    final settings = Recipe.fromCode(settingsCode);
    expect(settings.seed, 0x1234abcd);
    expect((settings.softness, settings.grain, settings.amount), (.25, .5, 1));
    expect(settings.toCode(), settingsCode);
    final palette = Recipe.fromCode(paletteCode);
    expect(palette.seed, 42);
    expect(palette.softness, .125);
    expect(palette.variant, 0);
    expect(
      palette.paletteOverride!.map((color) => (color.l, color.c, color.h)),
      [(.875, .0625, 32.0), (.8125, .03125, 256.0)],
    );
    expect(palette.toCode(), paletteCode);
  });

  test('JSON and code preserve doubles and palette overrides', () {
    final recipes = [
      Recipe(seed: 0, softness: 0, grain: 1, amount: 0.12345678901234567),
      Recipe(seed: 42, amount: 1),
      Recipe(
        seed: 0xFFFFFFFF,
        softness: 0.9876543210987654,
        grain: -0.0,
        paletteOverride: const [
          OkLch(0.902324523435, 0.072565221234, 19.225421134234),
          OkLch(0.84, 0.05, 248.325431235692),
        ],
      ),
    ];
    for (final recipe in recipes) {
      final code = recipe.toCode();
      expect(Recipe.fromCode(code).toCode(), code);
      expect(Recipe.fromCode(code).toJson(), recipe.toJson());
      final json =
          jsonDecode(jsonEncode(recipe.toJson())) as Map<String, Object?>;
      expect(Recipe.fromJson(json).toCode(), code);
    }
  });

  test('rejects invalid codes, versions and settings', () {
    expect(
      () => Recipe.fromCode('zz1-00000001-d'),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('Prefijo de estilo o versión desconocido: zz1'),
        ),
      ),
    );
    expect(() => Recipe.fromCode('m2-00000001-d'), throwsFormatException);
    expect(() => Recipe.fromCode('m1-00000001-AA'), throwsFormatException);
    expect(() => Recipe(seed: 1, softness: double.nan), throwsRangeError);
    expect(() => Recipe(seed: -1), throwsRangeError);
    expect(() => Recipe(seed: 1, engineVersion: 2), throwsArgumentError);
  });
}
