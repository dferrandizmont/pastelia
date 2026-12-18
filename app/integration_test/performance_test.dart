import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show debugPrint, kProfileMode, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pastelia/app/app_scope.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/l10n/app_localizations.dart';
import 'package:pastelia/platform/wallpaper_applier.dart';
import 'package:pastelia/render/png_export.dart';
import 'package:pastelia/render/style_renderer.dart';
import 'package:pastelia/ui/labels.dart';
import 'package:pastelia/ui/screens/detail_screen.dart';
import 'package:pastelia/ui/theme/app_theme.dart';
import 'package:pastelia/ui/widgets/style_strip.dart';
import 'package:pastelia/ui/widgets/wallpaper_view.dart';

const _styleSwitchTargetMs = 150.0;
const _renderPngTargetMs = 1500.0;
const _exportWidth = 1080;
const _exportHeight = 2412;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  testWidgets(
    'rendimiento de cambio de estilo y exportacion PNG en los 15 estilos',
    timeout: const Timeout(Duration(minutes: 10)),
    (tester) async {
      final styles = Recipe.supportedStyles;
      expect(styles, hasLength(15));

      late AppServices services;
      await tester.runAsync(() async {
        services = await AppServices.load(
          wallpaperApplier: const _NoopWallpaperApplier(),
        );
      });
      addTearDown(services.dispose);

      // Abre el detalle con el primer estilo y espera a que precarguen los
      // programas de fragmento igual que al entrar desde la galeria.
      await tester.pumpWidget(
        _PerformanceHost(
          services: services,
          initialRecipe: Recipe(style: styles.first, seed: 42),
        ),
      );
      await tester.runAsync(() async {
        await Future.wait([for (final id in styles) StyleRenderer.load(id)]);
      });
      await tester.pumpAndSettle();

      final detailContext = tester.element(find.byType(DetailScreen));
      final l10n = AppL10n.of(detailContext);
      final switchOrder = [...styles.skip(1), styles.first];

      final firstSwitchByStyle = <String, Map<String, Object?>>{};
      final warmSwitchByStyle = <String, Map<String, Object?>>{};

      var currentIndex = 0;
      for (final targetStyle in switchOrder) {
        final targetIndex = styles.indexOf(targetStyle);
        firstSwitchByStyle[targetStyle] = await _measureStyleSwitch(
          tester,
          targetStyle: targetStyle,
          targetLabel: styleLabel(l10n, targetStyle),
          targetIndex: targetIndex,
          currentIndex: currentIndex,
        );
        currentIndex = targetIndex;
      }

      for (final targetStyle in switchOrder) {
        final targetIndex = styles.indexOf(targetStyle);
        warmSwitchByStyle[targetStyle] = await _measureStyleSwitch(
          tester,
          targetStyle: targetStyle,
          targetLabel: styleLabel(l10n, targetStyle),
          targetIndex: targetIndex,
          currentIndex: currentIndex,
        );
        currentIndex = targetIndex;
      }

      // Desmonta el detalle antes de medir la exportacion PNG fuera de pantalla.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      final renderPngResults = <Map<String, Object?>>[];
      await tester.runAsync(() async {
        for (final style in styles) {
          final first = await _measureRenderPng(
            Recipe(style: style, seed: 1),
            width: _exportWidth,
            height: _exportHeight,
          );
          final repeat = await _measureRenderPng(
            Recipe(style: style, seed: 2),
            width: _exportWidth,
            height: _exportHeight,
          );
          final firstMs = first['totalMs']! as double;
          final repeatMs = repeat['totalMs']! as double;
          final maxMs = firstMs > repeatMs ? firstMs : repeatMs;
          renderPngResults.add({
            'style': style,
            'first': first,
            'repeat': repeat,
            'maxMs': _roundMs(maxMs),
            'withinTarget': maxMs <= _renderPngTargetMs,
          });
        }
      });

      final styleSwitchResults = <Map<String, Object?>>[];
      var maxFirstSwitchMs = 0.0;
      var maxWarmSwitchMs = 0.0;
      final switchFailures = <String>[];
      for (final style in styles) {
        final first = firstSwitchByStyle[style]!;
        final warm = warmSwitchByStyle[style]!;
        final firstMs = first['firstFrameMs']! as double;
        final warmMs = warm['firstFrameMs']! as double;
        if (firstMs > maxFirstSwitchMs) maxFirstSwitchMs = firstMs;
        if (warmMs > maxWarmSwitchMs) maxWarmSwitchMs = warmMs;
        final maxMs = firstMs > warmMs ? firstMs : warmMs;
        final ok = maxMs <= _styleSwitchTargetMs;
        if (!ok) {
          switchFailures.add('$style (first=${firstMs}ms, warm=${warmMs}ms)');
        }
        styleSwitchResults.add({
          'style': style,
          'first': first,
          'warm': warm,
          'maxFirstFrameMs': _roundMs(maxMs),
          'withinTarget': ok,
        });
      }

      var maxRenderPngMs = 0.0;
      final renderFailures = <String>[];
      for (final entry in renderPngResults) {
        final maxMs = entry['maxMs']! as double;
        if (maxMs > maxRenderPngMs) maxRenderPngMs = maxMs;
        if (entry['withinTarget'] != true) {
          renderFailures.add('${entry['style']} (${maxMs}ms)');
        }
      }

      final report = <String, dynamic>{
        'mode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'platform': <String, Object>{
          'os': Platform.operatingSystem,
          'version': Platform.operatingSystemVersion,
        },
        'targets': <String, Object>{
          'styleSwitchMs': _styleSwitchTargetMs,
          'renderPngMs': _renderPngTargetMs,
          'exportWidth': _exportWidth,
          'exportHeight': _exportHeight,
        },
        'summary': <String, Object>{
          'styles': styles.length,
          'maxFirstSwitchMs': _roundMs(maxFirstSwitchMs),
          'maxWarmSwitchMs': _roundMs(maxWarmSwitchMs),
          'maxRenderPngMs': _roundMs(maxRenderPngMs),
          'styleSwitchesWithinTarget': switchFailures.isEmpty,
          'renderPngWithinTarget': renderFailures.isEmpty,
          'allWithinTarget': switchFailures.isEmpty && renderFailures.isEmpty,
        },
        'styleSwitch': styleSwitchResults,
        'renderPng': renderPngResults,
      };

      binding.reportData = <String, dynamic>{'performance': report};

      String? reportPath;
      await tester.runAsync(() async {
        reportPath = await _writeReportFile(report);
      });
      if (reportPath != null) {
        debugPrint('PERFORMANCE_REPORT=$reportPath');
      }
      debugPrint('PERFORMANCE_SUMMARY=${jsonEncode(report['summary'])}');

      expect(
        switchFailures,
        isEmpty,
        reason:
            'Cambio de estilo por encima de ${_styleSwitchTargetMs}ms: '
            '${switchFailures.join(', ')}',
      );
      expect(
        renderFailures,
        isEmpty,
        reason:
            'Render + PNG ${_exportWidth}x$_exportHeight por encima de '
            '${_renderPngTargetMs}ms: ${renderFailures.join(', ')}',
      );
    },
  );
}

