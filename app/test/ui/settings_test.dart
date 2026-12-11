import 'package:flutter/foundation.dart'
    show LicenseRegistry, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/version.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/ui/config.dart';
import 'package:pastelia/ui/screens/rotation_screen.dart';
import 'package:pastelia/ui/screens/settings_screen.dart';
import 'package:pastelia/ui/widgets/rotation_entry.dart';
import 'package:pastelia/ui/theme/app_theme.dart';

import 'harness.dart';

Future<Harness> openSettings(
  WidgetTester tester, {
  AppSettings Function(AppSettings)? settings,
  bool readOnly = false,
  double textScale = 1,
  bool showRotationSettings = false,
}) async {
  usePhone(tester, textScale: textScale);
  final harness = await openHarness(
    tester,
    settings: settings,
    readOnly: readOnly,
    showRotationSettings: showRotationSettings,
  );
  await pumpApp(tester, harness);
  await tester.tap(find.bySemanticsLabel(RegExp('^(Settings|Ajustes)\$')));
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  setUpAll(loadBricolage);

  testWidgets('shows the sections and no GitHub row while there is no repo', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openSettings(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    for (final text in [
      'Appearance',
      'Theme',
      'Language',
      'About',
      'About Pastelia',
      'Licenses',
      'Privacy policy',
      'Buy me a coffee',
      'No ads, no account and no internet.',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(kSourceUrl, isNull);
    expect(find.text('Code on GitHub'), findsNothing);
    // The system-colors switch is not offered: Android follows by itself.
    expect(find.byType(Switch), findsNothing);
    handle.dispose();
  });

  group('the rotation entry', () {
    testWidgets('is the first row on Android, with its status', (tester) async {
      const channel = MethodChannel('es.pastelia.app/wallpaper');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => 'both');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await openSettings(
        tester,
        showRotationSettings: true,
        settings: (s) => s.copyWith(rotationMode: RotationMode.daily),
      );
      await settleIo(tester);
      final rotation = find.text('Rotation');
      expect(rotation, findsOneWidget);
      // Before Appearance, the first section of the screen.
      expect(
        tester.getTopLeft(rotation).dy,
        lessThan(tester.getTopLeft(find.text('Appearance')).dy),
      );
      expect(find.text('Every day · 14 backgrounds'), findsOneWidget);

      await tester.tap(rotation);
      await tester.pumpAndSettle();
      expect(find.byType(RotationScreen), findsOneWidget);
      expect(find.text('A wallpaper that changes by itself'), findsOneWidget);
    });

    testWidgets('says it is off, and is in Spanish too', (tester) async {
      await openSettings(
        tester,
        showRotationSettings: true,
        settings: (s) => s.copyWith(language: AppLanguage.es),
      );
      expect(find.text('Rotación'), findsOneWidget);
      expect(find.text('Desactivada'), findsOneWidget);
    });

    testWidgets('is not there where the rotation is hidden', (tester) async {
      await openSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Rotation'), findsNothing);
      expect(find.byType(RotationEntry), findsNothing);
    });

    testWidgets('fits at 200% text', (tester) async {
      await openSettings(
        tester,
        showRotationSettings: true,
        textScale: 2,
        settings: (s) => s.copyWith(
          language: AppLanguage.es,
          rotationMode: RotationMode.onUnlock,
        ),
      );
      expect(find.text('Rotación'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the theme picker changes the app theme and is saved', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final harness = await openSettings(tester);
    Brightness brightness() =>
        Theme.of(tester.element(find.byType(SettingsScreen))).brightness;
    expect(brightness(), Brightness.light);

    await tester.tap(find.text('Dark'));
    await settleIo(
      tester,
      until: () => harness.services.settings.value.theme == AppTheme.dark,
    );
    await tester.pumpAndSettle();
    expect(harness.services.settings.value.theme, AppTheme.dark);
    expect(brightness(), Brightness.dark);

    await tester.tap(find.text('Light'));
    await settleIo(
      tester,
      until: () => harness.services.settings.value.theme == AppTheme.light,
    );
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);

    await tester.tap(find.text('System').first);
    await settleIo(
      tester,
      until: () => harness.services.settings.value.theme == AppTheme.system,
    );
    expect(harness.services.settings.value.theme, AppTheme.system);
    handle.dispose();
  });

  testWidgets('the language picker switches to Spanish and back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final harness = await openSettings(tester);

    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(find.text('Español'), findsOneWidget);
    await tester.tap(find.text('Español'));
    await settleIo(
      tester,
      until: () => harness.services.settings.value.language == AppLanguage.es,
    );
    await tester.pumpAndSettle();
    expect(find.text('Ajustes'), findsOneWidget);
    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Idioma'), findsOneWidget);
    expect(
      find.text('Sin anuncios, sin cuenta y sin internet.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Idioma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await settleIo(
      tester,
      until: () => harness.services.settings.value.language == AppLanguage.en,
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'the language screen has a top bar and keeps off the status bar',
    (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      tester.view.padding = const FakeViewPadding(top: 120);
      tester.view.viewPadding = const FakeViewPadding(top: 120);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      final harness = await openHarness(tester);
      await pumpApp(tester, harness);
      await tester.tap(find.bySemanticsLabel('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Language'));
      await tester.pumpAndSettle();

      expect(find.text('Language'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Language')).dy,
        greaterThanOrEqualTo(40),
      );
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Español'), findsNothing);
      expect(harness.services.settings.value.language, AppLanguage.system);
      handle.dispose();
    },
  );

  testWidgets('about shows the app version and licenses opens the page', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await openSettings(tester);
    expect(find.text('Version $appVersion'), findsOneWidget);

    await tester.tap(find.text('About Pastelia'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('with no ads and no account'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Licenses'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LicensePage), findsOneWidget);
    handle.dispose();
  });

  testWidgets('donation opens in the system browser', (tester) async {
    final handle = tester.ensureSemantics();
    final opened = <Uri>[];
    final previous = openExternalLink;
    openExternalLink = (uri) async {
      opened.add(uri);
      return true;
    };
    addTearDown(() => openExternalLink = previous);
    await openSettings(tester);
    await tester.ensureVisible(find.text('Buy me a coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy me a coffee'));
    await tester.pump();
    expect(opened, [Uri.parse('https://buymeacoffee.com/danielmf.dev')]);
    handle.dispose();
  });

  testWidgets('iOS hides the donation row', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await openSettings(tester);
      expect(find.text('Buy me a coffee'), findsNothing);
      expect(find.text('Privacy policy'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the privacy policy opens in the system browser', (tester) async {
    final handle = tester.ensureSemantics();
    final opened = <Uri>[];
    final previous = openExternalLink;
    openExternalLink = (uri) async {
      opened.add(uri);
      return true;
    };
    addTearDown(() => openExternalLink = previous);
    await openSettings(tester);
    await tester.tap(find.text('Privacy policy'));
    await tester.pump();
    expect(opened, [Uri.parse('https://pastelia.mainshai.com/privacy/')]);
    handle.dispose();
  });

  testWidgets('a link that cannot open says so', (tester) async {
    final handle = tester.ensureSemantics();
    final previous = openExternalLink;
    openExternalLink = (uri) async => false;
    addTearDown(() => openExternalLink = previous);
    await openSettings(tester);
    // The new section pushed the support row below the fold.
    await tester.ensureVisible(find.text('Buy me a coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy me a coffee'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Couldn't open the link."), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'the Bricolage Grotesque license is registered for the licenses page',
    (tester) async {
      registerFontLicenses();
      final licenses = await tester.runAsync(
        () => LicenseRegistry.licenses.toList(),
      );
      final font = licenses!.where(
        (l) => l.packages.contains('Bricolage Grotesque'),
      );
      expect(font, isNotEmpty);
      expect(
        font.first.paragraphs.map((p) => p.text).join(' '),
        contains('SIL OPEN FONT LICENSE'),
      );
    },
  );

  testWidgets('read-only settings are announced and do not crash', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhone(tester);
    final harness = await openHarness(tester, readOnly: true);
    await tester.pumpWidget(
      TestApp(harness: harness, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("Pastelia can't save data"), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await settleIo(tester);
    expect(find.textContaining("Pastelia can't save data"), findsWidgets);
    handle.dispose();
  });

  testWidgets('large text fits in settings', (tester) async {
    final handle = tester.ensureSemantics();
    await openSettings(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
