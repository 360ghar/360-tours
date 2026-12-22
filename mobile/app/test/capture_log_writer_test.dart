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

  /// The entry names of [dir], sorted.
  List<String> names(Directory dir) =>
      dir.listSync().map((e) => e.path.split('/').last).toList()..sort();

  test('writes session.json with the encoder bytes', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    final file = await writeSessionJson(_emptyLog(), dir);
    expect(file.path, '${dir.path}/session.json');
    expect(file.readAsStringSync(), encodeCaptureLog(_emptyLog()));
  });

  test('a write replaces the file and never rewrites it in place; no '
      'temporary file stays', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    await writeSessionJson(_emptyLog(), dir);
    // A handle on the old file. A truncate-and-write in place would change
    // the bytes behind it; a rename leaves the old file whole.
    final old = File('${dir.path}/session.json').openSync();
    addTearDown(old.closeSync);
    final next = CaptureLog(
      sessionId: 's1-next',
      createdAt: DateTime.utc(2026, 12, 17),
      mode: CaptureLogMode.arkitMain,
      device: _emptyLog().device,
      frames: const [],
    );
    final file = await writeSessionJson(next, dir);
    expect(file.path, '${dir.path}/session.json');
    expect(file.readAsStringSync(), encodeCaptureLog(next));
    expect(names(dir), ['session.json']);
    final oldBytes = old.readSync(old.lengthSync());
    expect(String.fromCharCodes(oldBytes), encodeCaptureLog(_emptyLog()));
  });

  test('an interrupted write keeps the last good session.json', () async {
    // A kill during a write leaves a half-written temporary file; the
    // rename never ran, so session.json still holds the last good log.
    final dir = Directory('${root.path}/s1')..createSync();
    await writeSessionJson(_emptyLog(), dir);
    final stale = File('${dir.path}/session.json.0.tmp')
      ..writeAsStringSync('{"version": 1, "sess');
    expect(
      decodeCaptureLog(
        File('${dir.path}/session.json').readAsStringSync(),
      ).sessionId,
      's1',
    );

    // The next write still works, and the zip skips the stale file.
    await writeSessionJson(_emptyLog(), dir);
    expect(
      File('${dir.path}/session.json').readAsStringSync(),
      encodeCaptureLog(_emptyLog()),
    );
    expect(stale.existsSync(), isTrue);
    final zip = await zipSession(dir);
    final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync());
    expect(archive.files.map((f) => f.name).toList(), ['session.json']);
  });

  test('a failed rename deletes its temporary file', () async {
    // A folder at session.json makes the rename fail.
    final blocked = Directory('${root.path}/s2')..createSync();
    Directory('${blocked.path}/session.json').createSync();
    await expectLater(
      writeSessionJson(_emptyLog(), blocked),
      throwsA(isA<FileSystemException>()),
    );
    expect(names(blocked), ['session.json']);
  });

  test('a failed write keeps the old log of the same folder '
      '(review F38)', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    await writeSessionJson(_emptyLog(), dir);
    // A read-only folder: the temporary file cannot be created.
    Process.runSync('chmod', ['555', dir.path]);
    addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
    final next = CaptureLog(
      sessionId: 's1-next',
      createdAt: DateTime.utc(2026, 12, 17),
      mode: _emptyLog().mode,
      device: _emptyLog().device,
      frames: const [],
    );
    await expectLater(
      writeSessionJson(next, dir),
      throwsA(isA<FileSystemException>()),
    );
    expect(names(dir), ['session.json']);
    expect(
      File('${dir.path}/session.json').readAsStringSync(),
      encodeCaptureLog(_emptyLog()),
    );
  });

  test('a failed zip leaves no zip and no temporary file '
      '(review F45)', () async {
    final dir = Directory('${root.path}/s1')..createSync();
    Directory('${dir.path}/frames').createSync();
    File('${dir.path}/frames/0000.jpg').writeAsBytesSync([3]);
    // A frame that cannot be read makes addFile fail.
    final locked = File('${dir.path}/frames/0001.jpg')..writeAsBytesSync([1]);
    Process.runSync('chmod', ['000', locked.path]);
    addTearDown(() => Process.runSync('chmod', ['644', locked.path]));
    await writeSessionJson(_emptyLog(), dir);

    await expectLater(zipSession(dir), throwsA(isA<FileSystemException>()));
    expect(names(root), ['s1']);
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
