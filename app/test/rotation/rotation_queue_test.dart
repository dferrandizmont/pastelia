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
    int width = 1080,
    bool Function()? cancelled,
  }) => generator.rebuild(
    source: source,
    favorites: favorites,
    style: style,
    family: family,
    width: width,
    height: 2400,
    cancelled: cancelled ?? () => false,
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
    'surprise advances across reopenings and switches to favorites',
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

  test('last favorite removal publishes the prune before notifying and survives reopening', () async {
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
    final controller = RotationController(
      catalog,
      settings,
      favorites,
      supportDirectory: () async => files,
      createQueue: (_, _) => RotationQueue(
        files,
        catalog,
        render,
        writeManifest: (destination, bytes, {required canPublish}) async {
          pruning.complete();
          await resume.future;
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
      try {
        expect(await removal, isNotNull);
        await controller.pending;
      } finally {
        favorites.removeListener(listener);
        controller.dispose();
      }
    }

    expect(notified, isTrue);
    expect(entriesAtNotification, isEmpty);
    expect(await entries(), isEmpty);
    expect((await readManifest())['queueRevision'], 1);
    expect((await readManifest())['surpriseExclusions'], originalCodes);
    expect(rendered, isEmpty);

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
    expect(await entries(), hasLength(surpriseQueueSize));
    expect((await readManifest())['queueRevision'], 1);
    expect((await readManifest()).containsKey('surpriseExclusions'), isFalse);
    expect(
      codes(await entries()).toSet().intersection(originalCodes.toSet()),
      isEmpty,
    );

    reopened.setForeground(false);
    await favorites.add(mesh);
    await reopened.pending;
    expect(await entries(), isEmpty);
    expect((await readManifest())['source'], RotationSource.favorites.name);
  });

  for (final source in RotationSource.values) {
    test(
      'legacy daily Surprise keeps its frame revision with ${source.name}',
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

        await rebuild([], source: source);
        expect((await readManifest())['queueRevision'], 0);
        expect(
          codes(await entries()),
          isNot(contains(codes(oldEntries).first)),
        );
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
          galleryPosition: (index: 0, style: 'seda', family: null, code: null),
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
}
