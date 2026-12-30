import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/core/upload/upload_sweep.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/domain/stitch_pipeline.dart';

import 'fakes.dart';

void main() {
  test(
    'a room whose stitch fails is marked failed, a deleted one stays gone',
    () async {
      final dir = await Directory.systemTemp.createTemp('stitch_pipeline_test');
      final assets = FakeAssetRepository();
      final queue = UploadQueue(
        InMemoryStore(),
        FakeBackendApi(),
        getAsset: assets.getAsset,
        saveAsset: assets.saveAsset,
        connectivityChanges: const Stream.empty(),
      );
      addTearDown(() async {
        await queue.dispose();
        await dir.delete(recursive: true);
      });
      Future<void> stitchMissingFrame(Room room) =>
          const StitchPipeline().stitchRoomAndUpload(
            assets,
            queue,
            room.assetId,
            room,
            ['${dir.path}/missing.jpg'],
            [const FrameOrientation(yaw: 0, pitch: 0)],
            dir.path,
            preferDevice: false,
          );

      const kept = Room(id: 'kept', assetId: 'a', name: 'Kitchen');
      await assets.saveRoom(kept);
      await stitchMissingFrame(kept);
      await stitchMissingFrame(
        const Room(id: 'deleted', assetId: 'a', name: 'Hall'),
      );

      final room = (await assets.getRooms('a')).single;
      expect(room.id, 'kept');
      expect(room.status, 'failed');
      expect(room.lastError, isNotEmpty);
    },
  );

  group('a storage error after a good stitch', () {
    late Directory dir;
    late InMemoryStore store;
    late LocalAssetRepository assets;
    late UploadQueue queue;
    late List<String> frames;
    const poses = [
      FrameOrientation(yaw: 0, pitch: 0),
      FrameOrientation(yaw: 120, pitch: 0),
      FrameOrientation(yaw: 240, pitch: 0),
    ];
    final asset = ScanAsset(
      id: 'a',
      ownerId: 'u1',
      name: 'Flat',
      status: AssetStatus.stitching,
      createdAt: DateTime(2026),
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('stitch_pipeline_test');
      store = InMemoryStore();
      queue = UploadQueue(
        store,
        FakeBackendApi(),
        getAsset: (id) => assets.getAsset(id),
        saveAsset: (a) => assets.saveAsset(a),
        connectivityChanges: const Stream.empty(),
      );
      assets = LocalAssetRepository(store, enqueue: queue.enqueue);
      frames = [
        for (var i = 0; i < poses.length; i++)
          (File('${dir.path}/$i.jpg')..writeAsBytesSync(
                img.encodeJpg(
                  img.fill(
                    img.Image(width: 160, height: 200),
                    color: img.ColorRgb8(60 * i, 120, 200),
                  ),
                ),
              ))
              .path,
      ];
      store.readErrors['upload_queue'] = const FileSystemException('busy');
    });
    tearDown(() async {
      await queue.dispose();
      await dir.delete(recursive: true);
    });

    /// The jobs after the next start of the app, when storage works again.
    Future<List<Object?>> jobsAfterRestart() async {
      store.readErrors.clear();
      await sweepStuckUploads(store: store, ownerId: 'u1', queue: queue);
      return [for (final j in await store.readAll('upload_queue')) j['id']];
    }

    test('leaves the room to the next start', () async {
      await assets.saveAsset(asset.copyWith(status: AssetStatus.ready));
      const room = Room(id: 'r', assetId: 'a', name: 'Kitchen');
      await assets.saveRoom(room);
      await const StitchPipeline().stitchRoomAndUpload(
        assets,
        queue,
        'a',
        room,
        frames,
        poses,
        dir.path,
        preferDevice: false,
      );

      final saved = (await assets.getRooms('a')).single;
      expect(File(saved.panoramaPath!).existsSync(), isTrue);
      expect(saved.status, isNull);
      expect(await jobsAfterRestart(), contains('room-r'));
    });

    test('leaves the asset to the next start', () async {
      final captured = asset.copyWith(
        framePaths: frames,
        frameOrientations: poses,
      );
      await assets.saveAsset(captured);
      await const StitchPipeline().stitchAndUpload(
        assets,
        captured,
        dir.path,
        preferDevice: false,
      );

      final saved = (await assets.getAsset('a'))!;
      expect(saved.panoramaPath, isNotNull);
      expect(File(saved.panoramaPath!).existsSync(), isTrue);
      expect(saved.status, isNot(AssetStatus.failed));
      expect(await jobsAfterRestart(), ['a']);
    });
  });
}
