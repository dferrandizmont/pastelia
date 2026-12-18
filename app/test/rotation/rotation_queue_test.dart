import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/catalog/catalog.dart';
import 'package:pastelia/catalog/color_family.dart';
import 'package:pastelia/data/atomic_file.dart';
import 'package:pastelia/data/favorites_store.dart';
import 'package:pastelia/data/settings_store.dart';
import 'package:pastelia/engine/oklab.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/l10n/app_localizations_en.dart';
import 'package:pastelia/l10n/app_localizations_es.dart';
import 'package:pastelia/rotation/rotation_controller.dart';
import 'package:pastelia/rotation/rotation_queue.dart';
import 'package:pastelia/ui/rotation_summary.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory files;
  late Directory queue;
  late File manifest;
  late Catalog catalog;
  late List<(String, int, int)> rendered;
  late RotationQueue generator;

  Uint8List png(Recipe recipe, int width, int height) =>
      Uint8List.fromList(utf8.encode('${recipe.toCode()}:$width:$height'));

  Future<Uint8List> render(Recipe recipe, int width, int height) async {
    rendered.add((recipe.toCode(), width, height));
    return png(recipe, width, height);
  }

  Future<Map<String, Object?>> readManifest() async =>
      jsonDecode(await manifest.readAsString()) as Map<String, Object?>;
  Future<List<Map<String, Object?>>> entries() async =>
      ((await readManifest())['entries'] as List<Object?>)
          .cast<Map<String, Object?>>();
  List<String> codes(List<Map<String, Object?>> entries) =>
      entries.map((entry) => entry['recipe'] as String).toList();

  File? stagedManifest() {
    for (final staging in queue.listSync().whereType<Directory>()) {
      final file = File.fromUri(staging.uri.resolve('pending'));
      if (file.existsSync()) return file;
    }
    return null;
  }

  Future<void> rebuild(
    List<Recipe> favorites, {
    RotationSource source = RotationSource.favorites,
    String? style,
    ColorFamily? family,
    List<String> excluded = const [],
    int width = 1080,
    int count = defaultRotationCount,
    bool Function()? cancelled,
    Object? regeneration,
    bool Function()? retainInterruptedRenders,
    void Function(int done, int total)? onProgress,
  }) => generator.rebuild(
    source: source,
    favorites: favorites,
    style: style,
    family: family,
    excluded: excluded,
    width: width,
    height: 2400,
    count: count,
    cancelled: cancelled ?? () => false,
    regeneration: regeneration,
    retainInterruptedRenders: retainInterruptedRenders,
    onProgress: onProgress,
  );

  setUp(() async {
    files = await Directory.systemTemp.createTemp('rotation-');
    queue = Directory.fromUri(files.uri.resolve('rotation/queue/'));
    manifest = File.fromUri(queue.uri.resolve('manifest.json'));
    catalog = Catalog();
    rendered = [];
    generator = RotationQueue(files, catalog, render);
  });

  tearDown(() async => files.delete(recursive: true));

  final first = Recipe(
    seed: 22,
    style: 'seda',
    softness: .3,
    grain: .1,
    amount: .8,
    paletteOverride: Recipe(seed: 40).effectivePalette,
  );
  final second = Recipe(seed: 42, style: 'organico');
  final third = Recipe(seed: 54, style: 'capas');
  final legacy = Recipe(
    seed: 1,
    amount: 1,
    paletteOverride: [
      const OkLch(.8, 0, 0),
      for (var i = 0; i < 8; i++) OkLch(.8, .10, i.isEven ? 380 : -160),
    ],
  );

  test(
    'zero favorites generate a surprise queue with the saved filters',
    () async {
      await rebuild([], style: 'seda', family: ColorFamily.lilac);
      final actual = codes(await entries());
      expect(actual, [
        for (var i = 0; i < 14; i++)
          catalog
              .recipeAt(i, style: 'seda', family: ColorFamily.lilac)
              .toCode(),
      ]);
      expect((await readManifest())['nextCatalogIndex'], 14);
    },
  );

  test(
    'one favorite is followed by two versions with the same pigments',
    () async {
      final next = first.nextVersion(changePalette: false)!;
      await rebuild([first]);
      expect(codes(await entries()), [
        first.toCode(),
        next.toCode(),
        next.nextVersion(changePalette: false)!.toCode(),
      ]);
    },
  );

  test('two favorites keep their order and add one version', () async {
    await rebuild([second, first]);
    expect(codes(await entries()), [
      second.toCode(),
      first.toCode(),
      second.nextVersion(changePalette: false)!.toCode(),
    ]);
  });

  test('tries the other favorite when Mesh rejects another version', () async {
    expect(legacy.nextVersion(changePalette: false), isNull);
    await rebuild([legacy, first]);
    expect(codes(await entries()), [
      legacy.toCode(),
      first.toCode(),
      first.nextVersion(changePalette: false)!.toCode(),
    ]);
  });

  test(
    'keeps only the originals when no favorite admits another version',
    () async {
      final otherLegacy = legacy.copyWith(seed: 2);
      expect(otherLegacy.nextVersion(changePalette: false), isNull);
      await rebuild([legacy]);
      expect(codes(await entries()), [legacy.toCode()]);
      await rebuild([legacy, otherLegacy]);
      expect(codes(await entries()), [legacy.toCode(), otherLegacy.toCode()]);
      expect(rendered.map((call) => call.$1), [
        legacy.toCode(),
        otherLegacy.toCode(),
      ]);
    },
  );

  test('the summary matches the queue when variants run out', () async {
    final last = first.copyWith(variant: 0xFFFFFFFF);
    final penultimate = second.copyWith(variant: 0xFFFFFFFE);
    final lastVersion = penultimate.nextVersion(changePalette: false)!;
    expect(last.nextVersion(changePalette: false), isNull);
    expect(lastVersion.nextVersion(changePalette: false), isNull);

    for (final (favorites, recipes, origin) in [
      ([last], [last], RotationOrigin.favorites),
      ([last, lastVersion], [last, lastVersion], RotationOrigin.favorites),
      (
        [penultimate],
        [penultimate, lastVersion],
        RotationOrigin.favoritesPadded,
      ),
    ]) {
      final expectedCodes = recipes.map((recipe) => recipe.toCode()).toList();
      expect(
        favoriteRotationRecipes(favorites).map((recipe) => recipe.toCode()),
        expectedCodes,
      );
      await rebuild(favorites);
      expect(codes(await entries()), expectedCodes);
      expect(rotationSummary(AppSettings(), favorites), (
        count: expectedCodes.length,
        origin: origin,
      ));
    }
  });

  test('a queue with one background uses singular labels', () {
    final summary = rotationSummary(AppSettings(), [
      first.copyWith(variant: 0xFFFFFFFF),
    ]);
    final en = AppL10nEn();
    final es = AppL10nEs();
    expect(rotationCountText(en, summary), '1 background from your favorites');
    expect(rotationCountText(es, summary), '1 fondo de tus favoritos');
    expect(en.rotationRowDaily(summary.count), 'Every day · 1 background');
    expect(es.rotationRowDaily(summary.count), 'Cada día · 1 fondo');
    expect(
      en.rotationRowOnUnlock(summary.count),
      'Every unlock · 1 background',
    );
    expect(es.rotationRowOnUnlock(summary.count), 'Cada desbloqueo · 1 fondo');
  });

  test(
    'three or more favorites use their original recipes in list order',
    () async {
      await rebuild([third, second, first]);
      expect(codes(await entries()), [
        third.toCode(),
        second.toCode(),
        first.toCode(),
      ]);
    },
  );

  test('31 favorites are capped at the first 30', () async {
    final favorites = List.generate(31, (i) => Recipe(seed: i, style: 'seda'));
    await rebuild(favorites);
    expect(
      codes(await entries()),
      favorites.take(30).map((recipe) => recipe.toCode()),
    );
    expect(rendered, hasLength(30));
  });

  test(
    'surprise continues from the cursor after switching back from favorites',
    () async {
      await rebuild([first], source: RotationSource.surprise);
      final initial = codes(await entries());
      await rebuild([third, second, first]);
      generator = RotationQueue(files, catalog, render);
      await rebuild([first], source: RotationSource.surprise);
      final next = codes(await entries());
      expect(next, [
        for (var i = 14; i < 28; i++) catalog.recipeAt(i).toCode(),
      ]);
      expect(initial.toSet().intersection(next.toSet()), isEmpty);
      expect((await readManifest())['nextCatalogIndex'], 28);
    },
  );

  for (final (style, family, oldLength, newLength) in [
    (null, null, 12, 15),
    (null, ColorFamily.pink, 11, 14),
    ('seda', ColorFamily.pink, 1, 1),
  ]) {
    test(
      '1.3.0 Surprise keeps its PNGs and advances with ${style ?? family ?? 'all styles'}',
      () async {
        catalog = Catalog.fromFeaturedJson(
          await File('assets/featured.json').readAsString(),
        );
        generator = RotationQueue(files, catalog, render);
        const rounds = 10;
        const count = 5;
        final oldCursor = rounds * oldLength;
        final migratedCursor = (rounds - 1) * newLength + oldLength;
        Recipe recipeAt(int index) =>
            catalog.recipeAt(index, style: style, family: family);
        final alreadyPlayed = [
          for (var i = 0; i < oldCursor; i++)
            recipeAt(i ~/ oldLength * newLength + i % oldLength),
        ];
        await queue.create(recursive: true);
        final published = <Map<String, String>>[];
        for (final recipe in alreadyPlayed.skip(oldCursor - count)) {
          final code = recipe.toCode();
          final name = '${sha256.convert(utf8.encode('1080:2400:$code'))}.png';
          final bytes = png(recipe, 1080, 2400);
          await File.fromUri(queue.uri.resolve(name)).writeAsBytes(bytes);
          published.add({
            'file': name,
            'recipe': code,
            'sha256': sha256.convert(bytes).toString(),
          });
        }
        await manifest.writeAsString(
          jsonEncode({
            'width': 1080,
            'height': 2400,
            'nextCatalogIndex': oldCursor,
            'source': 'surprise',
            'selectedSource': 'surprise',
            'style': style,
            'family': family?.name,
            'queueRevision': 3,
            'entries': published,
          }),
        );

        Future<void> refill(int size, {Object? regeneration}) => rebuild(
          [],
          source: RotationSource.surprise,
          style: style,
          family: family,
          count: size,
          regeneration: regeneration,
        );

        await refill(count);
        expect(rendered, isEmpty);
        expect(await entries(), published);
        expect((await readManifest())['queueRevision'], 3);
        expect((await readManifest())['nextCatalogIndex'], migratedCursor);

        generator = RotationQueue(files, catalog, render);
        await refill(8);
        final added = [
          for (var i = 0; i < 3; i++) recipeAt(migratedCursor + i),
        ];
        if (style == null) {
          expect(added.map((recipe) => recipe.style), [
            'cantos',
            'prisma',
            'terrazo',
          ]);
        }
        final expanded = await entries();
        expect(expanded.take(count), published);
        expect(codes(expanded).skip(count), added.map((r) => r.toCode()));
        expect(rendered.map((call) => call.$1), added.map((r) => r.toCode()));
        expect((await readManifest())['nextCatalogIndex'], migratedCursor + 3);

        generator = RotationQueue(files, catalog, render);
        await refill(count, regeneration: Object());
        final next = codes(await entries());
        expect(next, [
          for (var i = 3; i < 3 + count; i++)
            recipeAt(migratedCursor + i).toCode(),
        ]);
        final seen = {
          ...alreadyPlayed.map((recipe) => recipe.toCode()),
          ...added.map((recipe) => recipe.toCode()),
        };
        expect(next.toSet().intersection(seen), isEmpty);
        expect((await readManifest())['nextCatalogIndex'], migratedCursor + 8);
      },
    );
  }

  for (final (source, hasFavorites, effectiveSource) in [
    (RotationSource.surprise, true, RotationSource.surprise),
    (RotationSource.favorites, false, RotationSource.surprise),
    (RotationSource.favorites, true, RotationSource.favorites),
  ]) {
    test(
      'resume keeps a full ${effectiveSource.name} queue '
      'with ${source.name} selected and ${hasFavorites ? 'a favorite' : 'no favorites'}',
      () async {
        final settings = await SettingsStore.open(files);
        final favorites = await FavoritesStore.open(files);
        addTearDown(settings.dispose);
        addTearDown(favorites.dispose);
        if (hasFavorites) await favorites.add(first);
        await settings.update(
          (value) => value.copyWith(
            rotationMode: RotationMode.onUnlock,
            rotationSource: source,
            rotationCount: 5,
            galleryPosition: (
              index: 0,
              style: 'seda',
              family: ColorFamily.lilac,
              code: null,
              excluded: '',
            ),
          ),
        );
        final controller = RotationController(
          catalog,
          settings,
          favorites,
          supportDirectory: () async => files,
          createQueue: (_, _) => generator,
        );
        addTearDown(controller.dispose);
        controller.setForeground(true);
        await controller.pending;
        final original = await readManifest();
        final count = effectiveSource == RotationSource.surprise ? 5 : 3;
        expect(original['source'], effectiveSource.name);
        expect(original['entries'], hasLength(count));
        expect(rendered, hasLength(count));

        controller.setForeground(false);
        final frame = File.fromUri(queue.uri.resolve('../frame.json'));
        final current = (await entries())[1];
        final frameState = jsonEncode({
          'slot': 0,
          'position': 1,
          'file': current['file'],
          'recipe': current['recipe'],
          'queueRevision': original['queueRevision'],
        });
        await frame.writeAsString(frameState);
        rendered.clear();
        final progress = <RotationProgress>[];
        controller.progress.addListener(
          () => progress.add(controller.progress.value),
        );

        controller.setForeground(true);
        await controller.pending;

        expect(rendered, isEmpty);
        expect(progress, isEmpty);
        expect(await readManifest(), original);
        expect(await frame.readAsString(), frameState);
      },
    );
  }

  test(
    'selecting Surprise replaces the fallback batch with no favorites',
    () async {
      await rebuild([], count: 5);
      final fallback = await readManifest();
      expect(fallback['source'], RotationSource.surprise.name);
      expect(fallback['nextCatalogIndex'], 5);
      rendered.clear();

      generator = RotationQueue(files, catalog, render);
      await rebuild([], source: RotationSource.surprise, count: 5);

      final expected = [
        for (var i = 5; i < 10; i++) catalog.recipeAt(i).toCode(),
      ];
      expect(codes(await entries()), expected);
      expect(rendered.map((call) => call.$1), expected);
      expect((await readManifest())['nextCatalogIndex'], 10);
    },
  );

  test(
    'count changes render only extra PNGs and trim without rendering',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
      );
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      final progress = <RotationProgress>[];
      controller.progress.addListener(
        () => progress.add(controller.progress.value),
      );

      controller.setForeground(true);
      await controller.pending;
      final initial = await entries();
      expect(initial, hasLength(5));
      expect(progress, [
        for (var i = 0; i <= 5; i++) (done: i, total: 5, isGenerating: true),
        (done: 5, total: 5, isGenerating: false),
      ]);

      rendered.clear();
      progress.clear();
      await settings.update((value) => value.copyWith(rotationCount: 50));
      await controller.pending;
      final expanded = await entries();
      expect(expanded, hasLength(50));
      expect(rotationSummary(settings.value, []).count, 50);
      expect(
        rotationSummary(
          settings.value.copyWith(rotationSource: RotationSource.favorites),
          [],
        ).count,
        50,
      );
      expect(expanded.take(5), initial);
      expect(rendered.map((call) => call.$1), codes(expanded).skip(5));
      expect((await readManifest())['nextCatalogIndex'], 50);
      expect(progress, [
        for (var i = 5; i <= 50; i++) (done: i, total: 50, isGenerating: true),
        (done: 50, total: 50, isGenerating: false),
      ]);

      rendered.clear();
      progress.clear();
      await settings.update((value) => value.copyWith(rotationCount: 6));
      await controller.pending;
      expect(await entries(), expanded.take(6));
      expect(await queue.list().length, 7);
      expect((await readManifest())['nextCatalogIndex'], 50);
      expect(rendered, isEmpty);
      expect(progress, isEmpty);

      await settings.update((value) => value.copyWith(rotationCount: 7));
      await controller.pending;
      expect(codes(await entries()), [
        ...codes(expanded).take(6),
        catalog.recipeAt(50).toCode(),
      ]);
      expect(rendered, hasLength(1));
    },
  );

  test('clearing a legacy Surprise filter refreshes the batch once', () async {
    await rebuild([], source: RotationSource.surprise, style: 'seda');
    final oldCodes = codes(await entries()).toSet();
    final legacy = await readManifest()
      ..remove('selectedSource')
      ..remove('style')
      ..remove('family');
    await manifest.writeAsString(jsonEncode(legacy));
    rendered.clear();

    await rebuild([], source: RotationSource.surprise);

    final refreshed = await readManifest();
    final newCodes = codes(await entries());
    expect(newCodes, hasLength(defaultRotationCount));
    expect(newCodes.toSet().intersection(oldCodes), isEmpty);
    expect(rendered.map((call) => call.$1), newCodes);
    expect(
      refreshed['nextCatalogIndex'],
      greaterThan(legacy['nextCatalogIndex'] as int),
    );

    rendered.clear();
    await rebuild([], source: RotationSource.surprise);
    expect(rendered, isEmpty);
    expect(await readManifest(), refreshed);
  });

  test(
    'changing source and count keeps the old queue through a pause',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      for (final recipe in [first, second, third]) {
        await favorites.add(recipe);
      }
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationCount: 5,
        ),
      );
      final blocked = Completer<void>();
      final resume = Completer<void>();
      final firstSurprise = catalog.recipeAt(0).toCode();
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (!blocked.isCompleted && recipe.toCode() == firstSurprise) {
                blocked.complete();
                await resume.future;
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final original = await readManifest();
      expect(original['source'], RotationSource.favorites.name);
      expect(original['entries'], hasLength(3));

      await settings.update(
        (value) => value.copyWith(
          rotationSource: RotationSource.surprise,
          rotationCount: 8,
        ),
      );
      final attempt = controller.pending;
      try {
        await Future.any([
          blocked.future,
          attempt.then((_) => throw StateError('Resize did not render')),
        ]);
        expect(await readManifest(), original);
        expect(controller.firstQueuePublished.value, isTrue);
        controller.setForeground(false);
      } finally {
        resume.complete();
        await attempt;
      }
      expect(await readManifest(), original);
      expect(await queue.list().length, 4);

      controller.setForeground(true);
      await controller.pending;
      expect((await readManifest())['source'], RotationSource.surprise.name);
      expect(await entries(), hasLength(8));
      expect(controller.firstQueuePublished.value, isTrue);
    },
  );

  test(
    'a count change while drawing keeps the drawn PNGs and counts the set',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationSource: RotationSource.surprise,
          rotationCount: 15,
        ),
      );
      final blocked = Completer<void>();
      final resume = Completer<void>();
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (files, catalog) => RotationQueue(
          files,
          catalog,
          (recipe, width, height) async {
            if (!blocked.isCompleted &&
                recipe.toCode() == catalog.recipeAt(4).toCode()) {
              blocked.complete();
              await resume.future;
            }
            return render(recipe, width, height);
          },
        ),
      );
      addTearDown(controller.dispose);
      final progress = <RotationProgress>[];
      controller.progress.addListener(
        () => progress.add(controller.progress.value),
      );

      controller.setForeground(true);
      await blocked.future;
      expect(controller.progress.value, (
        done: 4,
        total: 15,
        isGenerating: true,
      ));
      await settings.update((value) => value.copyWith(rotationCount: 20));
      resume.complete();
      await controller.pending;

      final expected = [
        for (var i = 0; i < 20; i++) catalog.recipeAt(i).toCode(),
      ];
      expect(codes(await entries()), expected);
      // Each background is drawn once: the four finished before the change
      // are reused, and the one in flight is the only extra draw.
      final drawn = rendered.map((call) => call.$1).toList();
      expect(drawn.toSet(), expected.toSet());
      expect(drawn.length, lessThanOrEqualTo(21));
      expect(
        progress.where((value) => value.isGenerating).last,
        (done: 20, total: 20, isGenerating: true),
      );
      expect(
        progress.firstWhere((value) => value.total == 20).done,
        greaterThanOrEqualTo(4),
      );
      expect(controller.progress.value.isGenerating, isFalse);
    },
  );

  test(
    'regenerate keeps the live queue and resumes interrupted progress',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
      );
      final blocked = Completer<void>();
      final resume = Completer<void>();
      final publications = <List<Object?>>[];
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (files, catalog) => RotationQueue(
          files,
          catalog,
          (recipe, width, height) async {
            if (!blocked.isCompleted &&
                recipe.toCode() == catalog.recipeAt(7).toCode()) {
              blocked.complete();
              await resume.future;
            }
            return render(recipe, width, height);
          },
          writeManifest: (destination, bytes, {required canPublish}) async {
            final next = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
            publications.add(next['entries'] as List<Object?>);
            return writeAtomically(destination, bytes, canPublish: canPublish);
          },
        ),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final original = await manifest.readAsString();
      final originalEntries = await entries();
      final progress = <RotationProgress>[];
      controller.progress.addListener(
        () => progress.add(controller.progress.value),
      );

      rendered.clear();
      expect(controller.regenerateKind, RegenerateKind.newBatch);
      final attempt = controller.regenerate();
      try {
        await Future.any([
          blocked.future,
          attempt.then((_) => throw StateError('Regeneration did not render')),
        ]);
        expect(await manifest.readAsString(), original);
        expect(controller.firstQueuePublished.value, isTrue);
        controller.setForeground(false);
      } finally {
        resume.complete();
        await attempt;
      }
      expect(controller.progress.value, (
        done: 2,
        total: 5,
        isGenerating: false,
      ));
      expect(await manifest.readAsString(), original);
      for (final entry in originalEntries) {
        expect(
          File.fromUri(queue.uri.resolve(entry['file'] as String)).existsSync(),
          isTrue,
        );
      }

      controller.setForeground(true);
      await controller.pending;
      expect(progress, [
        (done: 0, total: 5, isGenerating: true),
        (done: 1, total: 5, isGenerating: true),
        (done: 2, total: 5, isGenerating: true),
        (done: 2, total: 5, isGenerating: false),
        for (var i = 2; i <= 5; i++) (done: i, total: 5, isGenerating: true),
        (done: 5, total: 5, isGenerating: false),
      ]);
      expect(codes(await entries()), [
        for (var i = 5; i < 10; i++) catalog.recipeAt(i).toCode(),
      ]);
      expect((await readManifest())['nextCatalogIndex'], 10);
      expect(
        rendered.where((call) => call.$1 == catalog.recipeAt(5).toCode()),
        hasLength(1),
      );
      expect(
        rendered.where((call) => call.$1 == catalog.recipeAt(6).toCode()),
        hasLength(1),
      );
      expect(publications.map((batch) => batch.length), [5, 5]);
      for (final entry in originalEntries) {
        expect(
          File.fromUri(queue.uri.resolve(entry['file'] as String)).existsSync(),
          isFalse,
        );
      }
    },
  );

  test(
    'regenerating one favorite keeps its PNG and renews its two versions',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) =>
            value.copyWith(rotationMode: RotationMode.daily, rotationCount: 50),
      );
      await favorites.add(first);
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final original = await entries();

      rendered.clear();
      expect(controller.regenerateKind, RegenerateKind.renewVersions);
      await controller.regenerate();
      final regenerated = await entries();
      expect(regenerated, hasLength(3));
      expect(regenerated.first, original.first);
      expect(
        codes(regenerated)
            .skip(1)
            .toSet()
            .intersection(codes(original).toSet()),
        isEmpty,
      );
      expect(
        codes(regenerated)
            .skip(1)
            .map(Recipe.fromCode)
            .map((recipe) => recipe.seed),
        everyElement(isNot(first.seed)),
      );
      expect(rendered.map((call) => call.$1), codes(regenerated).skip(1));
      expect(await queue.list().length, 4);

      rendered.clear();
      controller.setForeground(false);
      controller.setForeground(true);
      await controller.pending;
      expect(await entries(), regenerated);
      expect(rendered, isEmpty);
      controller.setForeground(false);
      await favorites.remove(first);
      expect(await entries(), isEmpty);
      expect((await readManifest())['surpriseExclusions'], codes(regenerated));
      controller.setForeground(true);
      await controller.pending;
      expect(await entries(), hasLength(50));
    },
  );

  test(
    'two favorites renew one version and three make regeneration a no-op',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.daily),
      );
      var writes = 0;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (files, catalog) => RotationQueue(
          files,
          catalog,
          render,
          writeManifest: (destination, bytes, {required canPublish}) {
            writes++;
            return writeAtomically(destination, bytes, canPublish: canPublish);
          },
        ),
      );
      addTearDown(controller.dispose);
      expect(controller.regenerateKind, RegenerateKind.newBatch);
      await favorites.add(first);
      await favorites.add(second);
      controller.setForeground(true);
      await controller.pending;

      final originals = await entries();
      rendered.clear();
      expect(controller.regenerateKind, RegenerateKind.renewVersions);
      await controller.regenerate();
      final renewed = await entries();
      expect(renewed.take(2), originals.take(2));
      expect(renewed.last['recipe'], isNot(originals.last['recipe']));
      expect(rendered.map((call) => call.$1), [renewed.last['recipe']]);

      await favorites.add(third);
      await controller.pending;
      expect(controller.regenerateKind, RegenerateKind.nothingToRenew);
      expect(
        codes(await entries()),
        [first, second, third].map((r) => r.toCode()),
      );
      final original = await manifest.readAsString();
      final pending = controller.pending;
      final published = writes;
      rendered.clear();
      await controller.regenerate();
      expect(controller.pending, same(pending));
      expect(writes, published);
      expect(rendered, isEmpty);
      expect(await manifest.readAsString(), original);

      await settings.update(
        (value) => value.copyWith(rotationSource: RotationSource.surprise),
      );
      expect(controller.regenerateKind, RegenerateKind.newBatch);
      await controller.pending;
    },
  );

  test(
    'one or two favorites without variants make regeneration a no-op',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.daily),
      );
      var writes = 0;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => RotationQueue(
          files,
          catalog,
          render,
          writeManifest: (destination, bytes, {required canPublish}) {
            writes++;
            return writeAtomically(destination, bytes, canPublish: canPublish);
          },
        ),
      );
      addTearDown(controller.dispose);
      await favorites.add(legacy);
      expect(controller.regenerateKind, RegenerateKind.nothingToRenew);
      controller.setForeground(true);
      for (final recipe in [null, first.copyWith(variant: 0xFFFFFFFF)]) {
        if (recipe != null) await favorites.add(recipe);
        await controller.pending;
        expect(
          codes(await entries()),
          favorites.value.map((entry) => entry.code),
        );
        expect(controller.regenerateKind, RegenerateKind.nothingToRenew);
        final original = await manifest.readAsString();
        final pending = controller.pending;
        final published = writes;
        rendered.clear();
        await controller.regenerate();
        expect(controller.pending, same(pending));
        expect(writes, published);
        expect(rendered, isEmpty);
        expect(await manifest.readAsString(), original);
      }
    },
  );

  test(
    'disabling rotation removes its recent recipes and staged writes',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.daily),
      );
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final recent = Directory.fromUri(files.uri.resolve('rotation/recent/'));
      await File.fromUri(recent.uri.resolve('recipes.json'))
          .writeAsString('[]');
      await File.fromUri(recent.uri.resolve('recipes-1.pending'))
          .writeAsString('[]');

      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.never),
      );
      await controller.pending;
      expect(await recent.exists(), isFalse);

      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.onUnlock),
      );
      await controller.pending;
      expect(await recent.list().isEmpty, isTrue);
    },
  );

  test(
    'resized Favorites retain the filenames used by legacy saved frames',
    () async {
      await rebuild([first, second, third]);
      final original = await entries();
      final originalFiles = {
        for (final entry in original) entry['recipe']: entry['file'],
      };

      for (final width in [720, 1440]) {
        final order = [second, first, third];
        await rebuild(order, width: width);
        final refreshed = await entries();
        expect(codes(refreshed), order.map((recipe) => recipe.toCode()));
        for (final entry in refreshed) {
          expect(entry['legacyFile'], originalFiles[entry['recipe']]);
          expect(entry['file'], isNot(entry['legacyFile']));
          expect(
            File.fromUri(queue.uri.resolve(entry['legacyFile'] as String))
                .existsSync(),
            isFalse,
          );
        }
      }
      expect(await queue.list().length, 4);
    },
  );

  test(
    'resuming a changed render plan removes only obsolete staged PNGs',
    () async {
      await rebuild([first, second, third], width: 720);
      final original = await entries();
      final publishedFiles = {
        for (final entry in original) entry['file'] as String,
      };
      final added = Recipe(seed: 88, style: 'malla');
      final regeneration = Object();

      Future<Set<String>> interrupt(List<Recipe> recipes, int width) async {
        var cancelled = false;
        await rebuild(
          recipes,
          width: width,
          regeneration: regeneration,
          cancelled: () => cancelled,
          retainInterruptedRenders: () => true,
          onProgress: (done, _) {
            if (done == 2) cancelled = true;
          },
        );
        expect(await entries(), original);
        final pngs = (await queue.list().toList())
            .whereType<File>()
            .map((file) => file.uri.pathSegments.last)
            .where((name) => name.endsWith('.png'))
            .toSet();
        expect(pngs, containsAll(publishedFiles));
        final staged = pngs.difference(publishedFiles);
        expect(staged, hasLength(2));
        return staged;
      }

      final firstAttempt = await interrupt([first, second, third], 1080);
      rendered.clear();
      final secondAttempt = await interrupt([third, first, added], 1080);
      expect(secondAttempt.intersection(firstAttempt), hasLength(1));
      expect(rendered, [(third.toCode(), 1080, 2400)]);

      rendered.clear();
      final thirdAttempt = await interrupt([third, first, added], 1440);
      expect(thirdAttempt.intersection(secondAttempt), isEmpty);
      expect(rendered, [
        (third.toCode(), 1440, 2400),
        (first.toCode(), 1440, 2400),
      ]);
    },
  );

  test(
    'switching to Favorites during regeneration carries Surprise exclusions',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(first);
      final style = Catalog.styles[5];
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
          galleryPosition: (index: 0, style: style, family: null, code: null, excluded: ''),
        ),
      );
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final surprise = await entries();
      expect(surprise, hasLength(5));
      final outgoing = codes(surprise);
      expect(catalog.recipeAt(5).toCode(), outgoing.first);

      controller.setForeground(false);
      await controller.regenerate();
      await settings.update(
        (value) => value.copyWith(rotationSource: RotationSource.favorites),
      );
      await controller.pending;
      expect(await entries(), surprise);

      controller.setForeground(true);
      await controller.pending;
      expect((await readManifest())['source'], RotationSource.favorites.name);
      expect((await readManifest())['surpriseExclusions'], outgoing);
      expect(codes(await entries()).first, first.toCode());

      await settings.update(
        (value) => value.copyWith(
          rotationSource: RotationSource.surprise,
          galleryPosition: (index: 0, style: null, family: null, code: null, excluded: ''),
        ),
      );
      await controller.pending;
      final replacement = codes(await entries());
      expect(replacement, hasLength(5));
      expect(replacement.first, catalog.recipeAt(6).toCode());
      expect(replacement.toSet().intersection(outgoing.toSet()), isEmpty);
    },
  );

  test(
    'incremental refills reuse PNGs and delete files removed from the queue',
    () async {
      await rebuild([first, second, third]);
      final original = await entries();
      for (final entry in original) {
        final file = File.fromUri(queue.uri.resolve(entry['file'] as String));
        final recipe = Recipe.fromCode(entry['recipe'] as String);
        expect(await file.readAsBytes(), png(recipe, 1080, 2400));
        expect(
          entry['sha256'],
          sha256.convert(await file.readAsBytes()).toString(),
        );
      }

      final added = Recipe(seed: 88, style: 'malla');
      rendered.clear();
      generator = RotationQueue(files, catalog, render);
      await rebuild([third, first, added]);
      final updated = await entries();
      expect(updated.take(2), [original[2], original[0]]);
      expect(rendered, [(added.toCode(), 1080, 2400)]);
      final removed = File.fromUri(
        queue.uri.resolve(original[1]['file'] as String),
      );
      expect(await removed.exists(), isFalse);

      final missing = File.fromUri(
        queue.uri.resolve(updated[0]['file'] as String),
      );
      await missing.delete();
      rendered.clear();
      await rebuild([third, first, added]);
      expect(rendered, [(third.toCode(), 1080, 2400)]);

      rendered.clear();
      await rebuild([third, first, added], width: 1440);
      expect(rendered, [
        for (final recipe in [third, first, added])
          (recipe.toCode(), 1440, 2400),
      ]);
      expect((await readManifest())['width'], 1440);
      expect(await queue.list().length, 4);
      expect(await missing.exists(), isFalse);
    },
  );

  test(
    'cancelling a refill leaves the preceding manifest and PNGs intact',
    () async {
      await rebuild([first, second, third]);
      final original = await manifest.readAsString();
      final started = Completer<void>();
      final resume = Completer<void>();
      var calls = 0;
      generator = RotationQueue(files, catalog, (recipe, width, height) async {
        if (++calls == 2) {
          started.complete();
          await resume.future;
        }
        return render(recipe, width, height);
      });
      var cancel = false;
      final pending = rebuild(
        [],
        source: RotationSource.surprise,
        cancelled: () => cancel,
      );
      await started.future;
      expect(await manifest.readAsString(), original);
      cancel = true;
      resume.complete();
      await pending;
      expect(await manifest.readAsString(), original);
      expect(await queue.list().length, 4);
      for (final entry in await entries()) {
        expect(
          await File.fromUri(queue.uri.resolve(entry['file'] as String))
              .exists(),
          isTrue,
        );
      }
    },
  );

  test(
    'cancellation after the manifest flush leaves the live queue intact',
    () async {
      await rebuild([], source: RotationSource.surprise);
      final original = await manifest.readAsString();
      final originalFiles =
          (await queue.list().map((file) => file.path).toList()).toSet();
      var sawPreparedManifest = false;
      await rebuild(
        [],
        source: RotationSource.surprise,
        regeneration: Object(),
        cancelled: () {
          final pending = stagedManifest();
          if (pending == null) return false;
          final prepared =
              jsonDecode(pending.readAsStringSync()) as Map<String, Object?>;
          expect(prepared['nextCatalogIndex'], 28);
          sawPreparedManifest = true;
          return true;
        },
      );
      expect(sawPreparedManifest, isTrue);
      expect(await manifest.readAsString(), original);
      expect(
        (await queue.list().map((file) => file.path).toList()).toSet(),
        originalFiles,
      );
    },
  );

  test(
    'the controller reports readiness only after its first queue commits',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(first);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.daily),
      );

      final prepared = Completer<void>();
      final resume = Completer<void>();
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (files, catalog) => RotationQueue(
          files,
          catalog,
          render,
          writeManifest: (destination, bytes, {required canPublish}) =>
              writeAtomically(
                destination,
                bytes,
                canPublish: () async {
                  if (!prepared.isCompleted) prepared.complete();
                  await resume.future;
                  return canPublish();
                },
              ),
        ),
      );
      addTearDown(controller.dispose);
      final ready = controller.firstQueuePublished;
      final notifications = <bool>[];
      ready.addListener(() => notifications.add(ready.value));

      controller.setForeground(true);
      final firstAttempt = controller.pending;
      try {
        await Future.any([
          prepared.future,
          firstAttempt.then((_) => throw StateError('No staged manifest')),
        ]);
        expect(ready.value, isFalse);
        expect(await manifest.exists(), isFalse);
        controller.setForeground(false);
      } finally {
        resume.complete();
        await firstAttempt;
      }
      expect(ready.value, isFalse);
      expect(notifications, isEmpty);

      controller.setForeground(true);
      await controller.pending;
      expect(codes(await entries()).first, first.toCode());
      expect(ready.value, isTrue);
      expect(notifications, [true]);
    },
  );

  test('removing a favorite from Surprise replaces only that PNG', () async {
    final settings = await SettingsStore.open(files);
    final favorites = await FavoritesStore.open(files);
    addTearDown(settings.dispose);
    addTearDown(favorites.dispose);
    final removed = catalog.recipeAt(1);
    await favorites.add(removed);
    await settings.update(
      (value) => value.copyWith(
        rotationMode: RotationMode.onUnlock,
        rotationSource: RotationSource.surprise,
        rotationCount: 5,
      ),
    );
    final controller = RotationController(
      catalog,
      settings,
      favorites,
      supportDirectory: () async => files,
      createQueue: (_, _) => generator,
    );
    addTearDown(controller.dispose);
    controller.setForeground(true);
    await controller.pending;
    final original = await entries();
    expect(codes(original)[1], removed.toCode());

    controller.setForeground(false);
    rendered.clear();
    await favorites.remove(removed);
    final kept = [original.first, ...original.skip(2)];
    expect(await entries(), kept);

    controller.setForeground(true);
    await controller.pending;
    final refreshed = await entries();
    final replacement = catalog.recipeAt(5).toCode();
    expect(refreshed.take(4), kept);
    expect(codes(refreshed), [...codes(kept), replacement]);
    expect(rendered.map((call) => call.$1), [replacement]);
    expect((await readManifest())['nextCatalogIndex'], 6);
  });

  test(
    'a removed favorite stays excluded as a variant after rebuilding',
    () async {
      final removed = first.nextVersion(changePalette: false)!;
      final retained = removed.nextVersion(changePalette: false)!;
      final replacement = retained.nextVersion(changePalette: false)!;
      await rebuild([first, removed]);
      expect(
        codes(await entries()),
        [first, removed, retained].map((r) => r.toCode()),
      );

      await generator.prune(
        source: RotationSource.favorites,
        favorites: [first],
        removedCode: removed.toCode(),
        cancelled: () => false,
      );
      final pruned = await entries();
      expect(codes(pruned), [first, retained].map((r) => r.toCode()));
      expect((await readManifest())['queueRevision'], 1);

      generator = RotationQueue(files, catalog, render);
      rendered.clear();
      await rebuild([first]);
      final rebuilt = await entries();
      expect(rebuilt.take(2), pruned);
      expect(
        codes(rebuilt),
        [first, retained, replacement].map((r) => r.toCode()),
      );
      expect(rendered.map((call) => call.$1), [replacement.toCode()]);
      expect((await readManifest())['queueRevision'], 1);
    },
  );

  test(
    'the summary, the manifest and the action agree after a version was removed',
    () async {
      // A is the last but one variant, B its last one: saved together, and
      // B removed afterwards. The queue keeps only A and has nothing to add.
      final a = first.copyWith(variant: 0xFFFFFFFE);
      final b = a.nextVersion(changePalette: false)!;
      expect(b.variant, 0xFFFFFFFF);
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(a);
      await favorites.add(b);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.daily),
      );
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      expect(codes(await entries()), [a.toCode(), b.toCode()]);

      await favorites.removeByCode(b.toCode());
      await controller.pending;

      final remaining = favorites.value.map((favorite) => favorite.recipe);
      final published = await readManifest();
      final exclusions = controller.favoriteVariantExclusions.value;
      expect(exclusions, {b.toCode()});
      expect(published['favoriteVariantExclusions'], [b.toCode()]);
      expect(codes(await entries()), [a.toCode()]);
      expect(published['source'], 'favorites');

      // Without the exclusions the old count still shows two backgrounds.
      expect(rotationSummary(settings.value, remaining).count, 2);
      final summary = rotationSummary(
        settings.value,
        remaining,
        excludedVariants: exclusions,
      );
      expect(summary, (count: 1, origin: RotationOrigin.favorites));
      expect(summary.count, (await entries()).length);
      expect(
        controller.favoriteRecipesFor(remaining).map((r) => r.toCode()),
        codes(await entries()),
      );
      expect(controller.regenerateKind, RegenerateKind.nothingToRenew);
      expect(await controller.regenerate(), RegenerateResult.nothingToRenew);
    },
  );

  group('the exclusions of removed versions', () {
    Future<void> prune(List<Recipe> favorites, {String? removed}) =>
        generator.prune(
          source: RotationSource.favorites,
          favorites: favorites,
          removedCode: removed,
          cancelled: () => false,
        );

    Future<Object?> exclusions() async =>
        (await readManifest())['favoriteVariantExclusions'];

    test('keep the version that still follows a favorite that remains', () async {
      final removed = first.nextVersion(changePalette: false)!;
      await rebuild([first, removed]);
      await prune([first], removed: removed.toCode());
      expect(await exclusions(), [removed.toCode()]);
    });

    test('stay after the favorite they belonged to is removed', () async {
      final removed = first.nextVersion(changePalette: false)!;
      await rebuild([first, removed]);
      await prune([first], removed: removed.toCode());
      await prune([second]);
      expect(await exclusions(), [removed.toCode()]);
    });

    test('a removed refreshed version stays out after another favorite '
        'comes and goes', () async {
      await rebuild([first], regeneration: Object());
      final removed = codes(await entries())[2];
      await prune([first], removed: removed);
      // A second favorite needs only one version; removing it again must
      // not let the draw bring the removed one back.
      await prune([first, second]);
      await rebuild([first, second]);
      await prune([first], removed: second.toCode());
      await rebuild([first]);
      expect(codes(await entries()), isNot(contains(removed)));
      expect(await exclusions(), contains(removed));
    });

    test('keep only the most recent ones past the cap', () async {
      final many = [
        for (var i = 0; i < kMaxFavoriteVariantExclusions + 4; i++)
          first.nextVersion(changePalette: false)!
              .copyWith(seed: first.seed ^ (i + 1))
              .toCode(),
      ];
      await rebuild([first]);
      for (final code in many) {
        await prune([first], removed: code);
      }
      final kept = (await exclusions())! as List;
      expect(kept, hasLength(kMaxFavoriteVariantExclusions));
      expect(kept.last, many.last);
      expect(kept, isNot(contains(many.first)));
    });

    test('stay while three favorites make versions unnecessary', () async {
      // Back to two favorites later, the removed version must still be out.
      final removed = first.nextVersion(changePalette: false)!;
      await rebuild([first, second, third]);
      await prune([first, second, third], removed: removed.toCode());
      expect(await exclusions(), [removed.toCode()]);
      await prune([first, second]);
      expect(await exclusions(), [removed.toCode()]);
      expect(
        favoriteRotationRecipes(
          [first, second],
          excludedVariants: {removed.toCode()},
        ).map((recipe) => recipe.toCode()),
        isNot(contains(removed.toCode())),
      );
    });

    test('keep a removed version that a refresh would pick again', () async {
      // The refreshed versions come from a seeded draw: a removed one that
      // the draw reaches must stay out of it.
      final drawn = favoriteRotationRecipes([first]);
      final regenerated = <String>[];
      await rebuild([first], regeneration: Object());
      final favoriteGeneration =
          (await readManifest())['favoriteGeneration'] as int? ?? 0;
      expect(favoriteGeneration, greaterThan(0));
      regenerated.addAll(codes(await entries()));
      final removed = regenerated[1];
      expect(drawn.map((recipe) => recipe.toCode()), isNot(contains(removed)));
      await prune([first], removed: removed);
      expect(await exclusions(), [removed]);
    });
  });

  test(
    'the first favorite replaces Surprise only after its PNG is ready',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationCount: 5,
        ),
      );
      final rendering = Completer<void>();
      final finishRender = Completer<void>();
      final publications = <int>[];
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => RotationQueue(
          files,
          catalog,
          (recipe, width, height) async {
            if (recipe.toCode() == first.toCode()) {
              rendering.complete();
              await finishRender.future;
            }
            return render(recipe, width, height);
          },
          writeManifest: (destination, bytes, {required canPublish}) async {
            final next = jsonDecode(utf8.decode(bytes));
            final published = await writeAtomically(
              destination,
              bytes,
              canPublish: canPublish,
            );
            if (published) publications.add((next['entries'] as List).length);
            return published;
          },
        ),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final surprise = await readManifest();
      final readiness = <bool>[];
      final ready = controller.firstQueuePublished;
      ready.addListener(() => readiness.add(ready.value));

      controller.setForeground(false);
      await favorites.add(first);
      await controller.pending;
      expect(await readManifest(), surprise);
      expect(ready.value, isTrue);

      controller.setForeground(true);
      final attempt = controller.pending;
      try {
        await Future.any([
          rendering.future,
          attempt.then(
            (_) => throw StateError('First favorite did not render'),
          ),
        ]);
        expect(await readManifest(), surprise);
        controller.setForeground(false);
      } finally {
        finishRender.complete();
        await attempt;
      }
      final replacement = (await entries()).single;
      expect(replacement['recipe'], first.toCode());
      expect(
        await File.fromUri(queue.uri.resolve(replacement['file'] as String))
            .exists(),
        isTrue,
      );
      expect((await readManifest())['source'], RotationSource.favorites.name);
      expect(publications, [5, 1]);

      controller.setForeground(true);
      await controller.pending;
      expect(publications, [5, 1, 3]);
      expect((await entries()).first, replacement);
      expect(rendered.where((call) => call.$1 == first.toCode()), hasLength(1));
      expect(readiness, isEmpty);
    },
  );

  test(
    'Surprise stays published through a pause when two favorites arrive',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationCount: 5,
        ),
      );
      final firstRenderStarted = Completer<void>();
      final finishFirstRender = Completer<void>();
      final retryStarted = Completer<void>();
      final finishRetry = Completer<void>();
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (recipe.toCode() == first.toCode()) {
                if (!firstRenderStarted.isCompleted) {
                  firstRenderStarted.complete();
                  await finishFirstRender.future;
                } else if (!retryStarted.isCompleted) {
                  retryStarted.complete();
                  await finishRetry.future;
                }
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final surprise = await readManifest();
      final readiness = <bool>[];
      final ready = controller.firstQueuePublished;
      ready.addListener(() => readiness.add(ready.value));

      try {
        await favorites.add(first);
        await Future.any([
          firstRenderStarted.future,
          controller.pending.then(
            (_) => throw StateError('First favorite did not start rendering'),
          ),
        ]);
        await favorites.add(second);
        controller.setForeground(false);
        finishFirstRender.complete();
        await controller.pending;
        expect(await readManifest(), surprise);
        for (final entry in await entries()) {
          expect(
            await File.fromUri(queue.uri.resolve(entry['file'] as String))
                .exists(),
            isTrue,
          );
        }

        controller.setForeground(true);
        await Future.any([
          retryStarted.future,
          controller.pending.then(
            (_) => throw StateError('First favorite did not resume rendering'),
          ),
        ]);
        expect(await readManifest(), surprise);
        controller.setForeground(false);
        finishRetry.complete();
        await controller.pending;
        expect((await readManifest())['source'], RotationSource.favorites.name);
        expect(codes(await entries()), [first.toCode()]);

        controller.setForeground(true);
        await controller.pending;
        expect(codes(await entries()).take(2), [
          first.toCode(),
          second.toCode(),
        ]);
        expect(await entries(), hasLength(3));
        expect(readiness, isEmpty);
      } finally {
        if (!finishFirstRender.isCompleted) finishFirstRender.complete();
        if (!finishRetry.isCompleted) finishRetry.complete();
        await controller.pending;
      }
    },
  );

  test(
    'adding the first favorite interrupts the switch from Surprise',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
      );
      final switchingSource = Completer<void>();
      final finishSwitch = Completer<void>();
      final renderingFavorite = Completer<void>();
      final finishFavorite = Completer<void>();
      var changedSource = false;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (changedSource) {
                if (recipe.toCode() == first.toCode() &&
                    !renderingFavorite.isCompleted) {
                  renderingFavorite.complete();
                  await finishFavorite.future;
                } else if (!switchingSource.isCompleted) {
                  switchingSource.complete();
                  await finishSwitch.future;
                }
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final surprise = await readManifest();
      expect(surprise['selectedSource'], RotationSource.surprise.name);
      expect(surprise['entries'], hasLength(5));

      try {
        changedSource = true;
        await settings.update(
          (value) => value.copyWith(rotationSource: RotationSource.favorites),
        );
        await Future.any([
          switchingSource.future,
          controller.pending.then(
            (_) =>
                throw StateError('The source switch did not start rendering'),
          ),
        ]);
        await favorites.add(first);
        finishSwitch.complete();
        await Future.any([
          renderingFavorite.future,
          controller.pending.then(
            (_) =>
                throw StateError('The first favorite did not start rendering'),
          ),
        ]);
        expect(await readManifest(), surprise);
        expect(controller.firstQueuePublished.value, isTrue);
        controller.setForeground(false);
      } finally {
        if (!finishSwitch.isCompleted) finishSwitch.complete();
        finishFavorite.complete();
        await controller.pending;
      }

      expect(codes(await entries()), [first.toCode()]);
      expect((await readManifest())['source'], RotationSource.favorites.name);
    },
  );

  test(
    'a new favorite replaces a pending Surprise PNG through a pause',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(first);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.onUnlock),
      );
      final renderingSurprise = Completer<void>();
      final finishSurprise = Completer<void>();
      final renderingFavorite = Completer<void>();
      final finishFavorite = Completer<void>();
      final calls = <String>[];
      var replacingFavorite = false;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (replacingFavorite) {
                final code = recipe.toCode();
                calls.add(code);
                if (calls.length == 1) {
                  renderingSurprise.complete();
                  await finishSurprise.future;
                } else if (code == second.toCode() &&
                    !renderingFavorite.isCompleted) {
                  renderingFavorite.complete();
                  await finishFavorite.future;
                }
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final retired = codes(await entries());
      expect(retired.first, first.toCode());
      replacingFavorite = true;
      try {
        await favorites.remove(first);
        await Future.any([
          renderingSurprise.future,
          controller.pending.then(
            (_) => throw StateError('The first Surprise PNG did not render'),
          ),
        ]);
        final pruned = await readManifest();
        expect(pruned['entries'], isEmpty);
        expect(pruned['lastFavoriteRemoval'], isTrue);
        await favorites.add(second);
        finishSurprise.complete();
        await Future.any([
          renderingFavorite.future,
          controller.pending.then(
            (_) => throw StateError('The replacement favorite did not render'),
          ),
        ]);
        expect(await readManifest(), pruned);
        controller.setForeground(false);
      } finally {
        if (!finishSurprise.isCompleted) finishSurprise.complete();
        finishFavorite.complete();
        await controller.pending;
      }

      final replacement = (await entries()).single;
      expect(replacement['recipe'], second.toCode());
      expect(
        await File.fromUri(queue.uri.resolve(replacement['file'] as String))
            .exists(),
        isTrue,
      );
      final published = await readManifest();
      expect(published['lastFavoriteRemoval'], isTrue);
      expect(published['queueRevision'], 1);
      expect(published['surpriseExclusions'], unorderedEquals(retired));
      expect(calls, hasLength(2));
      expect(calls.first, isNot(isIn(retired)));
      expect(calls.last, second.toCode());
    },
  );

  test(
    'a new favorite replaces a pending Surprise PNG when the pause comes first',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(first);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.onUnlock),
      );
      final renderingSurprise = Completer<void>();
      final finishSurprise = Completer<void>();
      final renderingFavorite = Completer<void>();
      final finishFavorite = Completer<void>();
      final calls = <String>[];
      var replacingFavorite = false;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (replacingFavorite) {
                final code = recipe.toCode();
                calls.add(code);
                if (calls.length == 1) {
                  renderingSurprise.complete();
                  await finishSurprise.future;
                } else if (code == second.toCode() &&
                    !renderingFavorite.isCompleted) {
                  renderingFavorite.complete();
                  await finishFavorite.future;
                }
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final retired = codes(await entries());
      expect(retired.first, first.toCode());
      replacingFavorite = true;
      try {
        await favorites.remove(first);
        await Future.any([
          renderingSurprise.future,
          controller.pending.then(
            (_) => throw StateError('The first Surprise PNG did not render'),
          ),
        ]);
        final pruned = await readManifest();
        expect(pruned['entries'], isEmpty);
        expect(pruned['lastFavoriteRemoval'], isTrue);
        await favorites.add(second);
        // Home is pressed before the Surprise render ends.
        controller.setForeground(false);
        finishSurprise.complete();
        await Future.any([
          renderingFavorite.future,
          controller.pending.then(
            (_) => throw StateError('The replacement favorite did not render'),
          ),
        ]);
        expect(await readManifest(), pruned);
      } finally {
        if (!finishSurprise.isCompleted) finishSurprise.complete();
        finishFavorite.complete();
        await controller.pending;
      }

      final replacement = (await entries()).single;
      expect(replacement['recipe'], second.toCode());
      expect(
        await File.fromUri(queue.uri.resolve(replacement['file'] as String))
            .exists(),
        isTrue,
      );
      final published = await readManifest();
      expect(published['lastFavoriteRemoval'], isTrue);
      expect(published['queueRevision'], 1);
      expect(published['surpriseExclusions'], unorderedEquals(retired));
      expect(calls, hasLength(2));
      expect(calls.first, isNot(isIn(retired)));
      expect(calls.last, second.toCode());
    },
  );

  test('last favorite removal prunes before notification and publishes one Surprise PNG through a pause', () async {
    catalog = Catalog.fromFeaturedJson(
      await File('assets/featured.json').readAsString(),
    );
    final mesh = catalog.recipeAt(0);
    expect((mesh.style, mesh.seed), ('malla', 1));
    generator = RotationQueue(files, catalog, render);
    await rebuild([mesh]);
    final legacyManifest = await readManifest()
      ..remove('source')
      ..remove('queueRevision');
    await manifest.writeAsString(jsonEncode(legacyManifest));
    final originalCodes = codes(await entries());

    final settings = await SettingsStore.open(files);
    final favorites = await FavoritesStore.open(files);
    addTearDown(settings.dispose);
    addTearDown(favorites.dispose);
    await favorites.add(mesh);
    await settings.update(
      (value) => value.copyWith(rotationMode: RotationMode.onUnlock),
    );
    final pruning = Completer<void>();
    final resume = Completer<void>();
    final rendering = Completer<void>();
    final finishRender = Completer<void>();
    var renderCalls = 0;
    final controller = RotationController(
      catalog,
      settings,
      favorites,
      supportDirectory: () async => files,
      createQueue: (_, _) => RotationQueue(
        files,
        catalog,
        (recipe, width, height) async {
          if (++renderCalls == 1) {
            rendering.complete();
            await finishRender.future;
          }
          return render(recipe, width, height);
        },
        writeManifest: (destination, bytes, {required canPublish}) async {
          if (!pruning.isCompleted) {
            pruning.complete();
            await resume.future;
          }
          return writeAtomically(destination, bytes, canPublish: canPublish);
        },
      ),
    );
    var notified = false;
    Object? entriesAtNotification;
    void listener() {
      notified = true;
      entriesAtNotification = jsonDecode(
        manifest.readAsStringSync(),
      )['entries'];
    }

    favorites.addListener(listener);
    var disposed = false;
    addTearDown(() {
      if (!disposed) controller.dispose();
    });
    addTearDown(() => favorites.removeListener(listener));
    controller.setForeground(true);
    controller.setForeground(false);
    await controller.pending;
    rendered.clear();
    final removal = favorites.removeByCode(mesh.toCode());
    try {
      await Future.any([
        pruning.future,
        removal.then((_) => throw StateError('Removal did not await pruning')),
      ]);
      expect(notified, isFalse);
      expect(favorites.contains(mesh), isTrue);
      expect(codes(await entries()), originalCodes);
    } finally {
      resume.complete();
    }
    expect(await removal, isNotNull);
    final attempt = controller.pending;
    try {
      await Future.any([
        rendering.future,
        attempt.then(
          (_) => throw StateError('First Surprise PNG did not render'),
        ),
      ]);
      expect(notified, isTrue);
      expect(entriesAtNotification, isEmpty);
      expect(await entries(), isEmpty);
      expect((await readManifest())['lastFavoriteRemoval'], isTrue);
      expect((await readManifest())['queueRevision'], 1);
      expect((await readManifest())['surpriseExclusions'], originalCodes);
    } finally {
      finishRender.complete();
      await attempt;
    }
    final firstSurprise = (await entries()).single;
    expect(firstSurprise['recipe'], isNot(isIn(originalCodes)));
    expect(
      await File.fromUri(queue.uri.resolve(firstSurprise['file'] as String))
          .exists(),
      isTrue,
    );
    expect(rendered, hasLength(1));
    expect(renderCalls, 1, reason: 'No second render may start during a pause');
    favorites.removeListener(listener);
    disposed = true;
    controller.dispose();

    final reopened = RotationController(
      catalog,
      settings,
      favorites,
      supportDirectory: () async => files,
      createQueue: (_, _) => RotationQueue(files, catalog, render),
    );
    addTearDown(reopened.dispose);
    reopened.setForeground(true);
    await reopened.pending;
    expect(await entries(), hasLength(defaultRotationCount));
    expect((await entries()).first, firstSurprise);
    expect(rendered, hasLength(defaultRotationCount));
    expect((await readManifest())['queueRevision'], 1);
    expect((await readManifest()).containsKey('surpriseExclusions'), isFalse);
    expect(
      codes(await entries()).toSet().intersection(originalCodes.toSet()),
      isEmpty,
    );
  });

  for (final source in RotationSource.values) {
    test(
      'legacy daily Surprise keeps its entries and revision with ${source.name}',
      () async {
        await rebuild([], source: source);
        final oldEntries = await entries();
        final legacy = await readManifest()
          ..remove('source')
          ..remove('queueRevision');
        await manifest.writeAsString(jsonEncode(legacy));
        await generator.prune(
          source: source,
          favorites: [],
          cancelled: () => false,
        );
        expect(await readManifest(), legacy);

        rendered.clear();
        await rebuild([], source: source);
        final migrated = await readManifest();
        expect(migrated['source'], RotationSource.surprise.name);
        expect(migrated['queueRevision'], 0);
        expect(migrated['nextCatalogIndex'], legacy['nextCatalogIndex']);
        expect(await entries(), oldEntries);
        expect(rendered, isEmpty);
      },
    );
  }

  test(
    'adding and removing favorites prunes obsolete entries during a render',
    () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await favorites.add(first);
      await favorites.add(second);
      await settings.update(
        (value) => value.copyWith(rotationMode: RotationMode.onUnlock),
      );

      final rendering = Completer<void>();
      final resume = Completer<void>();
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (files, catalog) =>
            RotationQueue(files, catalog, (recipe, width, height) async {
              if (recipe.toCode() == third.toCode()) {
                rendering.complete();
                await resume.future;
              }
              return render(recipe, width, height);
            }),
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final initialCodes = codes(await entries());
      expect(initialCodes, hasLength(3));

      try {
        await favorites.add(third);
        await rendering.future;
        expect(codes(await entries()), [first.toCode(), second.toCode()]);
        await favorites.remove(first);
        controller.setForeground(false);
        final remaining = await entries();
        expect(codes(remaining), [second.toCode()]);
        final name = remaining.single['file'] as String;
        expect(await File.fromUri(queue.uri.resolve(name)).exists(), isTrue);
      } finally {
        resume.complete();
        await controller.pending;
      }
      expect(codes(await entries()), [second.toCode()]);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.never,
          rotationSource: RotationSource.surprise,
        ),
      );
      await controller.pending;
      expect(await entries(), isEmpty);
      expect(
        (await readManifest())['surpriseExclusions'],
        unorderedEquals(initialCodes),
      );
      expect(
        await File.fromUri(files.uri.resolve('rotation-mode')).readAsString(),
        RotationMode.never.name,
      );
    },
  );

  test(
    'the controller cancels a prepared refill before starting the next one',
    () async {
      await rebuild([], source: RotationSource.surprise);
      final original = await manifest.readAsString();
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => files.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      final prepared = Completer<String>();
      final resume = Completer<void>();
      var writes = 0;
      String? manifestAtNextStart;
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        createQueue: (files, catalog) => RotationQueue(
          files,
          catalog,
          (recipe, width, height) async {
            if (writes == 1) {
              manifestAtNextStart ??= await manifest.readAsString();
            }
            return render(recipe, width, height);
          },
          writeManifest: (destination, bytes, {required canPublish}) =>
              writeAtomically(
                destination,
                bytes,
                canPublish: ++writes == 1
                    ? () async {
                        prepared.complete(stagedManifest()!.readAsStringSync());
                        await resume.future;
                        return canPublish();
                      }
                    : canPublish,
              ),
        ),
      );
      addTearDown(controller.dispose);

      controller.setForeground(true);
      await controller.pending;
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.onUnlock,
          rotationSource: RotationSource.surprise,
          galleryPosition: (index: 0, style: 'seda', family: null, code: null, excluded: ''),
        ),
      );
      final firstRefill = controller.pending;
      try {
        final staged = await Future.any([
          prepared.future,
          firstRefill.then<String>(
            (_) => throw StateError('No staged manifest'),
          ),
        ]);
        expect(jsonDecode(staged)['nextCatalogIndex'], 28);
        expect(controller.firstQueuePublished.value, isTrue);
        await settings.update(
          (value) => value.copyWith(
            galleryPosition: (
              index: 0,
              style: 'capas',
              family: null,
              code: null,
              excluded: '',
            ),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(writes, 1);
        expect(await manifest.readAsString(), original);
      } finally {
        resume.complete();
        await controller.pending;
      }

      expect(writes, 2);
      expect(manifestAtNextStart, original);
      expect(codes(await entries()), [
        for (var i = 14; i < 28; i++)
          catalog.recipeAt(i, style: 'capas').toCode(),
      ]);
      expect((await readManifest())['nextCatalogIndex'], 28);
      expect(await queue.list().length, 15);
    },
  );
  group('styles I do not want to see', () {
    final skipped = (Catalog.styles.take(6).toList()..sort());
    List<String> stylesOf(List<Map<String, Object?>> list) => [
      for (final entry in list)
        Recipe.fromCode(entry['recipe']! as String).style,
    ];

    test('the Surprise queue has none of them and follows the new cycle', () async {
      await rebuild(
        [],
        source: RotationSource.surprise,
        excluded: skipped,
        count: 20,
      );
      final published = await entries();
      expect(published, hasLength(20));
      expect(stylesOf(published).toSet().intersection(skipped.toSet()), isEmpty);
      expect(codes(published), [
        for (var i = 0; i < 20; i++)
          catalog.recipeAt(i, excluded: skipped).toCode(),
      ]);
      final manifest = await readManifest();
      expect(manifest['excluded'], skipped);
      expect(manifest['nextCatalogIndex'], 20);
    });

    test('the same exclusions keep the queue, in any order', () async {
      await rebuild([], source: RotationSource.surprise, excluded: skipped);
      final original = await readManifest();
      rendered.clear();
      await rebuild(
        [],
        source: RotationSource.surprise,
        excluded: skipped.reversed.toList(),
      );
      expect(rendered, isEmpty);
      expect(await readManifest(), original);
    });

    test('changing them makes a new batch without them, once', () async {
      await rebuild([], source: RotationSource.surprise);
      final before = codes(await entries()).toSet();
      expect(
        stylesOf(await entries()).toSet().intersection(skipped.toSet()),
        isNotEmpty,
      );
      rendered.clear();

      await rebuild([], source: RotationSource.surprise, excluded: skipped);
      final after = await entries();
      expect(after, hasLength(defaultRotationCount));
      expect(stylesOf(after).toSet().intersection(skipped.toSet()), isEmpty);
      expect(codes(after).toSet().intersection(before), isEmpty);
      expect(rendered.map((call) => call.$1), codes(after));
      expect((await readManifest())['excluded'], skipped);

      // And back to all of them: a new batch, and the key is gone.
      rendered.clear();
      await rebuild([], source: RotationSource.surprise);
      expect(rendered, hasLength(defaultRotationCount));
      expect(await readManifest(), isNot(contains('excluded')));
      rendered.clear();
      await rebuild([], source: RotationSource.surprise);
      expect(rendered, isEmpty);
    });

    test('a queue from 1.3.0, without the key, is kept with none excluded', () async {
      await rebuild([], source: RotationSource.surprise);
      expect(await readManifest(), isNot(contains('excluded')));
      rendered.clear();
      await rebuild([], source: RotationSource.surprise);
      expect(rendered, isEmpty);
    });

    test('a fixed style takes no exclusions', () async {
      await rebuild([], source: RotationSource.surprise, style: 'seda');
      final original = await readManifest();
      rendered.clear();
      await rebuild([], source: RotationSource.surprise, style: 'seda');
      expect(rendered, isEmpty);
      expect(await readManifest(), original);
    });

    test('the controller rebuilds the queue when the exclusions change', () async {
      final settings = await SettingsStore.open(files);
      final favorites = await FavoritesStore.open(files);
      addTearDown(settings.dispose);
      addTearDown(favorites.dispose);
      await settings.update(
        (value) => value.copyWith(
          rotationMode: RotationMode.daily,
          rotationSource: RotationSource.surprise,
          rotationCount: 5,
        ),
      );
      final controller = RotationController(
        catalog,
        settings,
        favorites,
        supportDirectory: () async => files,
        createQueue: (_, _) => generator,
      );
      addTearDown(controller.dispose);
      controller.setForeground(true);
      await controller.pending;
      final original = codes(await entries());
      expect(original, hasLength(5));
      expect(
        stylesOf(await entries()).toSet().intersection(skipped.toSet()),
        isNotEmpty,
      );

      await settings.update((value) => value.copyWith(excludedStyles: skipped));
      await controller.pending;
      final after = await entries();
      expect(after, hasLength(5));
      expect(stylesOf(after).toSet().intersection(skipped.toSet()), isEmpty);
      expect(codes(after).toSet().intersection(original.toSet()), isEmpty);
      expect((await readManifest())['excluded'], skipped);

      // Choosing a style fixes the gallery: the exclusions stop applying.
      await settings.update(
        (value) => value.copyWith(
          galleryPosition: (
            index: 0,
            style: skipped.first,
            family: null,
            code: null,
            excluded: '',
          ),
        ),
      );
      await controller.pending;
      final fixed = await entries();
      expect(stylesOf(fixed).toSet(), {skipped.first});
      expect(await readManifest(), isNot(contains('excluded')));
    });
  });
}
