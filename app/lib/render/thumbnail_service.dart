import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../data/atomic_file.dart';
import '../engine/recipe.dart';
import 'png_export.dart';
import 'style_renderer.dart';

typedef ThumbnailRender = Future<ui.Image> Function(
  Recipe recipe,
  int width,
  int height,
);

enum ThumbnailRequestOutcome {
  delivered,
  cancelled,
  evicted,
  paused,
}

enum _CapacityKind { render, diskRead }

final class ThumbnailRequest {
  ThumbnailRequest._(
    this.image,
    this.cancel, {
    this._outcome,
    _CapacityKind? Function()? evictedKind,
  }) : _evictedKindGetter = evictedKind;

  /// The caller owns the returned image and must dispose it. Cancellation,
  /// queue eviction, or moving to the background resolves to null.
  final Future<ui.Image?> image;
  final void Function() cancel;
  final ThumbnailRequestOutcome Function()? _outcome;
  final _CapacityKind? Function()? _evictedKindGetter;

  /// How this request ended. Meaningful once [image] completes.
  ThumbnailRequestOutcome get outcome =>
      _outcome?.call() ?? ThumbnailRequestOutcome.delivered;

  /// Whether this request was dropped because a queue was saturated, rather
  /// than cancelled by the caller or paused in the background.
  bool get wasEvicted => outcome == ThumbnailRequestOutcome.evicted;

  _CapacityKind? get _evictedKind => _evictedKindGetter?.call();
}

final class ThumbnailService {
  ThumbnailService({
    int maxMemoryBytes = defaultMaxMemoryBytes,
    int maxMemoryEntries = defaultMaxMemoryEntries,
    int maxDiskBytes = diskCapacity,
    int maxConcurrent = 2,
    int maxQueueLength = defaultMaxQueueLength,
    int maxConcurrentDiskReads = defaultMaxConcurrentDiskReads,
    int maxDiskReadQueueLength = defaultMaxDiskReadQueueLength,
    int maxPendingDiskWrites = defaultMaxPendingDiskWrites,
    this._render,
    Future<Directory> Function()? cacheDirectory,
    Future<void> Function(File, List<int>)? writePng,
    Future<Uint8List> Function(File)? readPngBytes,
    Future<bool> Function(Directory, int)? purgeDisk,
  }) : _maxMemoryBytes = RangeError.checkNotNegative(
         maxMemoryBytes,
         'maxMemoryBytes',
       ),
       _maxMemoryEntries = RangeError.checkNotNegative(
         maxMemoryEntries,
         'maxMemoryEntries',
       ),
       _maxDiskBytes = RangeError.checkValueInInterval(
         maxDiskBytes,
         0,
         diskCapacity,
         'maxDiskBytes',
       ),
       _maxConcurrent = RangeError.checkValueInInterval(
         maxConcurrent,
         1,
         2,
         'maxConcurrent',
       ),
       _maxQueueLength = RangeError.checkNotNegative(
         maxQueueLength,
         'maxQueueLength',
       ),
       _maxConcurrentDiskReads = RangeError.checkValueInInterval(
         maxConcurrentDiskReads,
         1,
         8,
         'maxConcurrentDiskReads',
       ),
       _maxDiskReadQueueLength = RangeError.checkNotNegative(
         maxDiskReadQueueLength,
         'maxDiskReadQueueLength',
       ),
       _maxPendingDiskWrites = RangeError.checkNotNegative(
         maxPendingDiskWrites,
         'maxPendingDiskWrites',
       ),
       _writePng = writePng ?? writeAtomically,
       _readPngBytes = readPngBytes ?? _defaultReadPngBytes,
       _purgeDiskFn = purgeDisk ?? _purgeDisk {
    _disk = _openDisk(
      cacheDirectory ?? getApplicationCacheDirectory,
      _maxDiskBytes,
    ).then((directory) {
      _resolvedDisk = directory;
      _diskResolved = true;
      return directory;
    });
  }

  static const diskCapacity = 64 * 1024 * 1024;
  static const defaultMaxMemoryBytes = 32 * 1024 * 1024;
  static const defaultMaxMemoryEntries = 96;
  static const defaultMaxQueueLength = 24;
  static const defaultMaxConcurrentDiskReads = 2;
  static const defaultMaxDiskReadQueueLength = 24;
  static const defaultMaxPendingDiskWrites = 16;

