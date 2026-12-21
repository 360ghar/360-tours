import 'dart:io';

import 'package:archive/archive_io.dart';

import '../domain/capture_log.dart';

/// Makes each temporary file name of [writeSessionJson] unique in this
/// process, so two writes never share one temporary file.
var _tmpSeq = 0;

/// Writes `<sessionDir>/session.json` (capture log v1) and returns the file.
///
/// The write is atomic: the bytes go to a temporary file
/// (`session.json.<n>.tmp`) that is flushed to disk, and a rename then
/// replaces `session.json`. A kill during the write leaves the last good
/// `session.json` (guided resume decodes it) and, at most, a stale
/// temporary file. [zipSession] skips temporary files, and the folder
/// delete removes them.
Future<File> writeSessionJson(CaptureLog log, Directory sessionDir) async {
  final path = '${sessionDir.path}/session.json';
  final tmp = File('$path.${_tmpSeq++}.tmp');
  try {
    await tmp.writeAsString(encodeCaptureLog(log), flush: true);
    return await tmp.rename(path);
  } on Object {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } on FileSystemException {
        // Best effort: the stale file does not change session.json.
      }
    }
    rethrow;
  }
}

/// Zips `session.json` and `frames/*.jpg` of [sessionDir] into
/// `<sessionDir>.zip` (a sibling, so the zip never contains itself) and
/// returns the zip. Entries sit at the archive root and are stored without
/// compression: JPEG does not compress further. Files stream from disk, so
/// 12 MP frames never sit in memory together. The archive is written to
/// `<sessionDir>.zip.tmp` and renamed when it is complete: a failure
/// deletes the temporary file and leaves no partial zip.
Future<File> zipSession(Directory sessionDir) async {
  final session = File('${sessionDir.path}/session.json');
  if (!session.existsSync()) {
    throw StateError('session.json is missing in ${sessionDir.path}');
  }
  final framesDir = Directory('${sessionDir.path}/frames');
  final frames = framesDir.existsSync()
      ? (framesDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.jpg'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];

  final zipPath = '${sessionDir.path}.zip';
  final tmp = File('$zipPath.tmp');
  final encoder = ZipFileEncoder()
    ..create(tmp.path, level: ZipFileEncoder.store);
  try {
    try {
      await encoder.addFile(session, 'session.json');
      for (final frame in frames) {
        await encoder.addFile(frame, 'frames/${frame.uri.pathSegments.last}');
      }
    } finally {
      await encoder.close();
    }
    return await tmp.rename(zipPath);
  } on Object {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } on FileSystemException {
        // Best effort: a stale .tmp is never shared.
      }
    }
    rethrow;
  }
}
