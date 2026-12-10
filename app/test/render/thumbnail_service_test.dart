import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastelia/engine/recipe.dart';
import 'package:pastelia/render/malla_renderer.dart';
import 'package:pastelia/render/png_export.dart';
import 'package:pastelia/render/thumbnail_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  final first = Recipe(seed: 1);
  final second = Recipe(seed: 2);
  final third = Recipe(seed: 3);
  const small = ui.Size(2, 2);

  setUp(
    () async =>
        directory = await Directory.systemTemp.createTemp('thumbnails-'),
  );
  tearDown(() async => directory.delete(recursive: true));

  test('LRU promotes hits and disposes its handle on eviction', () async {
    final originals = <int, ui.Image>{};
    final service = ThumbnailService(
      maxMemoryBytes: 2 * 2 * 4 * 2,
      cacheDirectory: () async => directory,
      render: (recipe, width, height) async =>
          originals[recipe.seed] = await _image(width, height),
    );
    addTearDown(service.dispose);
    Future<ui.Image> load(Recipe recipe) async =>
        (await service.request(recipe, small, pixelRatio: 1).image)!;

    final one = await load(first);
    final two = await load(second);
    final hit = await load(first);
    expect(hit.isCloneOf(one), isTrue);
    hit.dispose();
    (await load(third)).dispose();
    expect(originals[1]!.debugDisposed, isFalse);
    expect(originals[2]!.debugDisposed, isTrue);
    expect(two.debugDisposed, isFalse);
    expect(two.width, 2);
    one.dispose();
    two.dispose();
    await service.flush();
    service.dispose();
    expect(originals[1]!.debugDisposed, isTrue);
    expect(originals[3]!.debugDisposed, isTrue);
  });

  test('PNG survives reopening and an invalid file is regenerated', () async {
    var renders = 0;
    ThumbnailService open() => ThumbnailService(
      cacheDirectory: () async => directory,
      render: (_, width, height) {
        renders++;
        return _image(width, height);
      },
    );
    Future<void> check(ThumbnailService service, double ratio) async {
      try {
        final image = (await service
            .request(first, small, pixelRatio: ratio)
            .image)!;
        try {
          expect(image.width, (2 * ratio).round());
          expect(image.height, (2 * ratio).round());
        } finally {
          image.dispose();
        }
      } finally {
        await service.flush();
        service.dispose();
      }
    }

    await check(open(), 1.5);
    await check(open(), 1.5);
    expect(renders, 1);
    final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
    final png = (await pngDir.list().single) as File;
    expect(png.path, contains('v1-3x3-'));
    await png.writeAsBytes([1, 2, 3]);
    await check(open(), 1.5);
    await check(open(), 2);
    expect(renders, 3);
  });

  test(
    'an old Composición thumbnail is bypassed under the same recipe code',
    () async {
      const code = 'co1-00000007-d';
      final recipe = Recipe.fromCode(code);
      final pngDir = await Directory.fromUri(
        directory.uri.resolve('thumbnails/'),
      ).create();
      final digest = sha256.convert(ascii.encode(code));
      final oldFile = File.fromUri(
        pngDir.uri.resolve('composicion-v1-2x2-$digest.png'),
      );
      final oldImage = await _image(2, 2);
      await oldFile.writeAsBytes(await encodePng(oldImage));
      oldImage.dispose();

      var renders = 0;
      for (var i = 0; i < 2; i++) {
        final service = ThumbnailService(
          cacheDirectory: () async => directory,
          render: (requested, width, height) {
            expect(requested.toCode(), code);
            renders++;
            return _image(width, height);
          },
        );
        final image = await service.request(recipe, small, pixelRatio: 1).image;
        image!.dispose();
        await service.flush();
        service.dispose();
        expect(renders, 1);
      }
      expect(await pngDir.list().length, 2);
    },
  );

  test(
    'recipes with the same seed use separate cache entries by style',
    () async {
      final rendered = <String>[];
      ThumbnailService open() => ThumbnailService(
        cacheDirectory: () async => directory,
        render: (recipe, width, height) {
          rendered.add(recipe.style);
          return _image(width, height);
        },
      );
      final secondStyle = first.withStyle('papel');
      Future<void> check(ThumbnailService service) async {
        try {
          for (final recipe in [first, secondStyle, first, secondStyle]) {
            (await service.request(recipe, small, pixelRatio: 1).image)!
                .dispose();
          }
        } finally {
          await service.flush();
          service.dispose();
        }
      }

      await check(open());
      await check(open());
      expect(rendered, ['malla', 'papel']);
      final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(
        await pngDir.list().map((file) => file.uri.pathSegments.last).toList(),
        unorderedMatches([
          startsWith('malla-v1-2x2-'),
          startsWith('papel-v1-2x2-'),
        ]),
      );
    },
  );

  test('a memory hit also protects the PNG from disk eviction', () async {
    final sample = await _image(2, 2);
    final pngBytes = (await encodePng(sample)).length;
    sample.dispose();
    final service = ThumbnailService(
      maxDiskBytes: 2 * pngBytes,
      cacheDirectory: () async => directory,
      render: (_, width, height) => _image(width, height),
    );
    addTearDown(service.dispose);
    Future<void> load(Recipe recipe) async {
      (await service.request(recipe, small, pixelRatio: 1).image)!.dispose();
      await service.flush();
    }

    final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
    await load(first);
    final firstPng = (await pngDir.list().single) as File;
    await load(second);
    final secondPng = (await pngDir.list().singleWhere(
      (entity) => entity.path != firstPng.path,
    )) as File;
    await firstPng.setLastModified(DateTime(2020, 1, 1));
    await secondPng.setLastModified(DateTime(2020, 1, 2));
    await load(first);
    await load(third);
    expect(await firstPng.exists(), isTrue);
    expect(await secondPng.exists(), isFalse);
  });

  test(
    'disk limits all engine versions at open and after concurrent writes',
    () async {
      const mib = 1024 * 1024;
      final pngDir = await Directory.fromUri(
        directory.uri.resolve('thumbnails/'),
      ).create();
      Future<File> seedFile(String name, int bytes, int day) async {
        final file = File.fromUri(pngDir.uri.resolve(name));
        final handle = await file.open(mode: FileMode.write);
        try {
          await handle.truncate(bytes);
        } finally {
          await handle.close();
        }
        await file.setLastModified(DateTime(2020, 1, day));
        return file;
      }

      Future<int> diskBytes() async {
        var bytes = 0;
        await for (final entity in pngDir.list(recursive: true)) {
          if (entity is File) bytes += await entity.length();
        }
        return bytes;
      }

      var measuredWrites = 0;
      Future<void> measuredWrite(File destination, List<int> bytes) async {
        final staging = await pngDir.createTemp('.test-write-');
        final temporary = File.fromUri(staging.uri.resolve('pending'));
        final handle = await temporary.open(mode: FileMode.write);
        try {
          final midpoint = bytes.length ~/ 2;
          await handle.writeFrom(bytes, 0, midpoint);
          expect(await diskBytes(), lessThanOrEqualTo(64 * mib));
          await handle.writeFrom(bytes, midpoint);
          expect(await diskBytes(), lessThanOrEqualTo(64 * mib));
          measuredWrites++;
        } finally {
          await handle.close();
        }
        await temporary.rename(destination.path);
        await staging.delete();
      }

      ThumbnailService open() => ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        writePng: measuredWrite,
      );

      final oldest = await seedFile('v0-oldest.png', 32 * mib, 1);
      final newer = await seedFile('v0-newer.png', 32 * mib, 2);
      final newest = await seedFile('v0-newest.png', 1, 3);
      final service = open();
      addTearDown(service.dispose);
      await service.ready;
      expect(await diskBytes(), 32 * mib + 1);
      expect(await oldest.exists(), isFalse);
      expect(await newer.exists(), isTrue);

      final large = await seedFile('v0-large.png', 32 * mib - 1, 4);
      expect(await diskBytes(), 64 * mib);
      final images = await Future.wait([
        service.request(first, small, pixelRatio: 1).image,
        service.request(second, small, pixelRatio: 1).image,
      ]);
      for (final image in images) {
        image!.dispose();
      }
      await service.flush();
      expect(measuredWrites, 2);
      expect(await diskBytes(), lessThanOrEqualTo(64 * mib));
      expect(await newer.exists(), isFalse);
      expect(await newest.exists(), isTrue);
      expect(await large.exists(), isTrue);
      expect(
        await pngDir
            .list()
            .where((file) => file.path.contains('v1-2x2-'))
            .length,
        2,
      );

      await seedFile('v0-reopen.png', 32 * mib, 5);
      expect(await diskBytes(), greaterThan(64 * mib));
      final reopened = open();
      addTearDown(reopened.dispose);
      await reopened.ready;
      expect(await diskBytes(), lessThanOrEqualTo(64 * mib));
      expect(await newest.exists(), isFalse);
    },
  );

  test(
    'a failed disk write still purges and the queue remains usable',
    () async {
      final pngDir = await Directory.fromUri(
        directory.uri.resolve('thumbnails/'),
      ).create();
      var writes = 0;
      final service = ThumbnailService(
        maxDiskBytes: 1024,
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        writePng: (file, bytes) async {
          writes++;
          if (writes == 1) {
            await File.fromUri(pngDir.uri.resolve('partial'))
                .writeAsBytes(List.filled(2048, 0));
            throw const FileSystemException('disk full');
          }
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      (await service.request(first, small, pixelRatio: 1).image)!.dispose();
      await service.flush();
      expect(await pngDir.list().length, 0);
      (await service.request(second, small, pixelRatio: 1).image)!.dispose();
      await service.flush();
      expect(writes, 2);
      expect(await pngDir.list().length, 1);
    },
  );

  test(
    'deduplication, cancellation and foreground gate preserve the render limit',
    () async {
      final started = Completer<void>();
      final pending = Completer<ui.Image>();
      final rendered = <int>[];
      final service = ThumbnailService(
        maxConcurrent: 1,
        cacheDirectory: () async => directory,
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 1) {
            started.complete();
            return pending.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);

      final a = service.request(first, small, pixelRatio: 1);
      await started.future;
      final b = service.request(first, small, pixelRatio: 1);
      final queued = service.request(second, small, pixelRatio: 1);
      final cancelled = service.request(third, small, pixelRatio: 1);
      a.cancel();
      cancelled.cancel();
      expect(await a.image, isNull);
      expect(await cancelled.image, isNull);
      expect(rendered, [1]);

      service.setForeground(false);
      expect(await b.image, isNull);
      expect(await queued.image, isNull);
      expect(await service.request(third, small, pixelRatio: 1).image, isNull);
      service.setForeground(true);
      final visible = service.request(second, small, pixelRatio: 1);
      expect(rendered, [1]);
      final discarded = await _image(2, 2);
      pending.complete(discarded);
      (await visible.image)!.dispose();
      await service.flush();
      expect(discarded.debugDisposed, isTrue);
      expect(rendered, [1, 2]);
      final files = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(await files.list().length, 1);
    },
  );

  test(
    'rendered image is delivered immediately without waiting for PNG disk write',
    () async {
      final writeStarted = Completer<void>();
      final writeGate = Completer<void>();
      final service = ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        writePng: (file, bytes) async {
          if (!writeStarted.isCompleted) writeStarted.complete();
          await writeGate.future;
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      final image = (await service.request(first, small, pixelRatio: 1).image)!;
      expect(writeGate.isCompleted, isFalse);
      image.dispose();

      await writeStarted.future;
      writeGate.complete();
      await service.flush();
      final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(await pngDir.list().length, 1);
    },
  );

  test(
    'memory and disk hits are delivered immediately while render queue is saturated',
    () async {
      // Seed `first` onto disk with a separate service so it is not in memory.
      final seeder = ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
      );
      (await seeder.request(first, small, pixelRatio: 1).image)!.dispose();
      await seeder.flush();
      seeder.dispose();

      final blockerStarted = Completer<void>();
      final blocker = Completer<ui.Image>();
      final rendered = <int>[];
      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 2,
        cacheDirectory: () async => directory,
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 10) {
            blockerStarted.complete();
            return blocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      // Put `second` into memory.
      (await service.request(second, small, pixelRatio: 1).image)!.dispose();
      expect(rendered, [2]);

      // Saturate the single render slot and fill the render queue.
      final blocked = service.request(Recipe(seed: 10), small, pixelRatio: 1);
      await blockerStarted.future;
      final q1 = service.request(Recipe(seed: 11), small, pixelRatio: 1);
      final q2 = service.request(Recipe(seed: 12), small, pixelRatio: 1);
      for (var i = 0; i < 20 && service.queuedCount < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(service.runningCount, 1);
      expect(service.queuedCount, 2);

      // Both the memory hit and the disk-only hit complete immediately.
      final memoryHit = (await service
          .request(second, small, pixelRatio: 1)
          .image)!;
      final diskHit = (await service
          .request(first, small, pixelRatio: 1)
          .image)!;
      expect((memoryHit.width, memoryHit.height), (2, 2));
      expect((diskHit.width, diskHit.height), (2, 2));
      expect(rendered, [2, 10]);
      memoryHit.dispose();
      diskHit.dispose();

      q1.cancel();
      q2.cancel();
      blocked.cancel();
      blocker.complete(await _image(2, 2));
      await service.flush();
    },
  );

  test(
    'render queue discards oldest queued requests when maxQueueLength is exceeded',
    () async {
      final started = Completer<void>();
      final blocker = Completer<ui.Image>();
      final rendered = <int>[];
      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 2,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 1) {
            started.complete();
            return blocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      final r1 = service.request(Recipe(seed: 1), small, pixelRatio: 1);
      await started.future;
      final r2 = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      final r3 = service.request(Recipe(seed: 3), small, pixelRatio: 1);
      expect(service.runningCount, 1);
      expect(service.queuedCount, 2);

      // Adding #4 evicts #2; adding #5 evicts #3.
      final r4 = service.request(Recipe(seed: 4), small, pixelRatio: 1);
      expect(await r2.image, isNull);
      expect(service.queuedCount, 2);
      final r5 = service.request(Recipe(seed: 5), small, pixelRatio: 1);
      expect(await r3.image, isNull);
      expect(service.queuedCount, 2);

      blocker.complete(await _image(2, 2));
      for (final req in [r1, r4, r5]) {
        final image = await req.image;
        expect(image, isNotNull);
        image!.dispose();
      }
      expect(rendered, [1, 4, 5]);
      expect(service.queuedCount, 0);
      expect(service.runningCount, 0);
    },
  );

  test(
    're-requesting a queued thumbnail refreshes its recency in the render queue',
    () async {
      final started = Completer<void>();
      final blocker = Completer<ui.Image>();
      final rendered = <int>[];
      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 2,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 1) {
            started.complete();
            return blocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      final r1 = service.request(Recipe(seed: 1), small, pixelRatio: 1);
      await started.future;
      final r2a = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      final r3 = service.request(Recipe(seed: 3), small, pixelRatio: 1);
      // Re-requesting #2 moves it behind #3, so #3 is evicted when #4 arrives.
      final r2b = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      final r4 = service.request(Recipe(seed: 4), small, pixelRatio: 1);
      expect(await r3.image, isNull);

      blocker.complete(await _image(2, 2));
      (await r1.image)!.dispose();
      final img2a = (await r2a.image)!;
      final img2b = (await r2b.image)!;
      final img4 = (await r4.image)!;
      expect(img2a.isCloneOf(img2b), isTrue);
      img2a.dispose();
      img2b.dispose();
      img4.dispose();
      expect(rendered, [1, 2, 4]);
    },
  );

  test(
    'maxQueueLength of zero discards excess requests while busy and renders when idle',
    () async {
      final started = Completer<void>();
      final blocker = Completer<ui.Image>();
      final rendered = <int>[];
      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 0,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 1) {
            started.complete();
            return blocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      final r1 = service.request(Recipe(seed: 1), small, pixelRatio: 1);
      await started.future;
      final r2 = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      expect(await r2.image, isNull);
      expect(service.queuedCount, 0);

      blocker.complete(await _image(2, 2));
      (await r1.image)!.dispose();
      (await service.request(Recipe(seed: 3), small, pixelRatio: 1).image)!
          .dispose();
      expect(rendered, [1, 3]);
    },
  );

  test(
    'memory LRU enforces maxMemoryEntries and disposes evicted handles',
    () async {
      final originals = <int, ui.Image>{};
      var renders = 0;
      final service = ThumbnailService(
        maxMemoryBytes: 1024 * 1024,
        maxMemoryEntries: 2,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) async {
          renders++;
          return originals[recipe.seed] = await _image(width, height);
        },
      );
      addTearDown(service.dispose);

      Future<void> load(Recipe recipe) async =>
          (await service.request(recipe, small, pixelRatio: 1).image)!.dispose();

      await load(first);
      await load(second);
      expect(service.memoryEntryCount, 2);
      // Hit promotes `first`, so `second` is evicted when `third` enters.
      await load(first);
      await load(third);
      expect(service.memoryEntryCount, 2);
      expect(renders, 3);
      expect(originals[1]!.debugDisposed, isFalse);
      expect(originals[2]!.debugDisposed, isTrue);
      expect(originals[3]!.debugDisposed, isFalse);

      await load(first);
      await load(third);
      expect(renders, 3);
    },
  );

  test(
    'pending disk write queue is bounded and drops oldest pending writes',
    () async {
      final firstWriteStarted = Completer<void>();
      final firstWriteGate = Completer<void>();
      final written = <String>[];
      final service = ThumbnailService(
        maxPendingDiskWrites: 1,
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        writePng: (file, bytes) async {
          written.add(file.uri.pathSegments.last);
          if (written.length == 1) {
            firstWriteStarted.complete();
            await firstWriteGate.future;
          }
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      (await service.request(first, small, pixelRatio: 1).image)!.dispose();
      await firstWriteStarted.future;
      (await service.request(second, small, pixelRatio: 1).image)!.dispose();
      (await service.request(third, small, pixelRatio: 1).image)!.dispose();

      firstWriteGate.complete();
      await service.flush();
      expect(written, hasLength(2));
      final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(await pngDir.list().length, 2);
    },
  );

  test(
    'disk read concurrency and queue length are bounded independently of renders',
    () async {
      // Seed 5 thumbnails onto disk so none are in memory for the tested service.
      final seeder = ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
      );
      for (final seed in [1, 2, 3, 4, 5]) {
        (await seeder.request(Recipe(seed: seed), small, pixelRatio: 1).image)!
            .dispose();
      }
      await seeder.flush();
      seeder.dispose();

      var gateReads = true;
      var activeReads = 0;
      var peakActiveReads = 0;
      final readGates = <Completer<void>>[];
      final renderBlockerStarted = Completer<void>();
      final renderBlocker = Completer<ui.Image>();
      final rendered = <int>[];

      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 1,
        maxConcurrentDiskReads: 2,
        maxDiskReadQueueLength: 1,
        cacheDirectory: () async => directory,
        readPngBytes: (file) async {
          activeReads++;
          if (activeReads > peakActiveReads) peakActiveReads = activeReads;
          try {
            if (gateReads && file.existsSync()) {
              final gate = Completer<void>();
              readGates.add(gate);
              await gate.future;
            }
            return await file.readAsBytes();
          } finally {
            activeReads--;
          }
        },
        render: (recipe, width, height) {
          rendered.add(recipe.seed);
          if (recipe.seed == 10) {
            renderBlockerStarted.complete();
            return renderBlocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      // Burst of 4 disk-backed keys: 2 active reads + 1 queued; #4 evicts #3.
      final r1 = service.request(Recipe(seed: 1), small, pixelRatio: 1);
      final r2 = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      final r3 = service.request(Recipe(seed: 3), small, pixelRatio: 1);
      final r4 = service.request(Recipe(seed: 4), small, pixelRatio: 1);
      for (var i = 0; i < 40 && readGates.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(readGates, hasLength(2));
      expect(service.runningDiskReadCount, 2);
      expect(service.queuedDiskReadCount, 1);
      expect(peakActiveReads, 2);
      expect(await r3.image, isNull);
      expect(r3.wasEvicted, isTrue);
      expect(r3.outcome, ThumbnailRequestOutcome.evicted);

      readGates[0].complete();
      readGates[1].complete();
      for (var i = 0; i < 40 && readGates.length < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(readGates, hasLength(3));
      expect(peakActiveReads, 2);
      readGates[2].complete();

      for (final req in [r1, r2, r4]) {
        final image = await req.image;
        expect(image, isNotNull);
        expect(req.outcome, ThumbnailRequestOutcome.delivered);
        image!.dispose();
      }
      expect(rendered, isEmpty);
      expect(service.runningDiskReadCount, 0);
      expect(service.queuedDiskReadCount, 0);

      // Saturate the render slot and queue, then verify a disk hit still runs
      // through the independent disk-read limit.
      gateReads = false;
      final blocked = service.request(Recipe(seed: 10), small, pixelRatio: 1);
      await renderBlockerStarted.future;
      final q1 = service.request(Recipe(seed: 11), small, pixelRatio: 1);
      for (var i = 0; i < 40 && service.queuedCount < 1; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(service.runningCount, 1);
      expect(service.queuedCount, 1);

      final diskHit = (await service
          .request(Recipe(seed: 5), small, pixelRatio: 1)
          .image)!;
      expect((diskHit.width, diskHit.height), (2, 2));
      expect(rendered, [10]);
      diskHit.dispose();

      q1.cancel();
      blocked.cancel();
      renderBlocker.complete(await _image(2, 2));
      await service.flush();
    },
  );

  test(
    'request outcome distinguishes eviction, cancellation, pause and delivery',
    () async {
      final started = Completer<void>();
      final blocker = Completer<ui.Image>();
      final service = ThumbnailService(
        maxConcurrent: 1,
        maxQueueLength: 1,
        cacheDirectory: () async => throw MissingPluginException(),
        render: (recipe, width, height) {
          if (recipe.seed == 1) {
            started.complete();
            return blocker.future;
          }
          return _image(width, height);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      final running = service.request(Recipe(seed: 1), small, pixelRatio: 1);
      await started.future;
      final evicted = service.request(Recipe(seed: 2), small, pixelRatio: 1);
      final cancelled = service.request(Recipe(seed: 3), small, pixelRatio: 1);
      expect(await evicted.image, isNull);
      expect(evicted.outcome, ThumbnailRequestOutcome.evicted);
      expect(evicted.wasEvicted, isTrue);

      cancelled.cancel();
      expect(await cancelled.image, isNull);
      expect(cancelled.outcome, ThumbnailRequestOutcome.cancelled);
      expect(cancelled.wasEvicted, isFalse);

      final paused = service.request(Recipe(seed: 4), small, pixelRatio: 1);
      service.setForeground(false);
      expect(await paused.image, isNull);
      expect(paused.outcome, ThumbnailRequestOutcome.paused);
      expect(paused.wasEvicted, isFalse);

      final whilePaused = service.request(
        Recipe(seed: 5),
        small,
        pixelRatio: 1,
      );
      expect(await whilePaused.image, isNull);
      expect(whilePaused.outcome, ThumbnailRequestOutcome.paused);
      expect(whilePaused.wasEvicted, isFalse);

      service.setForeground(true);
      blocker.complete(await _image(2, 2));
      expect(await running.image, isNull);
      final delivered = service.request(Recipe(seed: 5), small, pixelRatio: 1);
      final image = (await delivered.image)!;
      expect(delivered.outcome, ThumbnailRequestOutcome.delivered);
      expect(delivered.wasEvicted, isFalse);
      image.dispose();
    },
  );

  test(
    'active disk write serves immediate hit even after memory LRU eviction',
    () async {
      final writeStarted = Completer<void>();
      final writeGate = Completer<void>();
      var renders = 0;
      final service = ThumbnailService(
        maxMemoryEntries: 1,
        cacheDirectory: () async => directory,
        render: (_, width, height) {
          renders++;
          return _image(width, height);
        },
        writePng: (file, bytes) async {
          if (!writeStarted.isCompleted) {
            writeStarted.complete();
            await writeGate.future;
          }
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      (await service.request(first, small, pixelRatio: 1).image)!.dispose();
      await writeStarted.future;

      // Evict `first` from the 1-entry memory LRU while its write is blocked.
      (await service.request(second, small, pixelRatio: 1).image)!.dispose();
      expect(service.memoryEntryCount, 1);
      expect(writeGate.isCompleted, isFalse);

      // Re-requesting `first` must return immediately from the active write's
      // retained image clone without waiting for `writeGate` or re-rendering.
      final hit = (await service.request(first, small, pixelRatio: 1).image)!;
      expect((hit.width, hit.height), (2, 2));
      expect(writeGate.isCompleted, isFalse);
      expect(renders, 2);
      hit.dispose();

      writeGate.complete();
      await service.flush();
    },
  );

  test(
    'disk write is revalidated on disk queue turn after moving to background',
    () async {
      final otherDir = await Directory.systemTemp.createTemp('thumbnails-bg-');
      addTearDown(() async => otherDir.delete(recursive: true));

      final blockerStarted = Completer<void>();
      final blockerGate = Completer<void>();
      final blockerService = ThumbnailService(
        cacheDirectory: () async => otherDir,
        render: (_, width, height) => _image(width, height),
        writePng: (file, bytes) async {
          if (!blockerStarted.isCompleted) blockerStarted.complete();
          await blockerGate.future;
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(blockerService.dispose);
      await blockerService.ready;

      var purgeCalls = 0;
      var writeCalls = 0;
      final service = ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        purgeDisk: (dir, capacity) async {
          purgeCalls++;
          return true;
        },
        writePng: (file, bytes) async {
          writeCalls++;
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      // Hold the shared static `_diskQueue` with `blockerService`.
      (await blockerService.request(first, small, pixelRatio: 1).image)!
          .dispose();
      await blockerStarted.future;

      // Queue `service`'s write behind `_diskQueue`, then move to background
      // before it gets its turn.
      (await service.request(first, small, pixelRatio: 1).image)!.dispose();
      for (var i = 0; i < 100 && !service.isAwaitingDiskWriteTurn; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(service.isAwaitingDiskWriteTurn, isTrue);

      service.setForeground(false);
      blockerGate.complete();
      await blockerService.flush();
      await service.flush();

      expect(purgeCalls, 0);
      expect(writeCalls, 0);
      final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(await pngDir.list().length, 0);
    },
  );

  test(
    'disk write is revalidated after pre-write purge when moving to background',
    () async {
      var purgeCalls = 0;
      var writeCalls = 0;
      late final ThumbnailService service;
      service = ThumbnailService(
        cacheDirectory: () async => directory,
        render: (_, width, height) => _image(width, height),
        purgeDisk: (dir, capacity) async {
          purgeCalls++;
          service.setForeground(false);
          return true;
        },
        writePng: (file, bytes) async {
          writeCalls++;
          await file.writeAsBytes(bytes);
        },
      );
      addTearDown(service.dispose);
      await service.ready;

      (await service.request(first, small, pixelRatio: 1).image)!.dispose();
      await service.flush();

      expect(purgeCalls, 1);
      expect(writeCalls, 0);
      final pngDir = Directory.fromUri(directory.uri.resolve('thumbnails/'));
      expect(await pngDir.list().length, 0);
    },
  );

  for (final dispose in [false, true]) {
    test(
      'no post-write purge after ${dispose ? "dispose" : "pause"}',
      () async {
        final writeStarted = Completer<void>();
        final writeGate = Completer<void>();
        var purgeCalls = 0;
        final service = ThumbnailService(
          cacheDirectory: () async => directory,
          render: (_, width, height) => _image(width, height),
          purgeDisk: (_, _) async {
            purgeCalls++;
            return true;
          },
          writePng: (_, _) async {
            writeStarted.complete();
            await writeGate.future;
          },
        );
        addTearDown(service.dispose);
        await service.ready;
        (await service.request(first, small, pixelRatio: 1).image)!.dispose();
        await writeStarted.future;
        expect(purgeCalls, 1);
        if (dispose) {
          service.dispose();
        } else {
          service.setForeground(false);
          service.setForeground(true);
        }
        writeGate.complete();
        await service.flush();
        expect(purgeCalls, 1);
      },
    );
  }

  test('host timing for a 360 × 800 cache miss', () async {
    await MallaRenderer.load();
    final service = ThumbnailService(cacheDirectory: () async => directory);
    addTearDown(service.dispose);
    final times = <double>[];
    for (final seed in [1234, 1235, 1236]) {
      final timer = Stopwatch()..start();
      final image = (await service
          .request(Recipe(seed: seed), const ui.Size(180, 400), pixelRatio: 2)
          .image)!;
      times.add(timer.elapsedMicroseconds / 1000);
      expect((image.width, image.height), (360, 800));
      image.dispose();
    }
    final flushTimer = Stopwatch()..start();
    await service.flush();
    flushTimer.stop();
    times.sort();
    debugPrint(
      'Host 360 × 800 render delivery (ms): $times '
      '(PNG + disk flush: ${(flushTimer.elapsedMicroseconds / 1000).toStringAsFixed(2)} ms)',
    );
  });
}

Future<ui.Image> _image(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xFFABCDEF), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}
