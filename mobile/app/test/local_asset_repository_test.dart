import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';

import 'fakes.dart';

/// `deleteAsset` and capture folders (ExecPlan `ws1-m1-1-capture-ux.md`,
/// Validation C2): folders go only under an explicit captures root.
void main() {
  late Directory docs;
  late Directory captures;
  late InMemoryStore store;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('asset_repo');
    captures = Directory('${docs.path}/captures')..createSync();
    store = InMemoryStore();
  });

  tearDown(() => docs.deleteSync(recursive: true));

  /// A session folder with one frame and one preview.
  Directory session(String name, {Directory? under}) {
    final d = Directory('${(under ?? captures).path}/$name');
    for (final f in ['frames/0000.jpg', 'preview/0000.jpg', 'session.json']) {
      File('${d.path}/$f')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
    }
    return d;
  }

  File file(String path) => File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync([1]);

  ScanAsset guidedAsset(String logDir) => ScanAsset(
    id: 'a1',
    ownerId: 'u1',
    name: 'Tour',
    status: AssetStatus.ready,
    createdAt: DateTime(2026, 12, 17),
    panoramaPath: '$logDir/stitch/panorama.jpg',
    thumbnailPath: '$logDir/stitch/thumb.jpg',
    framePaths: ['$logDir/frames/0000.jpg'],
    captureLogDir: logDir,
  );

  /// Saves [asset], a guided room (its own session folder) and a legacy
  /// room (a panorama next to its frames). Returns both room panoramas.
  Future<(File guidedRoomPano, File legacyRoomPano)> saveWithRooms(
    LocalAssetRepository repo,
    ScanAsset asset,
  ) async {
    file(asset.panoramaPath!);
    file(asset.thumbnailPath!);
    await repo.saveAsset(asset);
    final guidedRoom = session('2000');
    final guidedPano = file('${guidedRoom.path}/stitch/panorama.jpg');
    final legacyDir = Directory('${captures.path}/3000');
    file('${legacyDir.path}/frame_0.jpg');
    final legacyPano = file('${legacyDir.path}/panorama.jpg');
    await repo.saveRoom(
      Room(
        id: 'r1',
        assetId: 'a1',
        name: 'Hall',
        panoramaPath: guidedPano.path,
      ),
    );
    await repo.saveRoom(
      Room(
        id: 'r2',
        assetId: 'a1',
        name: 'Bath',
        panoramaPath: legacyPano.path,
      ),
    );
    return (guidedPano, legacyPano);
  }

  test('with capturesRoot: the session folder, the room panoramas and a '
      'guided room folder go', () async {
    final repo = LocalAssetRepository(store, capturesRoot: captures);
    final logDir = session('1000');
    final (guidedPano, legacyPano) = await saveWithRooms(
      repo,
      guidedAsset(logDir.path),
    );

    await repo.deleteAsset('a1');

    expect(logDir.existsSync(), isFalse);
    expect(guidedPano.parent.parent.existsSync(), isFalse);
    expect(legacyPano.existsSync(), isFalse);
    // A legacy room panorama lies next to its frames: only the file goes.
    expect(File('${captures.path}/3000/frame_0.jpg').existsSync(), isTrue);
    expect(captures.existsSync(), isTrue);
    expect(await store.readAll('assets'), isEmpty);
    expect(await store.readAll('rooms'), isEmpty);
  });

  test('a captureLogDir outside the captures root stays', () async {
    final repo = LocalAssetRepository(store, capturesRoot: captures);
    final outside = session('1000', under: docs);
    await repo.saveAsset(guidedAsset(outside.path));

    await repo.deleteAsset('a1');

    expect(outside.existsSync(), isTrue);
    // The files the asset names still go.
    expect(File('${outside.path}/frames/0000.jpg').existsSync(), isFalse);
    expect(File('${outside.path}/session.json').existsSync(), isTrue);
  });

  test('a captureLogDir with .. that points at the root stays', () async {
    final repo = LocalAssetRepository(store, capturesRoot: captures);
    final logDir = session('1000');
    final asset = guidedAsset(
      logDir.path,
    ).copyWith(captureLogDir: '${captures.path}/1000/..');
    await repo.saveAsset(asset);

    await repo.deleteAsset('a1');

    expect(captures.existsSync(), isTrue);
    expect(File('${logDir.path}/session.json').existsSync(), isTrue);
  });

  test('without capturesRoot no folder is deleted', () async {
    final repo = LocalAssetRepository(store);
    final logDir = session('1000');
    final (guidedPano, legacyPano) = await saveWithRooms(
      repo,
      guidedAsset(logDir.path),
    );

    await repo.deleteAsset('a1');

    expect(logDir.existsSync(), isTrue);
    expect(File('${logDir.path}/session.json').existsSync(), isTrue);
    expect(guidedPano.parent.parent.existsSync(), isTrue);
    // Files are still deleted one by one.
    expect(File('${logDir.path}/frames/0000.jpg').existsSync(), isFalse);
    expect(guidedPano.existsSync(), isFalse);
    expect(legacyPano.existsSync(), isFalse);
  });
}