  // Serialize all disk mutations to the shared cache, including across opens.
  static Future<void> _diskQueue = Future.value();

  final int _maxMemoryBytes;
  final int _maxMemoryEntries;
  final int _maxDiskBytes;
  final int _maxConcurrent;
  final int _maxQueueLength;
  final int _maxConcurrentDiskReads;
  final int _maxDiskReadQueueLength;
  final int _maxPendingDiskWrites;
  final ThumbnailRender? _render;
  final Future<void> Function(File, List<int>) _writePng;
  final Future<Uint8List> Function(File) _readPngBytes;
  final Future<bool> Function(Directory, int) _purgeDiskFn;
  late final Future<Directory?> _disk;
  Directory? _resolvedDisk;
  bool _diskResolved = false;

  final _images = <String, ui.Image>{};
  final _jobs = <String, _ThumbnailJob>{};
  final _queue = Queue<_ThumbnailJob>();
  final _diskReadQueue = Queue<_ThumbnailJob>();
  final _pendingDiskWrites = Queue<_DiskWrite>();
  final _pendingDiskWritesByKey = <String, _DiskWrite>{};
  final _pendingTouches = <Future<void>>{};
  final _capacityWaiters = Queue<_CapacityWaiter>();
  Future<void>? _diskWriteLoop;
  String? _activeDiskWriteKey;
  ui.Image? _activeDiskWriteImage;

  int _bytes = 0;
  int _running = 0;
  int _runningDiskReads = 0;
  int _foregroundEpoch = 0;
  bool _foreground = true;
  bool _disposed = false;
  bool _capacityNotificationScheduled = false;
  bool _awaitingDiskWriteTurn = false;

  @visibleForTesting
  int get memoryEntryCount => _images.length;

  @visibleForTesting
  int get memoryBytes => _bytes;

  @visibleForTesting
  int get queuedCount => _queue.length;

  @visibleForTesting
  int get runningCount => _running;

  @visibleForTesting
  int get queuedDiskReadCount => _diskReadQueue.length;

  @visibleForTesting
  int get runningDiskReadCount => _runningDiskReads;

  @visibleForTesting
  bool get isAwaitingDiskWriteTurn => _awaitingDiskWriteTurn;

  /// Registers a one-shot callback invoked once capacity is available to retry
  /// an evicted request. Returns a function that cancels the registration.
  void Function() onCapacityAvailable(
    void Function() listener, {
    ThumbnailRequest? after,
  }) {
    if (_disposed) return () {};
    final kind = after?._evictedKind ?? _CapacityKind.render;
    final waiter = _CapacityWaiter(listener, kind);
    _capacityWaiters.addLast(waiter);
    if (_hasCapacityFor(kind)) _scheduleCapacityNotification();
    return () => _capacityWaiters.remove(waiter);
  }

  /// Completes after the opening disk purge, or if disk caching is unavailable.
  Future<void> get ready async {
    await _disk;
  }

  /// Waits until all queued disk writes and touch updates have finished.
  Future<void> flush() async {
    await _disk;
    while (_diskWriteLoop != null ||
        _pendingDiskWrites.isNotEmpty ||
        _pendingTouches.isNotEmpty) {
      if (_diskWriteLoop case final loop?) {
        await loop;
      }
      if (_pendingTouches.isNotEmpty) {
        await Future.wait(List.of(_pendingTouches));
      }
    }
    await _diskQueue;
  }

