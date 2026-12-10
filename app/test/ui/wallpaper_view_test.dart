import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/render/style_renderer.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

typedef _Load = Future<StyleRenderer> Function(String id, {int? engineVersion});

void main() {
  late StyleRenderer renderer;
  setUp(() => debugUnbuiltStyles = {'papel'});
  tearDown(() => debugUnbuiltStyles = {});

  Future<void> show(
    WidgetTester tester,
    Recipe recipe,
    _Load load, {
    Locale locale = const Locale('en'),
    bool disableAnimations = false,
  }) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppL10n.localizationsDelegates,
      supportedLocales: AppL10n.supportedLocales,
      locale: locale,
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: WallpaperView(recipe: recipe, loadRenderer: load),
    ),
  );

  // The canvas of the wallpaper, not the icons of the notices.
  final paint = find.descendant(
    of: find.byType(WallpaperView),
    matching: find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_WallpaperPainter',
    ),
  );

  Future<void> load(WidgetTester tester) async {
    renderer = (await tester.runAsync(() => StyleRenderer.load('malla')))!;
  }

  testWidgets('a style is loaded once, whatever the seed or the sliders', (
    tester,
  ) async {
    await load(tester);
    final loads = <(String, int?)>[];
    Future<StyleRenderer> loader(String id, {int? engineVersion}) async {
      loads.add((id, engineVersion));
      return renderer;
    }

    await show(tester, Recipe(seed: 1), loader, disableAnimations: true);
    await tester.pumpAndSettle();
    expect(paint, findsOneWidget);
    await show(
      tester,
      Recipe(seed: 2, softness: 0.4, grain: 0.3),
      loader,
      disableAnimations: true,
    );
    await tester.pumpAndSettle();
    expect(loads, [('malla', 1)]);
    expect(paint, findsOneWidget);
  });

  testWidgets('a load that arrives late cannot paint over a newer style', (
    tester,
  ) async {
    await load(tester);
    final slow = Completer<StyleRenderer>();
    Future<StyleRenderer> loader(String id, {int? engineVersion}) =>
        slow.future;

    await show(tester, Recipe(seed: 1), loader);
    // A style that is not built yet replaces it while the load is pending.
    await show(tester, Recipe.fromCode('rc1-00000001-d'), loader);
    slow.complete(renderer);
    await tester.pumpAndSettle();
    expect(paint, findsNothing);
    expect(find.text('This style is coming soon.'), findsOneWidget);
  });

  testWidgets('a style that is not built yet says so, in both languages', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final pending = Recipe.fromCode('rc1-00000001-d');
    Future<StyleRenderer> loader(String id, {int? engineVersion}) =>
        throw StateError('never asked for');
    await show(tester, pending, loader);
    expect(paint, findsNothing);
    expect(find.text('This style is coming soon.'), findsOneWidget);
    // Only the canvas is hidden from screen readers, not this notice.
    expect(find.bySemanticsLabel('This style is coming soon.'), findsOneWidget);
    await show(tester, pending, loader, locale: const Locale('es'));
    await tester.pumpAndSettle();
    expect(find.text('Este estilo estará disponible pronto.'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a failed load says so and can be retried', (tester) async {
    await load(tester);
    var attempts = 0;
    Future<StyleRenderer> loader(String id, {int? engineVersion}) async {
      attempts++;
      if (attempts == 1) throw StateError('no shader');
      return renderer;
    }

    await show(tester, Recipe(seed: 1), loader);
    await tester.pumpAndSettle();
    expect(find.text("This wallpaper couldn't be drawn."), findsOneWidget);
    expect(paint, findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text("This wallpaper couldn't be drawn."), findsNothing);
    expect(paint, findsOneWidget);
  });

  testWidgets('another wallpaper fades in over 140 ms', (tester) async {
    await load(tester);
    Future<StyleRenderer> loader(String id, {int? engineVersion}) async =>
        renderer;
    await show(tester, Recipe(seed: 1), loader);
    await tester.pumpAndSettle();
    await show(tester, Recipe(seed: 2), loader);
    await tester.pump();
    expect(find.byType(FadeTransition), findsWidgets);
    expect(paint, findsNWidgets(2)); // The new one and the old, fading out.
    await tester.pump(const Duration(milliseconds: 150));
    expect(paint, findsOneWidget);
  });

  testWidgets('moving a slider does not fade', (tester) async {
    await load(tester);
    Future<StyleRenderer> loader(String id, {int? engineVersion}) async =>
        renderer;
    await show(tester, Recipe(seed: 1), loader);
    await tester.pumpAndSettle();
    await show(tester, Recipe(seed: 1, softness: 0.5), loader);
    await tester.pump();
    expect(paint, findsOneWidget);
  });

  testWidgets('no fade at all when the system asks for no animations', (
    tester,
  ) async {
    await load(tester);
    Future<StyleRenderer> loader(String id, {int? engineVersion}) async =>
        renderer;
    await show(tester, Recipe(seed: 1), loader, disableAnimations: true);
    await tester.pumpAndSettle();
    await show(tester, Recipe(seed: 2), loader, disableAnimations: true);
    await tester.pump();
    expect(paint, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WallpaperView),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
  });

  testWidgets('the notice can sit above a card', (tester) async {
    Future<StyleRenderer> loader(String id, {int? engineVersion}) =>
        throw StateError('never asked for');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppL10n.localizationsDelegates,
        supportedLocales: AppL10n.supportedLocales,
        theme: buildTheme(Brightness.light),
        home: WallpaperView(
          recipe: Recipe.fromCode('rc1-00000001-d'),
          noticeInsets: const EdgeInsets.only(bottom: 400),
          loadRenderer: loader,
        ),
      ),
    );
    final notice = tester.getCenter(find.text('This style is coming soon.'));
    final view = tester.getRect(find.byType(WallpaperView));
    expect(notice.dy, lessThan(view.center.dy - 50));
  });

  testWidgets('the old wallpaper stays until the new one can be drawn', (
    tester,
  ) async {
    await load(tester);
    final gate = Completer<StyleRenderer>();
    Future<StyleRenderer> loader(String id, {int? engineVersion}) =>
        gate.future;
    // The old one is a notice; the new one waits for its renderer.
    await show(tester, Recipe.fromCode('rc1-00000001-d'), loader);
    await show(tester, Recipe(seed: 2), loader);
    await tester.pump(const Duration(milliseconds: 400));
    // Still the notice, fully there: no blank frame, no placeholder only.
    expect(find.text('This style is coming soon.'), findsOneWidget);
    expect(paint, findsNothing);
    gate.complete(renderer);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(paint, findsOneWidget);
    expect(find.text('This style is coming soon.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('This style is coming soon.'), findsNothing);
    expect(paint, findsOneWidget);
  });

  testWidgets('quick changes from a drawn wallpaper never leave a blank one', (
    tester,
  ) async {
    await load(tester);
    final gate = Completer<StyleRenderer>();
    var calls = 0;
    Future<StyleRenderer> loader(String id, {int? engineVersion}) {
      calls++;
      return calls == 1 ? Future.value(renderer) : gate.future;
    }

    final notice = find.text('This style is coming soon.');
    Future<void> nothingBlank() async {
      expect(
        paint.evaluate().isNotEmpty || notice.evaluate().isNotEmpty,
        isTrue,
        reason: 'a frame with neither the drawing nor a notice',
      );
    }

    await show(tester, Recipe(seed: 1), loader);
    await tester.pumpAndSettle();
    expect(paint, findsOneWidget);
    // Drawn, then a style that is not built, then drawn again but still
    // loading: every frame on the way has something on it.
    await show(tester, Recipe.fromCode('rc1-00000001-d'), loader);
    await nothingBlank();
    await tester.pump(const Duration(milliseconds: 30));
    await nothingBlank();
    await show(tester, Recipe(seed: 2), loader);
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await nothingBlank();
    }
    // The new one is not drawable yet, so the old one is still fully there.
    expect(notice, findsOneWidget);
    gate.complete(renderer);
    await tester.pump();
    await tester.pump();
    await nothingBlank();
    // The new one is already painted under the old one, which fades 140 ms.
    expect(paint, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    expect(paint, findsOneWidget);
    expect(notice, findsNothing);
  });
}
