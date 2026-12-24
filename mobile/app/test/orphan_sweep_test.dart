import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/domain/capture_session.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/presentation/capture_recovery.dart';

/// The startup orphan sweep (`sweepOrphanedCaptures`) with real folders
/// under a temp documents folder. Folder names are epoch-ms creation times;
/// `1000` and `2000` are older than the 24 h grace period.
void main() {
  late Directory docs;
  late LocalStore store;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('orphan_sweep');
    store = LocalStore(docs);
  });

  tearDown(() => docs.deleteSync(recursive: true));

  String file(String path) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);
    return path;
  }

  bool exists(String path) =>
      FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

  String captures(String name) => '${docs.path}/captures/$name';

  test('the starting captures directory cannot be a symbolic link', () async {
    final outside = Directory('${docs.path}/outside')..createSync();
    final frame = file('${outside.path}/1000/frame.jpg');
    Link('${docs.path}/captures').createSync(outside.path);
    await sweepOrphanedCaptures(store: store, docsDir: docs);
    expect(exists(frame), isTrue);
  });

  test('an unowned old folder goes', () async {
    file('${captures('2000')}/frame_0.jpg');

    await sweepOrphanedCaptures(store: store, docsDir: docs);

    expect(exists(captures('2000')), isFalse);
  });

  test('the frames of a resumable legacy session stay (review F10)', () async {
    final frame = file('${captures('1000')}/frame_0.jpg');
    file('${captures('2000')}/frame_0.jpg');
    await CaptureSessionStore(store).save(
      CaptureSession(
        id: 'legacy',
        createdAt: DateTime(2026, 12, 1),
        profile: CameraProfile.fallbackWide,
        targetIndex: 1,
        frames: [
          CapturedFrameRecord(
            targetIndex: 0,
            path: frame,
            orientation: const FrameOrientation(yaw: 0, pitch: 0),
          ),
        ],
      ),
    );

    await sweepOrphanedCaptures(store: store, docsDir: docs);

    expect(exists(frame), isTrue);
    expect(exists(captures('2000')), isFalse);
  });

  test('a legacy record that does not parse still keeps its frames', () async {
    final frame = file('${captures('1000')}/frame_0.jpg');
    await store.upsert('capture_sessions', {
      'id': 'active',
      'frames': [
        {'path': frame, 'orientation': 'not a map'},
      ],
    });
    expect(await CaptureSessionStore(store).load(), isNull);

    await sweepOrphanedCaptures(store: store, docsDir: docs);

    expect(exists(frame), isTrue);
  });

  for (final collection in [
    'assets',
    'rooms',
    'assets_quarantine',
    'rooms_quarantine',
    'capture_sessions',
  ]) {
    test(
      'a set-aside $collection file keeps every folder (review F9)',
      () async {
        file('${captures('2000')}/frame_0.jpg');
        file('${docs.path}/$collection.json.corrupt-1765880000000');

        await sweepOrphanedCaptures(store: store, docsDir: docs);

        expect(exists(captures('2000')), isTrue);
      },
    );
  }
}