  ThumbnailRequest request(
    Recipe recipe,
    ui.Size logicalSize, {
    required double pixelRatio,
  }) {
    if (_disposed) throw StateError('The thumbnail service has been disposed');
    final size = logicalSize * pixelRatio;
    if (!pixelRatio.isFinite ||
        pixelRatio <= 0 ||
        !size.isFinite ||
        size.width < 0.5 ||
        size.height < 0.5) {
      throw ArgumentError.value((logicalSize, pixelRatio), 'thumbnail size');
    }
    if (!_foreground) {
      return ThumbnailRequest._(
        Future.value(),
        () {},
        outcome: () => ThumbnailRequestOutcome.paused,
      );
    }
    final width = size.width.round();
    final height = size.height.round();
    final digest = sha256.convert(ascii.encode(recipe.toCode()));
    // Composición v1's geometry changed before release under the same code.
    final geometry = recipe.style == 'composicion' && recipe.engineVersion == 1
        ? '-g2'
        : '';
    final key =
        '${recipe.style}-v${recipe.engineVersion}$geometry-${width}x$height-$digest';

    final cached = _images.remove(key);
    if (cached != null) {
      _images[key] = cached;
      _scheduleTouchDisk(key);
      return ThumbnailRequest._(Future.value(cached.clone()), () {});
    }

    final pendingWrite = _pendingDiskWritesByKey[key];
    if (pendingWrite != null) {
      final forCache = pendingWrite.image.clone();
      if (!_remember(key, forCache)) forCache.dispose();
      _scheduleTouchDisk(key);
      return ThumbnailRequest._(
        Future.value(pendingWrite.image.clone()),
        () {},
      );
    }

    final activeWriteImage = _activeDiskWriteKey == key
        ? _activeDiskWriteImage
        : null;
    if (activeWriteImage != null) {
      final forCache = activeWriteImage.clone();
      if (!_remember(key, forCache)) forCache.dispose();
      _scheduleTouchDisk(key);
      return ThumbnailRequest._(
        Future.value(activeWriteImage.clone()),
        () {},
      );
    }

    final existing = _jobs[key];
    if (existing != null) {
      final subscriber = _ThumbnailSubscriber();
      existing.subscribers.add(subscriber);
      if (existing.queued) {
        _queue.remove(existing);
        _queue.addLast(existing);
      } else if (existing.diskReadQueued) {
        _diskReadQueue.remove(existing);
        _diskReadQueue.addLast(existing);
      }
      return _requestFor(existing, subscriber);
    }

    final job = _ThumbnailJob(key, recipe, width, height);
    final subscriber = _ThumbnailSubscriber();
    job.subscribers.add(subscriber);
    _jobs[key] = job;
    if (_diskResolved && _resolvedDisk == null) {
      _enqueueRender(job);
    } else {
      _enqueueDiskRead(job);
    }
    return _requestFor(job, subscriber);
  }

  /// Discards queued work and stops in-flight jobs at their next await point.
  /// The caller requests the currently visible thumbnails again on resume.
  void setForeground(bool foreground) {
    if (_disposed || _foreground == foreground) return;
    _foreground = foreground;
    if (foreground) return;
    _foregroundEpoch++;
    for (final job in _jobs.values) {
      job.queued = false;
      job.diskReadQueued = false;
      for (final subscriber in job.subscribers) {
        subscriber.outcome = ThumbnailRequestOutcome.paused;
        subscriber.completer.complete(null);
      }
      job.subscribers.clear();
    }
    _jobs.clear();
    _queue.clear();
    _diskReadQueue.clear();
    _capacityWaiters.clear();
    _clearPendingDiskWrites();
    _clearActiveDiskWriteImage();
  }

  void dispose() {
    if (_disposed) return;
    setForeground(false);
    _disposed = true;
    _clearPendingDiskWrites();
    _clearActiveDiskWriteImage();
    _capacityWaiters.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _bytes = 0;
  }

  bool get _hasRenderCapacity =>
      _running < _maxConcurrent || _queue.length < _maxQueueLength;

  bool get _hasDiskReadCapacity =>
      (_diskResolved && _resolvedDisk == null) ||
      _runningDiskReads < _maxConcurrentDiskReads ||
      _diskReadQueue.length < _maxDiskReadQueueLength;

  bool _hasCapacityFor(_CapacityKind kind) => switch (kind) {
    _CapacityKind.diskRead => !_disposed && _foreground && _hasDiskReadCapacity,
    _CapacityKind.render =>
      !_disposed && _foreground && _hasRenderCapacity && _hasDiskReadCapacity,
  };

