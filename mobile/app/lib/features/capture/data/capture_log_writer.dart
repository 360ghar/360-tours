import 'dart:io';

import 'package:archive/archive_io.dart';

import '../domain/capture_log.dart';

/// Writes `<sessionDir>/session.json` (capture log v1) and returns the file.
Future<File> writeSessionJson(CaptureLog log, Directory sessionDir) async {
  final file = File('${sessionDir.path}/session.json');
  return file.writeAsString(encodeCaptureLog(log), flush: true);
}

/// Zips `session.json` and `frames/*.jpg` of [sessionDir] into
/// `<sessionDir>.zip` (a sibling, so the zip never contains itself) and
/// returns the zip. Entries sit at the archive root and are stored without
/// compression: JPEG does not compress further. Files stream from disk, so
/// 12 MP frames never sit in memory together.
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
  final encoder = ZipFileEncoder()
    ..create(zipPath, level: ZipFileEncoder.store);
  try {
    await encoder.addFile(session, 'session.json');
    for (final frame in frames) {
      await encoder.addFile(frame, 'frames/${frame.uri.pathSegments.last}');
    }
  } finally {
    await encoder.close();
  }
  return File(zipPath);
}
