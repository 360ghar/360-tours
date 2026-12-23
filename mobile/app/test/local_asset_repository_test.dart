import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/local_store.dart';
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

  test('delete waits for a create and shares the pending request', () async {
    final calls = <String>[];
    late LocalAssetRepository repository;
    repository = LocalAssetRepository(
      store,
      currentOwnerId: () => 'u1',
      waitForUpload: () async {
        expect((await repository.getAsset('a1'))?.deletePending, isTrue);
        await store.upsert('upload_queue', {
          'id': 'intake-a1',
          'kind': 'intake',
          'ownerId': 'u1',
          'assetId': 'a1',
          'tourId': 'created',
        });
      },
      remoteDelete: (asset) async => calls.add(asset.remoteTourId!),
    );
    await repository.saveAsset(guidedAsset(session('124').path));
    await Future.wait([
      repository.deleteAsset('a1'),
      repository.deleteAsset('a1'),
    ]);
    expect(calls, ['created']);
    expect(await repository.getAsset('a1'), isNull);
    expect(await store.readAll('upload_queue'), isEmpty);
  });

  for (final fromQueue in [true, false]) {
    for (final gone in [true, false]) {
      test(
        'an offline delete survives restart, queued=$fromQueue gone=$gone',
        () async {
          var owner = 'u1';
          final calls = <String>[];
          final dir = session('2000');
          final asset = guidedAsset(dir.path).copyWith(
            remoteTourId: fromQueue ? null : 'remote',
            published: true,
          );
          final first = LocalAssetRepository(
            store,
            capturesRoot: captures,
            currentOwnerId: () => owner,
            remoteDelete: (asset) async {
              calls.add(asset.remoteTourId!);
              throw const ApiException(statusCode: 503, message: 'Unavailable');
            },
          );
          await first.saveAsset(asset);
          await store.upsert('upload_queue', {
            'id': 'a1',
            'ownerId': 'u1',
            'assetId': 'a1',
            'kind': 'asset',
            'step': 'csFollow',
            'tourId': 'remote',
          });
          await expectLater(
            first.deleteAsset('a1'),
            throwsA(isA<ApiException>()),
          );
          await first.saveAsset(asset.copyWith(name: 'Late upload'));
          final saved = await first.getAsset('a1');
          expect(saved?.deletePending, isTrue);
          expect(saved?.canViewTour, isFalse);
          expect(dir.existsSync(), isTrue);
          expect(await store.readAll('upload_queue'), hasLength(1));
          final next = LocalAssetRepository(
            store,
            capturesRoot: captures,
            currentOwnerId: () => owner,
            remoteDelete: (asset) async {
              calls.add(asset.remoteTourId!);
              if (gone) {
                throw const ApiException(statusCode: 404, message: 'Gone');
              }
            },
          );
          owner = 'other';
          await next.retryPendingDeletes(owner);
          await next.retryPendingDeletes('u1');
          expect(calls, ['remote']);
          expect(await next.getAsset('a1'), isNotNull);
          owner = 'u1';
          await next.retryPendingDeletes(owner);
          expect(calls, ['remote', 'remote']);
          expect(await next.getAsset('a1'), isNull);
          expect(dir.existsSync(), isFalse);
          expect(await store.readAll('upload_queue'), isEmpty);
        },
      );
    }
  }

  test(
    'a stale receipt for a different account cannot select a remote tour',
    () async {
      final removed = <String>[];
      final repository = LocalAssetRepository(
        store,
        currentOwnerId: () => 'u1',
        remoteDelete: (asset) async => removed.add(asset.remoteTourId!),
      );
      await repository.saveAsset(guidedAsset(session('123').path));
      await store.upsert('upload_queue', {
        'id': 'a1',
        'kind': 'asset',
        'ownerId': 'u2',
        'assetId': 'a1',
        'step': 'done',
        'tourId': 'foreign',
      });
      await repository.deleteAsset('a1');
      expect(removed, isEmpty);
      expect((await store.readAll('upload_queue')).single['ownerId'], 'u2');
    },
  );

  test('ownerless receipts are preserved and invalid owned tour IDs keep deletion pending', () async {
    final removed = <String>[];
    final repository = LocalAssetRepository(
      store,
      currentOwnerId: () => 'u1',
      remoteDelete: (asset) async => removed.add(asset.remoteTourId!),
    );
    await repository.saveAsset(guidedAsset(session('123').path));
    await store.upsert('upload_queue', {'id': 'unknown', 'assetId': 'a1'});
    await store.upsert('upload_queue', {
      'id': 'a1',
      'kind': 'asset',
      'assetId': 'a1',
      'ownerId': 'u1',
      'tourId': 42,
    });
    await expectLater(repository.deleteAsset('a1'), throwsStateError);
    expect((await repository.getAsset('a1'))!.deletePending, isTrue);
    expect(await store.readAll('upload_queue'), hasLength(2));
    expect(removed, isEmpty);
    await store.delete('upload_queue', 'a1');
    await repository.retryPendingDeletes('u1');
    expect((await store.readAll('upload_queue')).single['id'], 'unknown');
  });

  test('rooms with a corrupt upload status are quarantined', () async {
    final store = LocalStore(docs);
    final repository = LocalAssetRepository(store);
    await store.upsert(
      'rooms',
      const Room(
        id: 'r',
        assetId: 'a1',
        name: 'Room',
        status: 'future',
      ).toJson(),
    );
    expect(await repository.getRooms('a1'), isEmpty);
    expect(await store.readAll('rooms_quarantine'), hasLength(1));
  });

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
    final asset = guidedAsset(logDir.path)
        .copyWith(captureLogDir: '${captures.path}/1000/..');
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
