import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/ui/app.dart';
import 'package:pastelia/ui/screens/gallery_screen.dart';
import 'package:pastelia/ui/screens/welcome_screen.dart';

import 'harness.dart';

void main() {
  setUpAll(loadBricolage);

  testWidgets('first launch shows the welcome screen and marks it seen', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, welcomeSeen: false);
    await pumpApp(tester, harness);

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(GalleryScreen), findsNothing);
    expect(
      find.text('Pastel wallpapers, drawn on your device'),
      findsOneWidget,
    );
    expect(find.text('Get started'), findsOneWidget);
    expect(harness.services.settings.value.welcomeSeen, isFalse);

    await tester.tap(find.text('Get started'));
    await settleIo(
      tester,
      until: () => harness.services.settings.value.welcomeSeen,
    );
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(GalleryScreen), findsOneWidget);
    expect(harness.services.settings.value.welcomeSeen, isTrue);
  });

  testWidgets('a returning user goes straight to the gallery', (tester) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    await pumpApp(tester, harness);

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(GalleryScreen), findsOneWidget);
  });

  testWidgets('the welcome screen still opens when settings are read-only', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester, readOnly: true);
    expect(harness.services.settings.isReadOnly, isTrue);
    await pumpApp(tester, harness);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await settleIo(tester);
    await tester.pumpAndSettle();
    expect(find.byType(GalleryScreen), findsOneWidget);
  });

  testWidgets('the saved theme and language reach the app', (tester) async {
    usePhone(tester);
    final harness = await openHarness(
      tester,
      settings: (s) =>
          s.copyWith(theme: AppTheme.dark, language: AppLanguage.es),
    );
    await pumpApp(tester, harness);
    expect(find.text('Sorpréndeme'), findsOneWidget);
    final context = tester.element(find.byType(GalleryScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
  });

  testWidgets('a failed start offers to try again', (tester) async {
    var retries = 0;
    await tester.pumpWidget(StartupApp(failed: true, onRetry: () => retries++));
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('the start screen without a failure has no button', (
    tester,
  ) async {
    await tester.pumpWidget(const StartupApp());
    expect(find.text('Try again'), findsNothing);
    await tester.pumpWidget(const StartupApp(failed: true));
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('the real start recovers after a failure and a single retry', (
    tester,
  ) async {
    usePhone(tester);
    final harness = await openHarness(tester);
    var calls = 0;
    final second = Completer<AppServices>();
    await tester.pumpWidget(
      PasteliaBootstrap(
        load: () {
          calls++;
          if (calls == 1) return Future.error(StateError('stores are busy'));
          return second.future;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    // No assertion from the callback, and no second button while it loads.
    expect(tester.takeException(), isNull);
    expect(calls, 2);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Something went wrong. Try again.'), findsNothing);

    second.complete(harness.services);
    await tester.pumpAndSettle();
    expect(find.byType(PasteliaApp), findsOneWidget);
    expect(find.byType(GalleryScreen), findsOneWidget);
    expect(calls, 2);
  });
}