  void _scheduleCapacityNotification() {
    if (_capacityNotificationScheduled ||
        _disposed ||
        !_foreground ||
        _capacityWaiters.isEmpty) {
      return;
    }
    if (!_capacityWaiters.any((waiter) => _hasCapacityFor(waiter.kind))) return;
    _capacityNotificationScheduled = true;
    scheduleMicrotask(() {
      _capacityNotificationScheduled = false;
      var remaining = _capacityWaiters.length;
      while (remaining > 0 &&
          !_disposed &&
          _foreground &&
          _capacityWaiters.isNotEmpty) {
        remaining--;
        final waiter = _capacityWaiters.removeFirst();
        if (_hasCapacityFor(waiter.kind)) {
          waiter.listener();
        } else {
          _capacityWaiters.addLast(waiter);
        }
      }
    });
  }

  ThumbnailRequest _requestFor(
    _ThumbnailJob job,
    _ThumbnailSubscriber subscriber,
  ) => ThumbnailRequest._(
    subscriber.completer.future,
    () {
      if (!job.subscribers.remove(subscriber)) return;
      subscriber.outcome = ThumbnailRequestOutcome.cancelled;
      subscriber.completer.complete(null);
      if (job.subscribers.isEmpty) _forget(job);
    },
    outcome: () => subscriber.outcome,
    evictedKind: () => subscriber.evictedKind,
  );

  bool _isJobActive(_ThumbnailJob job) =>
      !_disposed &&
      _foreground &&
      job.subscribers.isNotEmpty &&
      identical(_jobs[job.key], job);

  void _forget(_ThumbnailJob job) {
    if (identical(_jobs[job.key], job)) _jobs.remove(job.key);
    var freedQueueSlot = false;
    if (job.queued) {
      job.queued = false;
      if (_queue.remove(job)) freedQueueSlot = true;
    }
    if (job.diskReadQueued) {
      job.diskReadQueued = false;
      if (_diskReadQueue.remove(job)) freedQueueSlot = true;
    }
    if (freedQueueSlot) _scheduleCapacityNotification();
  }

  void _discardJob(
    _ThumbnailJob job, {
    ThumbnailRequestOutcome outcome = ThumbnailRequestOutcome.cancelled,
    _CapacityKind? evictedKind,
  }) {
    final subscribers = List<_ThumbnailSubscriber>.of(job.subscribers);
    job.subscribers.clear();
    _forget(job);
    for (final subscriber in subscribers) {
      subscriber.outcome = outcome;
      subscriber.evictedKind = evictedKind;
      subscriber.completer.complete(null);
    }
  }

  void _evictJob(_ThumbnailJob job, {required _CapacityKind kind}) =>
      _discardJob(
        job,
        outcome: ThumbnailRequestOutcome.evicted,
        evictedKind: kind,
      );

  void _failJob(_ThumbnailJob job, Object error, StackTrace stack) {
    final subscribers = List<_ThumbnailSubscriber>.of(job.subscribers);
    job.subscribers.clear();
    _forget(job);
    for (final subscriber in subscribers) {
      subscriber.completer.completeError(error, stack);
    }
  }

  void _enqueueDiskRead(_ThumbnailJob job) {
    if (!_isJobActive(job)) {
      _forget(job);
      return;
    }
    if (_runningDiskReads < _maxConcurrentDiskReads) {
      _startDiskRead(job);
      return;
    }
    if (_maxDiskReadQueueLength == 0) {
      _evictJob(job, kind: _CapacityKind.diskRead);
      return;
    }
    while (_diskReadQueue.length >= _maxDiskReadQueueLength) {
      final evicted = _diskReadQueue.removeFirst();
      evicted.diskReadQueued = false;
      _evictJob(evicted, kind: _CapacityKind.diskRead);
    }
    job.diskReadQueued = true;
    _diskReadQueue.addLast(job);
  }

  void _pumpDiskReads() {
    while (_foreground &&
        !_disposed &&
        _runningDiskReads < _maxConcurrentDiskReads &&
        _diskReadQueue.isNotEmpty) {
      final job = _diskReadQueue.removeFirst();
      job.diskReadQueued = false;
      if (!_isJobActive(job)) {
        _forget(job);
        continue;
      }
      _startDiskRead(job);
    }
  }

  void _startDiskRead(_ThumbnailJob job) {
    _runningDiskReads++;
    unawaited(
      _resolveDiskOrEnqueue(job).whenComplete(() {
        _runningDiskReads--;
        _pumpDiskReads();
        _scheduleCapacityNotification();
      }),
    );
  }

