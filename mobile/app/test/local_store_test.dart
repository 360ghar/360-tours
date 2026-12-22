import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tours360_test');
    store = LocalStore(dir);
  });

  tearDown(() => dir.delete(recursive: true));

  test('upsert / readAll / delete round-trip', () async {
    await store.upsert('things', {'id': 'a', 'v': 1});
    await store.upsert('things', {'id': 'b', 'v': 2});
    await store.upsert('things', {'id': 'a', 'v': 3}); // update
    final all = await store.readAll('things');
    expect(all.length, 2);
    expect(all.firstWhere((e) => e['id'] == 'a')['v'], 3);
    await store.delete('things', 'a');
    expect((await store.readAll('things')).length, 1);
  });

  test('survives a fresh instance (persisted to disk)', () async {
    await store.upsert('things', {'id': 'a', 'v': 1});
    final fresh = LocalStore(dir);
    final all = await fresh.readAll('things');
    expect(all.single['v'], 1);
  });

  test('corrupt file resets instead of crashing', () async {
    await File('${dir.path}/bad.json').writeAsString('{not json');
    expect(await store.readAll('bad'), isEmpty);
  });

  test('wrong-shape JSON (top-level object) is quarantined and reads empty',
      () async {
    await File('${dir.path}/assets.json')
        .writeAsString('{"id": "not-a-list"}');
    expect(await store.readAll('assets'), isEmpty);
    expect(
      dir.listSync().map((e) => e.path).where((p) => p.contains('.corrupt-')),
      isNotEmpty,
    );
  });

  test('valid JSON list with non-object entries is quarantined', () async {
    await File('${dir.path}/upload_queue.json')
        .writeAsString('[1, 2, "three"]');
    expect(await store.readAll('upload_queue'), isEmpty);
    expect(
      dir.listSync().map((e) => e.path).where((p) => p.contains('.corrupt-')),
      isNotEmpty,
    );
  });

  test('assets and upload_queue both recover after wrong-shape quarantine',
      () async {
    await File('${dir.path}/assets.json').writeAsString('{"bad": true}');
    await File('${dir.path}/upload_queue.json').writeAsString('[[1], [2]]');
    expect(await store.readAll('assets'), isEmpty);
    expect(await store.readAll('upload_queue'), isEmpty);
    await store.upsert('assets', {'id': 'a1'});
    await store.upsert('upload_queue', {'id': 'j1'});
    expect((await store.readAll('assets')).single['id'], 'a1');
    expect((await store.readAll('upload_queue')).single['id'], 'j1');
  });

  test('watch survives wrong-shape JSON without an unhandled error', () async {
    await File('${dir.path}/assets.json').writeAsString('{"nope": 1}');
    final first = await store.watch('assets').first;
    expect(first, isEmpty);
  });

  test('watch emits current contents then updates', () async {
    await store.upsert('things', {'id': 'a'});
    final emissions = <int>[];
    final sub = store.watch('things').listen((l) => emissions.add(l.length));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await store.upsert('things', {'id': 'b'});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(emissions, [1, 2]);
    await sub.cancel();
  });

  test('concurrent upserts to the same collection do not lose updates',
      () async {
    await Future.wait([
      store.upsert('things', {'id': 'a', 'v': 1}),
      store.upsert('things', {'id': 'b', 'v': 2}),
    ]);
    final all = await store.readAll('things');
    expect(all.length, 2);
    expect(all.map((e) => e['id']).toSet(), {'a', 'b'});
  });

  group('LocalAssetRepository', () {
    late LocalAssetRepository repo;

    setUp(() => repo = LocalAssetRepository(store));

    ScanAsset asset(String id, {String owner = 'u1'}) => ScanAsset(
          id: id,
          ownerId: owner,
          name: 'Room $id',
          createdAt: DateTime(2026, 7, 23),
        );

    test('save / get / delete asset with rooms', () async {
      await repo.saveAsset(asset('a1'));
      await repo.saveRoom(const Room(id: 'r1', assetId: 'a1', name: 'Kitchen'));
      expect((await repo.getAsset('a1'))!.name, 'Room a1');
      expect((await repo.getRooms('a1')).single.name, 'Kitchen');
      await repo.deleteAsset('a1');
      expect(await repo.getAsset('a1'), isNull);
      expect(await repo.getRooms('a1'), isEmpty);
    });

    test('a merged save keeps the fields of an upload write in flight '
        '(review R5, R6)', () async {
      await repo.saveAsset(asset('a1'));
      const room = Room(id: 'r1', assetId: 'a1', name: 'Kitchen');
      await repo.saveRoom(room);
      // The upload step writes; its file write is still in progress when
      // the merged saves start.
      final uploadRoom = repo.saveRoom(
        room.copyWith(remoteSceneId: 'scene-1', status: 'ready'),
      );
      final uploadAsset = repo.saveAsset(
        asset('a1').copyWith(remoteTourId: 'tour-1', remoteSceneId: 'scene-0'),
      );
      final merged = repo.saveRoomMerged(
        room.copyWith(name: 'Fresh'),
        (stored) => stored.copyWith(name: 'Kitchen 2'),
      );
      final mergedAsset = repo.saveAssetMerged(
        asset('a1').copyWith(name: 'Fresh'),
        (stored) => stored.copyWith(name: 'Hall'),
      );
      await Future.wait([uploadRoom, uploadAsset]);

      final r = await merged;
      expect(r.remoteSceneId, 'scene-1');
      expect(r.name, 'Kitchen 2');
      final stored = (await repo.getRooms('a1')).single;
      expect(stored.remoteSceneId, 'scene-1');
      expect(stored.status, 'ready');
      expect(stored.name, 'Kitchen 2');
      final a = await mergedAsset;
      expect(a.remoteTourId, 'tour-1');
      final storedAsset = (await repo.getAsset('a1'))!;
      expect(storedAsset.remoteTourId, 'tour-1');
      expect(storedAsset.remoteSceneId, 'scene-0');
      expect(storedAsset.name, 'Hall');

      // With nothing stored, the save writes the given record.
      final fresh = await repo.saveRoomMerged(
        const Room(id: 'r2', assetId: 'a1', name: 'New'),
        (stored) => throw StateError('nothing is stored'),
      );
      expect(fresh.name, 'New');
      expect(await repo.getRooms('a1'), hasLength(2));
    });

    test('watchAssets filters by owner and sorts newest first', () async {
      await repo.saveAsset(asset('a1'));
      await repo.saveAsset(ScanAsset(
        id: 'a2',
        ownerId: 'u1',
        name: 'Newer',
        createdAt: DateTime(2026, 7, 24),
      ));
      await repo.saveAsset(asset('other', owner: 'u2'));
      final list = await repo.watchAssets('u1').first;
      expect(list.map((a) => a.id), ['a2', 'a1']);
    });

    test('model JSON round-trips including new fields', () {
      final a = ScanAsset(
        id: 'x',
        ownerId: 'u',
        name: 'n',
        createdAt: DateTime(2026, 1, 1),
        remoteTourId: 'tour-1',
        shareCode: 'abc123',
        propertyId: 42,
        frameOrientations: const [
          FrameOrientation(yaw: 10, pitch: -5, roll: 1),
        ],
      );
      final back = ScanAsset.fromJson(a.toJson());
      expect(back.remoteTourId, 'tour-1');
      expect(back.shareCode, 'abc123');
      expect(back.frameOrientations.single.pitch, -5);
      expect(back.propertyId, 42);
      // copyWith keeps the link, so a status change never drops it.
      expect(back.copyWith(status: AssetStatus.ready).propertyId, 42);

      const room = Room(
          id: 'r', assetId: 'x', name: 'R', remoteSceneId: 'scene-9');
      expect(Room.fromJson(room.toJson()).remoteSceneId, 'scene-9');

    });
  });
}
