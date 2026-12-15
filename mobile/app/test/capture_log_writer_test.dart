import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/data/capture_log_writer.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';

CaptureLog _emptyLog() => CaptureLog(
  sessionId: 's1',
  createdAt: DateTime.utc(2026, 12, 16),
  mode: CaptureLogMode.arkitMain,
  device: const CaptureLogDevice(
    platform: 'ios',
    model: 'iPhone16,1',
    osVersion: '26.5',
    appVersion: '1.0.0+1',
  ),
  frames: const [],
);

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('capture_log_writer'));
  tearDown(() => root.deleteSync(recursive: true));

  test('writes session.json with the encoder bytes', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    final file = await writeSessionJson(_emptyLog(), dir);
    expect(file.path, '${dir.path}/session.json');
    expect(file.readAsStringSync(), encodeCaptureLog(_emptyLog()));
  });

  test('zips session.json and frames at the archive root', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    Directory('${dir.path}/frames').createSync();
    File('${dir.path}/frames/0001.jpg').writeAsBytesSync([1, 2]);
    File('${dir.path}/frames/0000.jpg').writeAsBytesSync([3]);
    File('${dir.path}/frames/notes.txt').writeAsStringSync('ignored');
    File('${dir.path}/stray.bin').writeAsBytesSync([9]);
    await writeSessionJson(_emptyLog(), dir);

    final zip = await zipSession(dir);
    expect(zip.path, '${root.path}/s1.zip');
    final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync());
    expect(archive.files.map((f) => f.name).toList(), [
      'session.json',
      'frames/0000.jpg',
      'frames/0001.jpg',
    ]);
    expect(archive.findFile('frames/0001.jpg')!.content, [1, 2]);
  });

  test('refuses a folder without session.json', () async {
    final dir = Directory('${root.path}/s2')..createSync();
    expect(() => zipSession(dir), throwsStateError);
  });
}
