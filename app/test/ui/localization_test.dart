import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/screens/favorites_screen.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/screens/welcome_screen.dart';

import 'harness.dart';

Map<String, Object?> _arb(String name) =>
    jsonDecode(File('lib/l10n/$name.arb').readAsStringSync())
        as Map<String, Object?>;

void main() {
  setUpAll(loadBricolage);

  test('both ARB files define the same keys', () {
    Set<String> keys(Map<String, Object?> arb) =>
        arb.keys.where((k) => !k.startsWith('@')).toSet();
    final en = keys(_arb('app_en'));
    final es = keys(_arb('app_es'));
    expect(es.difference(en), isEmpty, reason: 'only in Spanish');
    expect(en.difference(es), isEmpty, reason: 'only in English');
  });

  test('every Spanish placeholder matches the English ones', () {
    final en = _arb('app_en');
    final es = _arb('app_es');
    final holder = RegExp(r'\{(\w+)\}');
    for (final key in en.keys.where((k) => !k.startsWith('@'))) {
      Set<String> names(Object? v) =>
          holder.allMatches(v! as String).map((m) => m[1]!).toSet();
      expect(names(es[key]), names(en[key]), reason: key);
    }
  });

  test('the UI source has no fixed user-facing strings', () {
    // Text('...') with letters; the sample clock "10:10" is not language.
    final fixed = RegExp(r'''Text\(\s*['"][A-Za-z]''');
    for (final file in Directory('lib/ui').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      expect(
        fixed.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });

  for (final (language, title, surprise, apply, empty) in [
    (
      AppLanguage.en,
      'Pastelia',
      'Surprise me',
      'Apply to both',
      'No favorites yet',
    ),
    (
      AppLanguage.es,
      'Pastelia',
      'Sorpréndeme',
      'Aplicar en ambas',
      'Aún no tienes favoritos',
    ),
  ]) {
    testWidgets('every screen speaks ${language.name}', (tester) async {
      usePhone(tester);
      final harness = await openHarness(
        tester,
        welcomeSeen: false,
        settings: (s) => s.copyWith(language: language),
      );
      await pumpApp(tester, harness);
      expect(
        find.text(language == AppLanguage.en ? 'Get started' : 'Empezar'),
        findsOneWidget,
      );
      expect(find.byType(WelcomeScreen), findsOneWidget);

      await tester.tap(
        find.text(language == AppLanguage.en ? 'Get started' : 'Empezar'),
      );
      await settleIo(
        tester,
        until: () => harness.services.settings.value.welcomeSeen,
      );
      await tester.pumpAndSettle();
      expect(find.byType(GalleryScreen), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(find.text(surprise), findsOneWidget);

      final context = tester.element(find.byType(GalleryScreen));
      final navigator = Navigator.of(context);
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => DetailScreen(recipe: Recipe(seed: 12)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(apply), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();

      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const FavoritesScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text(empty), findsOneWidget);
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'welcome and gallery hold up at 1.3x text in ${brightness.name}',
      (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        usePhone(tester, textScale: 1.3);
        final harness = await openHarness(tester, welcomeSeen: false);
        await pumpApp(tester, harness);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Get started'));
        await settleIo(
          tester,
          until: () => harness.services.settings.value.welcomeSeen,
        );
        await tester.pumpAndSettle();
        expect(find.byType(GalleryScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