  Future<void> _resolveDiskOrEnqueue(_ThumbnailJob job) async {
    ui.Image? image;
    try {
      final directory = _diskResolved ? _resolvedDisk : await _disk;
      if (!_isJobActive(job)) return;
      if (directory != null) {
        final cached = _images.remove(job.key);
        if (cached != null) {
          _images[job.key] = cached;
          _deliver(
            job,
            cached.clone(),
            writeToDisk: false,
            directory: directory,
          );
          _scheduleTouchDisk(job.key);
          return;
        }
        final pendingImage =
            _pendingDiskWritesByKey[job.key]?.image ??
            (_activeDiskWriteKey == job.key ? _activeDiskWriteImage : null);
        if (pendingImage != null) {
          _deliver(
            job,
            pendingImage.clone(),
            writeToDisk: false,
            directory: directory,
          );
          _scheduleTouchDisk(job.key);
          return;
        }
        image = await _readPng(_pngFile(directory, job.key), job);
        if (!_isJobActive(job)) return;
        if (image != null) {
          _deliver(job, image, writeToDisk: false, directory: directory);
          image = null;
          _scheduleTouchDisk(job.key);
          return;
        }
      }
      _enqueueRender(job);
    } catch (error, stack) {
      _failJob(job, error, stack);
    } finally {
      image?.dispose();
    }
  }

  void _enqueueRender(_ThumbnailJob job) {
    if (!_isJobActive(job)) {
      _forget(job);
      return;
    }
    if (_running < _maxConcurrent) {
      _startRender(job);
      return;
    }
    if (_maxQueueLength == 0) {
      _evictJob(job, kind: _CapacityKind.render);
      return;
    }
    while (_queue.length >= _maxQueueLength) {
      final evicted = _queue.removeFirst();
      evicted.queued = false;
      _evictJob(evicted, kind: _CapacityKind.render);
    }
    job.queued = true;
    _queue.addLast(job);
  }

  void _pump() {
    while (_foreground &&
        !_disposed &&
        _running < _maxConcurrent &&
        _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      job.queued = false;
      if (!_isJobActive(job)) {
        _forget(job);
        continue;
      }
      _startRender(job);
    }
  }

  void _startRender(_ThumbnailJob job) {
    _running++;
    unawaited(
      _runRender(job).whenComplete(() {
        _running--;
        _pump();
        _scheduleCapacityNotification();
      }),
    );
  }

  Future<void> _runRender(_ThumbnailJob job) async {
    ui.Image? image;
    try {
      if (!_isJobActive(job)) return;
      if (_render case final render?) {
        image = await render(job.recipe, job.width, job.height);
      } else {
        final renderer = await StyleRenderer.load(
          job.recipe.style,
          engineVersion: job.recipe.engineVersion,
        );
        if (!_isJobActive(job)) return;
        image = await renderer.renderImage(job.recipe, job.width, job.height);
      }
      if (!_isJobActive(job)) return;
      final directory = _resolvedDisk;
      _deliver(
        job,
        image,
        writeToDisk: directory != null && _maxDiskBytes > 0,
        directory: directory,
      );
      image = null;
    } catch (error, stack) {
      _failJob(job, error, stack);
    } finally {
      image?.dispose();
      if (job.subscribers.isNotEmpty) {
        _discardJob(
          job,
          outcome: _foreground && !_disposed
              ? ThumbnailRequestOutcome.cancelled
              : ThumbnailRequestOutcome.paused,
        );
      } else {
        _forget(job);
      }
    }
  }

  void _deliver(
    _ThumbnailJob job,
    ui.Image image, {
    required bool writeToDisk,
    required Directory? directory,
  }) {
    final subscribers = List<_ThumbnailSubscriber>.of(job.subscribers);
    job.subscribers.clear();
    _forget(job);
    for (final subscriber in subscribers) {
      subscriber.outcome = ThumbnailRequestOutcome.delivered;
      subscriber.completer.complete(image.clone());
    }
    if (writeToDisk && directory != null && _maxPendingDiskWrites > 0) {
      _enqueueDiskWrite(directory, job.key, image.clone());
    }
    if (!_remember(job.key, image)) image.dispose();
  }

