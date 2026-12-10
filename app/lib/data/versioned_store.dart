import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'atomic_file.dart';

const schemaVersion = 1;

final class _UnsupportedSchema extends FormatException {
  _UnsupportedSchema(this.version)
    : super('Unsupported Pastelia data schema: $version');

  final int version;
}

Map<String, Object?> decodeVersionedJson(String source) {
  final json = jsonDecode(source);
  if (json is Map<String, Object?> && json['version'] is num) {
    final number = json['version']! as num;
    if (!number.isFinite || number != number.truncateToDouble()) {
      throw const FormatException('Invalid Pastelia data schema');
    }
    final version = number.toInt();
    if (version == schemaVersion) return json;
    if (version > schemaVersion) throw _UnsupportedSchema(version);
  }
  throw const FormatException('Invalid Pastelia data schema');
}

abstract class VersionedStore<T> extends ChangeNotifier {
  VersionedStore(this._file, this._value, [this._loadError]);

  static final _openStores = <String, Future<VersionedStore<Object?>>>{};

  final File _file;
  T _value;
  T get value => _value;
  Future<void> _pending = Future.value();
  int _owners = 0;
  bool _disposed = false;
  File? _corruptionBackup;
  int? _unsupportedSchemaVersion;
  Object? _loadError;

  /// The original file kept when a damaged store was reset.
  File? get corruptionBackup => _corruptionBackup;
  bool get recoveredFromCorruption => _corruptionBackup != null;
  int? get unsupportedSchemaVersion => _unsupportedSchemaVersion;
  Object? get loadError => _loadError;
  bool get isReadOnly =>
      _unsupportedSchemaVersion != null || _loadError != null;

  /// Opens a shared writer. Each successful open must balance one dispose.
  static Future<S> openShared<T, S extends VersionedStore<T>>(
    File file,
    S Function(File file, T value) create,
    T empty,
    T Function(Map<String, Object?> json) decode,
  ) async {
    String parent;
    try {
      parent = await file.parent.resolveSymbolicLinks();
    } on FileSystemException {
      parent = file.parent.absolute.path;
    }
    final normalized = File.fromUri(
      Directory(parent).uri.resolve(file.uri.pathSegments.last).normalizePath(),
    );
    final key = Platform.isWindows
        ? normalized.path.toLowerCase()
        : normalized.path;
    while (true) {
      final opening = _openStores.putIfAbsent(
        key,
        () => _load<T, S>(normalized, create, empty, decode),
      );
      final store = await opening as S;
      if (!store._disposed) {
        store._owners++;
        return store;
      }
      await store._pending;
      if (identical(_openStores[key], opening)) _openStores.remove(key);
    }
  }

  static Future<S> _load<T, S extends VersionedStore<T>>(
    File file,
    S Function(File file, T value) create,
    T empty,
    T Function(Map<String, Object?> json) decode,
  ) async {
    final String source;
    try {
      source = utf8.decode(await file.readAsBytes());
    } on PathNotFoundException {
      return create(file, empty);
    } on FileSystemException catch (error) {
      return create(file, empty).._loadError = error;
    } on FormatException {
      return _recover(file, create(file, empty));
    }
    try {
      return create(file, decode(decodeVersionedJson(source)));
    } on _UnsupportedSchema catch (error) {
      return create(file, empty).._unsupportedSchemaVersion = error.version;
    } on FormatException {
      return _recover(file, create(file, empty));
    } on ArgumentError {
      return _recover(file, create(file, empty));
    }
  }

  static Future<S> _recover<S extends VersionedStore<Object?>>(
    File file,
    S store,
  ) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var path = '${file.path}.corrupt-$stamp';
    try {
      for (
        var suffix = 1;
        await FileSystemEntity.type(path) != FileSystemEntityType.notFound;
        suffix++
      ) {
        path = '${file.path}.corrupt-$stamp-$suffix';
      }
      store._corruptionBackup = await file.rename(path);
    } on FileSystemException catch (error) {
      store._loadError = error;
    }
    return store;
  }

  String encode(T value);

  @protected
  Future<void> commit(
    T Function(T current) change, {
    Future<void> Function(T next, Future<void> Function() publish)? publishWith,
  }) {
    if (_disposed) throw StateError('The store has been disposed');
    if (isReadOnly) return Future.error(StateError('The store is read-only'));
    final write = _pending.then((_) async {
      final next = change(_value);
      if (identical(next, _value)) return;
      Future<void> publish() async {
        await writeAtomically(_file, utf8.encode(encode(next)));
        _value = next;
        if (!_disposed) notifyListeners();
      }

      if (publishWith == null) {
        await publish();
      } else {
        await publishWith(next, publish);
      }
    });
    // A failed mutation leaves the snapshot intact and allows later commits.
    _pending = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  @override
  void dispose() {
    if (_owners > 1) {
      _owners--;
      return;
    }
    _disposed = true;
    super.dispose();
    final key = Platform.isWindows ? _file.path.toLowerCase() : _file.path;
    final opening = _openStores[key];
    unawaited(
      _pending.then((_) {
        if (identical(_openStores[key], opening)) _openStores.remove(key);
      }),
    );
  }
}