Future<Finder> _bringStyleChipIntoView(
  WidgetTester tester,
  String targetLabel,
  int targetIndex,
  int currentIndex,
) async {
  final strip = find.byType(StyleStrip);
  final chip = find.descendant(of: strip, matching: find.text(targetLabel));
  final scrollable = find.descendant(
    of: strip,
    matching: find.byType(Scrollable),
  );
  final delta = targetIndex >= currentIndex ? 150.0 : -150.0;
  for (var attempt = 0; attempt < 25 && chip.evaluate().isEmpty; attempt++) {
    final state = tester.state<ScrollableState>(scrollable);
    final position = state.position;
    final next = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((next - position.pixels).abs() < 0.5) break;
    position.jumpTo(next);
    await tester.pump();
  }
  expect(
    chip,
    findsOneWidget,
    reason: 'No se encontro la ficha de estilo "$targetLabel" en StyleStrip',
  );
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  return chip;
}

Future<Map<String, Object?>> _measureStyleSwitch(
  WidgetTester tester, {
  required String targetStyle,
  required String targetLabel,
  required int targetIndex,
  required int currentIndex,
}) async {
  final chip = await _bringStyleChipIntoView(
    tester,
    targetLabel,
    targetIndex,
    currentIndex,
  );
  final timings = <ui.FrameTiming>[];
  void onTimings(List<ui.FrameTiming> batch) {
    timings.addAll(batch);
  }

  final binding = tester.binding;
  binding.addTimingsCallback(onTimings);

  final tapWallUs = DateTime.now().microsecondsSinceEpoch;
  var visible = false;
  var fadeFinished = false;
  int? firstFrameNumber;
  int? targetFrameNumber;
  int? lastFrameNumber;
  try {
    await tester.tap(chip);
    final wallpaperView = find.byType(WallpaperView);
    final currentCanvas = find.descendant(
      of: find.descendant(
        of: wallpaperView,
        matching: find.byKey(const ValueKey('current')),
      ),
      matching: find.byType(CustomPaint),
    );
    final outgoing = find.descendant(
      of: wallpaperView,
      matching: find.byKey(const ValueKey('outgoing')),
    );
    for (var frame = 0; frame < 120; frame++) {
      int? frameNumber;
      // Flutter updates frameData after the begin-frame callbacks run.
      // Read it after paint, on the very frame inspected below.
      binding.addPostFrameCallback((_) {
        frameNumber = binding.platformDispatcher.frameData.frameNumber;
      });
      await tester.pump();
      expect(frameNumber, isNotNull, reason: 'No se produjo el fotograma');
      firstFrameNumber ??= frameNumber;
      lastFrameNumber = frameNumber;
      final shownStyle = tester
          .widget<WallpaperView>(wallpaperView)
          .recipe
          .style;
      if (!visible &&
          shownStyle == targetStyle &&
          currentCanvas.evaluate().isNotEmpty &&
          _isNewStyleVisible(tester, wallpaperView)) {
        visible = true;
        targetFrameNumber = frameNumber;
      }
      if (visible && outgoing.evaluate().isEmpty) {
        fadeFinished = true;
        break;
      }
    }

    bool hasTiming(int? number) =>
        number != null && timings.any((timing) => timing.frameNumber == number);
    if (fadeFinished) {
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while ((!hasTiming(targetFrameNumber) || !hasTiming(lastFrameNumber)) &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
    }
  } finally {
    binding.removeTimingsCallback(onTimings);
  }

  expect(
    visible,
    isTrue,
    reason: 'WallpaperView no llego a hacer visible el estilo "$targetStyle"',
  );
  expect(
    fadeFinished,
    isTrue,
    reason: 'No termino el fundido de "$targetStyle"',
  );
  expect(
    timings.any((timing) => timing.frameNumber == targetFrameNumber),
    isTrue,
    reason:
        'No se recibio FrameTiming para el primer fotograma visible de '
        '"$targetStyle" (n.º $targetFrameNumber)',
  );

  expect(
    timings.any((timing) => timing.frameNumber == lastFrameNumber),
    isTrue,
    reason:
        'No se recibio FrameTiming para el ultimo fotograma del fundido de '
        '"$targetStyle" (n.º $lastFrameNumber)',
  );
  final targetTiming = timings.firstWhere(
    (timing) => timing.frameNumber == targetFrameNumber,
  );
  final firstFrameMs = _roundMs(
    (targetTiming.timestampInMicroseconds(ui.FramePhase.rasterFinishWallTime) -
            tapWallUs) /
        1000,
  );

  final switchTimings = [
    for (final timing in timings)
      if (timing.frameNumber >= firstFrameNumber! &&
          timing.frameNumber <= lastFrameNumber!)
        timing,
  ];
  double? maxBuildMs;
  double? maxRasterMs;
  double? maxTotalSpanMs;
  for (final timing in switchTimings) {
    final build = timing.buildDuration.inMicroseconds / 1000;
    final raster = timing.rasterDuration.inMicroseconds / 1000;
    final total = timing.totalSpan.inMicroseconds / 1000;
    if (maxBuildMs == null || build > maxBuildMs) maxBuildMs = build;
    if (maxRasterMs == null || raster > maxRasterMs) maxRasterMs = raster;
    if (maxTotalSpanMs == null || total > maxTotalSpanMs) {
      maxTotalSpanMs = total;
    }
  }
  return {
    'firstFrameMs': firstFrameMs,
    'firstFrameBuildMs': _roundMs(
      targetTiming.buildDuration.inMicroseconds / 1000,
    ),
    'firstFrameRasterMs': _roundMs(
      targetTiming.rasterDuration.inMicroseconds / 1000,
    ),
    'firstFrameNumber': targetTiming.frameNumber,
    'maxBuildMs': maxBuildMs == null ? null : _roundMs(maxBuildMs),
    'maxRasterMs': maxRasterMs == null ? null : _roundMs(maxRasterMs),
    'maxTotalSpanMs': maxTotalSpanMs == null ? null : _roundMs(maxTotalSpanMs),
    'frameCount': switchTimings.length,
    'withinTarget': firstFrameMs <= _styleSwitchTargetMs,
  };
}

bool _isNewStyleVisible(WidgetTester tester, Finder wallpaperView) {
  final outgoingLayer = find.descendant(
    of: wallpaperView,
    matching: find.byKey(const ValueKey('outgoing')),
  );
  if (outgoingLayer.evaluate().isEmpty) return true;
  final outgoingFade = find.ancestor(
    of: outgoingLayer,
    matching: find.byType(FadeTransition),
  );
  if (outgoingFade.evaluate().isEmpty) return false;
  final opacity = tester
      .widget<FadeTransition>(outgoingFade.first)
      .opacity
      .value;
  // The outgoing layer still completely hides the new style at alpha 255.
  return (opacity * 255).round() < 255;
}

Future<Map<String, Object?>> _measureRenderPng(
  Recipe recipe, {
  required int width,
  required int height,
}) async {
  final total = Stopwatch()..start();
  final renderer = await StyleRenderer.load(
    recipe.style,
    engineVersion: recipe.engineVersion,
  );
  final renderWatch = Stopwatch()..start();
  final image = await renderer.renderImage(recipe, width, height);
  renderWatch.stop();
  try {
    final encodeWatch = Stopwatch()..start();
    final png = await encodePng(image);
    encodeWatch.stop();
    total.stop();
    expect(png, isNotEmpty);
    return {
      'seed': recipe.seed,
      'code': recipe.toCode(),
      'renderMs': _roundMs(renderWatch.elapsedMicroseconds / 1000),
      'encodePngMs': _roundMs(encodeWatch.elapsedMicroseconds / 1000),
      'totalMs': _roundMs(total.elapsedMicroseconds / 1000),
      'pngBytes': png.length,
    };
  } finally {
    image.dispose();
  }
}

Future<String?> _writeReportFile(Map<String, dynamic> report) async {
  try {
    final documents = await getApplicationDocumentsDirectory();
    final directory = await Directory.fromUri(
      documents.uri.resolve('performance/'),
    ).create(recursive: true);
    final file = File.fromUri(directory.uri.resolve('performance.json'));
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      flush: true,
    );
    return file.path;
  } on Object {
    return null;
  }
}

double _roundMs(double value) => (value * 100).roundToDouble() / 100;

class _PerformanceHost extends StatelessWidget {
  const _PerformanceHost({required this.services, required this.initialRecipe});

  final AppServices services;
  final Recipe initialRecipe;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppL10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppL10n.supportedLocales,
      locale: const Locale('en'),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: DetailScreen(recipe: initialRecipe),
    ),
  );
}

final class _NoopWallpaperApplier implements WallpaperApplier {
  const _NoopWallpaperApplier();

  @override
  bool get supportsDirectApply => Platform.isAndroid;

  @override
  Future<WallpaperOutcome> apply(
    Recipe recipe, {
    WallpaperTarget target = WallpaperTarget.both,
    ui.FlutterView? view,
  }) async =>
      supportsDirectApply ? WallpaperOutcome.applied : WallpaperOutcome.saved;

  @override
  Future<void> save(Recipe recipe, {ui.FlutterView? view}) async {}
}
