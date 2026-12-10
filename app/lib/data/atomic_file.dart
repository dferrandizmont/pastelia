import 'dart:async';
import 'dart:io';

/// Writes and flushes a sibling temporary file before publishing it by rename.
/// Returns false when [canPublish] declines the rename.
Future<bool> writeAtomically(
  File destination,
  List<int> bytes, {
  FutureOr<bool> Function()? canPublish,
}) async {
  await destination.parent.create(recursive: true);
  final staging = await destination.parent.createTemp('.pastelia-');
  final file = File.fromUri(staging.uri.resolve('pending'));
  try {
    await file.writeAsBytes(bytes, flush: true);
    final allowed = canPublish?.call();
    final canRename = allowed is Future<bool> ? await allowed : allowed;
    if (canRename == false) return false;
    await file.rename(destination.path);
    return true;
  } finally {
    try {
      await staging.delete(recursive: true);
    } on FileSystemException {
      // The rename may already have committed successfully.
    }
  }
}