  void _enqueueDiskWrite(Directory directory, String key, ui.Image image) {
    final replaced = _pendingDiskWritesByKey.remove(key);
    if (replaced != null) {
      _pendingDiskWrites.remove(replaced);
      replaced.image.dispose();
    }
    while (_pendingDiskWrites.length >= _maxPendingDiskWrites) {
      final dropped = _pendingDiskWrites.removeFirst();
      _pendingDiskWritesByKey.remove(dropped.key);
      dropped.image.dispose();
    }
    final entry = _DiskWrite(directory, key, image, _foregroundEpoch);
    _pendingDiskWrites.addLast(entry);
    _pendingDiskWritesByKey[key] = entry;
    _startDiskWriteLoop();
  }

  void _startDiskWriteLoop() {
    if (_diskWriteLoop != null ||
        _disposed ||
        !_foreground ||
        _pendingDiskWrites.isEmpty) {
      return;
    }
    late final Future<void> loop;
    loop = _pumpDiskWrites().whenComplete(() {
      if (identical(_diskWriteLoop, loop)) {
        _diskWriteLoop = null;
        if (!_disposed && _foreground && _pendingDiskWrites.isNotEmpty) {
          _startDiskWriteLoop();
        }
      }
    });
    _diskWriteLoop = loop;
  }

  bool _isWriteValid(int foregroundEpoch) =>
      !_disposed && _foreground && _foregroundEpoch == foregroundEpoch;

  Future<void> _pumpDiskWrites() async {
    while (!_disposed && _foreground && _pendingDiskWrites.isNotEmpty) {
      final entry = _pendingDiskWrites.removeFirst();
      _pendingDiskWritesByKey.remove(entry.key);
      final writeEpoch = entry.foregroundEpoch;
      final activeImage = entry.image.clone();
      _activeDiskWriteKey = entry.key;
      _activeDiskWriteImage = activeImage;
      var entryDisposed = false;
      try {
        final png = await encodePng(entry.image);
        entry.image.dispose();
        entryDisposed = true;
        if (!_isWriteValid(writeEpoch) || png.length > _maxDiskBytes) continue;
        _awaitingDiskWriteTurn = true;
        await _diskOperation(() async {
          _awaitingDiskWriteTurn = false;
          if (!_isWriteValid(writeEpoch)) return;
          if (!await _purgeDiskFn(
            entry.directory,
            _maxDiskBytes - png.length,
          )) {
            return;
          }
          if (!_isWriteValid(writeEpoch)) return;
          try {
            await _writePng(_pngFile(entry.directory, entry.key), png);
          } finally {
            if (_isWriteValid(writeEpoch)) {
              await _purgeDiskFn(entry.directory, _maxDiskBytes);
            }
          }
        });
      } on Object {
        // Disk caching is best-effort once the image has been delivered.
      } finally {
        _awaitingDiskWriteTurn = false;
        if (!entryDisposed) entry.image.dispose();
        if (identical(_activeDiskWriteImage, activeImage)) {
          _activeDiskWriteKey = null;
          _activeDiskWriteImage = null;
          activeImage.dispose();
        }
      }
    }
  }

  void _clearPendingDiskWrites() {
    while (_pendingDiskWrites.isNotEmpty) {
      final entry = _pendingDiskWrites.removeFirst();
      entry.image.dispose();
    }
    _pendingDiskWritesByKey.clear();
  }

  void _clearActiveDiskWriteImage() {
    final image = _activeDiskWriteImage;
    _activeDiskWriteKey = null;
    _activeDiskWriteImage = null;
    image?.dispose();
  }

