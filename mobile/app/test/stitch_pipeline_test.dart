import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/upload/upload_queue.dart';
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
}