  Future<ui.Image?> _readPng(File file, _ThumbnailJob job) async {
    try {
      final bytes = await _readPngBytes(file);
      if (!_isJobActive(job)) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        if (!_isJobActive(job)) return null;
        final image = (await codec.getNextFrame()).image;
        if (image.width == job.width && image.height == job.height) {
          return image;
        }
        image.dispose();
      } finally {
        codec.dispose();
      }
    } on FileSystemException {
      return null;
    } on Exception {
      // Flutter rejects invalid PNGs. A successful render replaces them.
    }
    return null;
  }

  static Future<Uint8List> _defaultReadPngBytes(File file) =>
      file.readAsBytes();

  static File _pngFile(Directory directory, String key) =>
      File.fromUri(directory.uri.resolve('$key.png'));

  static Future<Directory?> _openDisk(
    Future<Directory> Function() cacheDirectory,
    int capacity,
  ) async {
    try {
      final cache = await cacheDirectory();
      final directory = Directory.fromUri(cache.uri.resolve('thumbnails/'));
      return await _diskOperation(() async {
        await directory.create(recursive: true);
        await _purgeDisk(directory, capacity);
        return directory;
      });
    } on FileSystemException {
      return null;
    } on MissingPlatformDirectoryException {
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<T?> _diskOperation<T>(Future<T> Function() operation) {
    final result = _diskQueue.then((_) async {
      try {
        return await operation();
      } on FileSystemException {
        // Disk caching is optional when storage is missing or inaccessible.
        return null;
      }
    });
    _diskQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  void _scheduleTouchDisk(String key) {
    final epoch = _foregroundEpoch;
    final directory = _resolvedDisk;
    if (directory != null) {
      unawaited(
        _diskOperation(() async {
          if (!_isWriteValid(epoch)) return;
          await _markUsed(_pngFile(directory, key));
        }),
      );
      return;
    }
    final touch = _disk.then((dir) async {
      if (dir != null && _isWriteValid(epoch)) {
        await _diskOperation(() async {
          if (!_isWriteValid(epoch)) return;
          await _markUsed(_pngFile(dir, key));
        });
      }
    });
    _pendingTouches.add(touch);
    unawaited(touch.whenComplete(() => _pendingTouches.remove(touch)));
  }

  // Record use explicitly since some filesystems do not update access times.
  static Future<void> _markUsed(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } on FileSystemException {
      // A file can be evicted while its image is still cached in memory.
    }
  }

  static Future<bool> _purgeDisk(Directory directory, int capacity) async {
    final entries = <({File file, FileStat stat})>[];
    var bytes = 0;
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final stat = await entity.stat();
      if (stat.type != FileSystemEntityType.file) continue;
      entries.add((file: entity, stat: stat));
      bytes += stat.size;
    }
    if (bytes <= capacity) return true;
    entries.sort((a, b) {
      final order = a.stat.modified.compareTo(b.stat.modified);
      return order == 0 ? a.file.path.compareTo(b.file.path) : order;
    });
    for (final entry in entries) {
      try {
        await entry.file.delete();
      } on PathNotFoundException {
        // The system can also clear cache files.
      } on FileSystemException {
        continue;
      }
      bytes -= entry.stat.size;
      if (bytes <= capacity) break;
    }
    return bytes <= capacity;
  }

  bool _remember(String key, ui.Image image) {
    final size = _byteSize(image);
    if (_maxMemoryEntries == 0 || size > _maxMemoryBytes) return false;
    final existing = _images.remove(key);
    if (existing != null) {
      _bytes -= _byteSize(existing);
      existing.dispose();
    }
    while (_images.isNotEmpty &&
        (_bytes + size > _maxMemoryBytes ||
            _images.length >= _maxMemoryEntries)) {
      final entry = _images.remove(_images.keys.first)!;
      _bytes -= _byteSize(entry);
      entry.dispose();
    }
    _images[key] = image;
    _bytes += size;
    return true;
  }

  static int _byteSize(ui.Image image) => image.width * image.height * 4;
}

final class _CapacityWaiter {
  _CapacityWaiter(this.listener, this.kind);

  final void Function() listener;
  final _CapacityKind kind;
}

final class _ThumbnailSubscriber {
  final completer = Completer<ui.Image?>();
  ThumbnailRequestOutcome outcome = ThumbnailRequestOutcome.cancelled;
  _CapacityKind? evictedKind;
}

final class _ThumbnailJob {
  _ThumbnailJob(this.key, this.recipe, this.width, this.height);

  final String key;
  final Recipe recipe;
  final int width;
  final int height;
  bool queued = false;
  bool diskReadQueued = false;
  final subscribers = <_ThumbnailSubscriber>{};
}

final class _DiskWrite {
  _DiskWrite(this.directory, this.key, this.image, this.foregroundEpoch);

  final Directory directory;
  final String key;
  final ui.Image image;
  final int foregroundEpoch;
}
