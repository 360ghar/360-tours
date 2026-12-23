import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';

import 'support/guided_capture_harness.dart';

/// Guided capture results, re-shoot in the same plugin session, save and
/// upload (ExecPlan `ws1-m1-1-capture-ux.md`, Validation C1). No camera.

CaptureLog readLog(GuidedHarness h) =>
    decodeCaptureLog(File('${h.s.sessionDir}/session.json').readAsStringSync());

/// Shoots the first four open targets, with a fast turn after each.
Future<void> shootFour(GuidedHarness h) async {
  for (var i = 0; i < 4; i++) {
    await h.holdOn(h.s.currentTarget!);
    await h.wobble();
  }
}

/// Four frames, an early finish and an accepted result: phase `naming`.
Future<void> captureToNaming(GuidedHarness h) async {
  await shootFour(h);
  await h.c.finish();
  expect(h.s.phase, GuidedPhase.results);
  await h.c.acceptResults();
  expect(h.s.phase, GuidedPhase.naming);
}

void main() {
  late GuidedHarness h;

  tearDown(() => h.dispose());

  test('a weak target is shot again in the same session; the save makes a '
      'stitching tour with captureLogDir and queues its upload', () async {
    h = GuidedHarness();
    h.stitch.weakTargets = [3];
    await h.start(propertyId: 42);
    await h.shootAll();
    expect(h.s.phase, GuidedPhase.results);
    final total = h.s.total;
    expect(h.s.frames, hasLength(total));
    expect(h.s.report!.weakTargets, [3]);
    expect(h.s.reshootTargets, [3]);
    expect(h.api.running, isTrue);

    final old = h.s.frames.firstWhere((f) => f.targetIndex == 3);
    final nextIndex = (await h.sessions.loadGuided())!.nextFrameIndex;
    expect(nextIndex, total);

    // Re-shoot: same plugin session, no new start and no new lock.
    h.stitch.weakTargets = const [];
    h.c.reshootWeak();
    expect(h.s.phase, GuidedPhase.aiming);
    expect(h.s.reshooting, isTrue);
    expect(h.s.targetIndex, 3);
    await h.holdOn(h.s.currentTarget!, maxPoses: 40);
    await h.settle();

    expect(h.api.started, hasLength(1));
    expect(h.api.lockCalls, hasLength(1));
    expect(h.api.stopCalls, 0);
    // The new frame replaces the old one; the old files are gone.
    final fresh = h.s.frames.firstWhere((f) => f.targetIndex == 3);
    expect(fresh.frameIndex, nextIndex);
    expect(h.s.frames, hasLength(total));
    expect(File(old.framePath).existsSync(), isFalse);
    expect(File(old.previewPath).existsSync(), isFalse);
    expect(File(fresh.framePath).existsSync(), isTrue);
    expect(File(fresh.previewPath).existsSync(), isTrue);
    // session.json: capture order, the re-shot frame last, index gap at 3.
    final log = readLog(h);
    expect(log.frames, hasLength(total));
    expect(log.frames.last.index, nextIndex);
    expect(log.frames.last.target!.index, 3);
    expect(log.frames.map((f) => f.index), isNot(contains(old.frameIndex)));
    final record = (await h.sessions.loadGuided())!;
    expect(record.frameByTarget[3], nextIndex);
    // The stitch ran again on the new preview.
    expect(h.s.phase, GuidedPhase.results);
    expect(h.s.reshooting, isFalse);
    expect(h.s.reshootTargets, isEmpty);
    expect(h.stitch.calls, hasLength(2));
    expect(
      h.stitch.calls.last.firstWhere((i) => i.targetIndex == 3).imagePath,
      fresh.previewPath,
    );

    await h.c.acceptResults();
    expect(h.api.stopCalls, 1);
    final id = await h.c.save(
      '  ',
      'user-1',
      defaultName: 'Untitled tour',
      propertyId: 42,
    );

    expect(id, record.sessionId);
    expect(h.s.phase, GuidedPhase.idle);
    expect(h.s.savedAssetId, id);
    final asset = (await h.assets.getAsset(id!))!;
    expect(asset.name, 'Untitled tour');
    expect(asset.ownerId, 'user-1');
    expect(asset.status, AssetStatus.stitching);
    expect(asset.captureLogDir, record.sessionDir);
    expect(asset.propertyId, 42);
    expect(asset.panoramaPath, '${record.sessionDir}/stitch/panorama.jpg');
    expect(asset.thumbnailPath, '${record.sessionDir}/stitch/thumb.jpg');
    // Frame lists in target order, parallel.
    expect(asset.frameTargetIndices, [for (var i = 0; i < total; i++) i]);
    expect(asset.framePaths, hasLength(total));
    expect(asset.framePaths[3], fresh.framePath);
    expect(asset.frameLowQuality, everyElement(isFalse));
    final plan = h.s.plan!;
    for (var i = 0; i < total - 1; i++) {
      final o = asset.frameOrientations[i];
      expect(o.pitch, closeTo(plan.targets[i].pitchDeg, 1));
      expect(o.roll, 0);
    }
    expect(asset.captureFrameCount, total);
    expect(asset.capturePlanTargetCount, total);
    expect(asset.captureSkippedCount, 0);
    expect(asset.captureLowQualityCount, 0);
    expect(asset.captureCoveragePercent, closeTo(97, 1e-9));
    expect(asset.captureExposureScore, 80);
    expect(asset.captureSharpnessScore, 70);
    expect(asset.captureHFovDeg, plan.profile.hFovDeg);
    expect(asset.captureVFovDeg, plan.profile.vFovDeg);
    // Upload queued, record cleared last, files kept.
    expect(h.enqueued.single.id, id);
    expect(await h.sessions.loadGuided(), isNull);
    expect(File('${record.sessionDir}/session.json').existsSync(), isTrue);
    expect(File(fresh.framePath).existsSync(), isTrue);
  });

  test('a failed session.json write keeps the files of the replaced frame '
      '(review F7)', () async {
    h = GuidedHarness();
    h.stitch.weakTargets = [3];
    await h.start();
    await h.shootAll();
    final old = h.s.frames.firstWhere((f) => f.targetIndex == 3);
    // The next write of session.json cannot replace a folder.
    final json = File('${h.s.sessionDir}/session.json')..deleteSync();
    File('${json.path}/keep').createSync(recursive: true);

    h.stitch.weakTargets = const [];
    h.c.reshootWeak();
    await h.holdOn(h.s.currentTarget!, maxPoses: 40);
    await h.settle();

    expect(
      Directory(json.path).existsSync(),
      isTrue,
      reason: 'the write failed',
    );
    expect(File(old.framePath).existsSync(), isTrue);
    expect(File(old.previewPath).existsSync(), isTrue);
  });

  test('a skipped re-shoot keeps the old frame', () async {
    h = GuidedHarness();
    h.stitch.weakTargets = [1];
    await h.start();
    await shootFour(h);
    await h.c.finish();
    final old = h.s.frames.firstWhere((f) => f.targetIndex == 1);
    expect(h.s.reshootTargets, contains(1));

    h.c.reshootWeak();
    expect(h.s.targetIndex, 1);
    h.c.skipTarget();
    // Target 1 still has its frame, so it is not counted as skipped.
    expect(h.s.skippedTargets, isNot(contains(1)));
    await h.c.finish();
    await h.settle();
    expect(
      h.s.frames.firstWhere((f) => f.targetIndex == 1).framePath,
      old.framePath,
    );
    expect(File(old.framePath).existsSync(), isTrue);
    expect(h.api.started, hasLength(1));
  });

  test('a room capture saves a room and queues the room upload', () async {
    h = GuidedHarness();
    final parent = ScanAsset(
      id: 'tour-1',
      ownerId: 'user-1',
      name: 'Flat',
      status: AssetStatus.ready,
      createdAt: DateTime.utc(2026, 12, 1),
      remoteTourId: 'remote-tour-1',
    );
    await h.assets.saveAsset(parent);
    await h.start(intoAssetId: parent.id);
    final record = (await h.sessions.loadGuided())!;
    expect(record.intoAssetId, parent.id);
    await captureToNaming(h);

    final id = await h.c.save(
      'Kitchen',
      'user-1',
      defaultName: 'Untitled room',
    );

    expect(id, parent.id);
    final (queuedAsset, room) = h.queue.rooms.single;
    expect(queuedAsset.id, parent.id);
    expect(room.id, record.sessionId);
    expect(room.assetId, parent.id);
    expect(room.name, 'Kitchen');
    expect(room.panoramaPath, '${record.sessionDir}/stitch/panorama.jpg');
    expect(await h.assets.getRooms(parent.id), hasLength(1));
    // No new tour.
    expect(h.enqueued, isEmpty);
    expect(await h.store.readAll('assets'), hasLength(1));
    expect(await h.sessions.loadGuided(), isNull);
  });

  test('a save retry after a failed record clear keeps the uploaded room '
      '(review R4)', () async {
    h = GuidedHarness();
    final parent = ScanAsset(
      id: 'tour-1',
      ownerId: 'user-1',
      name: 'Flat',
      status: AssetStatus.ready,
      createdAt: DateTime.utc(2026, 12, 1),
      remoteTourId: 'remote-tour-1',
    );
    await h.assets.saveAsset(parent);
    await h.start(intoAssetId: parent.id);
    await captureToNaming(h);
    h.store.refuseDelete = (_, id) =>
        id.startsWith(CaptureSessionStore.activeGuidedId);

    final first = await h.c.save('Kitchen', 'user-1', defaultName: 'Untitled');
    expect(first, isNull);
    expect(h.s.error, GuidedError.saveFailed);
    // The queued upload goes on and ends: the scene exists remotely.
    final queued = (await h.assets.getRooms(parent.id)).single;
    await h.assets.saveRoom(
      queued.copyWith(remoteSceneId: 'scene-1', status: 'ready'),
    );
    h.store.refuseDelete = null;

    final id = await h.c.save('Kitchen', 'user-1', defaultName: 'Untitled');
    expect(id, parent.id);
    final room = (await h.assets.getRooms(parent.id)).single;
    expect(room.remoteSceneId, 'scene-1');
    expect(room.status, 'ready');
    // With the scene id, `enqueueRoom` marks the job done: no new upload.
    expect(h.queue.rooms.last.$2.remoteSceneId, 'scene-1');
    expect(await h.sessions.loadGuided(), isNull);
  });

  test('a save retry after a failed record clear keeps the uploaded tour '
      '(review R4)', () async {
    h = GuidedHarness();
    await h.start();
    await captureToNaming(h);
    h.store.refuseDelete = (_, id) =>
        id.startsWith(CaptureSessionStore.activeGuidedId);

    final first = await h.c.save('Hall', 'user-1', defaultName: 'Untitled');
    expect(first, isNull);
    expect(h.s.error, GuidedError.saveFailed);
    // The queued upload goes on and ends: the tour and scene exist.
    final queued = h.enqueued.single;
    await h.assets.saveAsset(
      queued.copyWith(
        status: AssetStatus.ready,
        remoteTourId: 'remote-tour-1',
        remoteSceneId: 'scene-1',
        shareCode: 'abc123',
        published: true,
      ),
    );
    h.store.refuseDelete = null;

    final id = await h.c.save('Hall', 'user-1', defaultName: 'Untitled');
    expect(id, queued.id);
    final asset = (await h.assets.getAsset(queued.id))!;
    expect(asset.remoteTourId, 'remote-tour-1');
    expect(asset.remoteSceneId, 'scene-1');
    expect(asset.shareCode, 'abc123');
    expect(asset.status, AssetStatus.ready);
    expect(h.enqueued.last.remoteSceneId, 'scene-1');
    expect(await h.sessions.loadGuided(), isNull);
  });

  test('the room upload ends while the retry saves: the retry keeps the '
      'scene and queues no second upload (review R6)', () async {
    h = GuidedHarness();
    final parent = ScanAsset(
      id: 'tour-1',
      ownerId: 'user-1',
      name: 'Flat',
      status: AssetStatus.ready,
      createdAt: DateTime.utc(2026, 12, 1),
      remoteTourId: 'remote-tour-1',
    );
    await h.assets.saveAsset(parent);
    await h.start(intoAssetId: parent.id);
    await captureToNaming(h);
    h.store.refuseDelete = (_, id) =>
        id.startsWith(CaptureSessionStore.activeGuidedId);
    expect(await h.c.save('Kitchen', 'user-1', defaultName: 'U'), isNull);
    h.store.refuseDelete = null;
    final queued = (await h.assets.getRooms(parent.id)).single;
    // The upload step writes the room after the retry reads it.
    h.store.beforeNextWrite['rooms'] = () => h.assets.saveRoom(
      queued.copyWith(remoteSceneId: 'scene-1', status: 'ready'),
    );

    expect(await h.c.save('Kitchen', 'user-1', defaultName: 'U'), parent.id);
    final room = (await h.assets.getRooms(parent.id)).single;
    expect(room.remoteSceneId, 'scene-1');
    expect(room.status, 'ready');
    expect(h.queue.rooms.last.$2.remoteSceneId, 'scene-1');
  });

  test('the tour upload ends while the retry saves: the retry keeps the '
      'remote ids (review R5)', () async {
    h = GuidedHarness();
    await h.start();
    await captureToNaming(h);
    h.store.refuseDelete = (_, id) =>
        id.startsWith(CaptureSessionStore.activeGuidedId);
    expect(await h.c.save('Hall', 'user-1', defaultName: 'U'), isNull);
    h.store.refuseDelete = null;
    final queued = h.enqueued.single;
    // The upload step writes the asset after the retry reads it.
    h.store.beforeNextWrite['assets'] = () => h.assets.saveAsset(
      queued.copyWith(
        status: AssetStatus.ready,
        remoteTourId: 'remote-tour-1',
        remoteSceneId: 'scene-1',
      ),
    );

    expect(await h.c.save('Hall', 'user-1', defaultName: 'U'), queued.id);
    final asset = (await h.assets.getAsset(queued.id))!;
    expect(asset.remoteTourId, 'remote-tour-1');
    expect(asset.remoteSceneId, 'scene-1');
    expect(asset.status, AssetStatus.ready);
    expect(h.enqueued.last.remoteTourId, 'remote-tour-1');
  });

  for (final collection in ['assets', 'rooms']) {
    test(
      'R8 a failed $collection merge read keeps the capture retryable',
      () async {
        h = GuidedHarness();
        final room = collection == 'rooms';
        if (room) {
          await h.assets.saveAsset(
            ScanAsset(
              id: 'parent',
              ownerId: 'user-1',
              name: 'Flat',
              createdAt: DateTime.utc(2026),
            ),
          );
        }
        await h.start(intoAssetId: room ? 'parent' : null);
        await captureToNaming(h);
        final sessionId = (await h.sessions.loadGuided())!.sessionId;
        Future<String?> save() =>
            h.c.save('Kitchen', 'user-1', defaultName: 'Untitled');

        h.store.readErrors[collection] = const FileSystemException(
          'unreadable',
        );
        expect(await save(), isNull);
        expect(h.s.phase, GuidedPhase.error);
        expect(h.s.error, GuidedError.saveFailed);
        expect((await h.sessions.loadGuided())!.sessionId, sessionId);
        expect(h.enqueued, isEmpty);
        expect(h.queue.rooms, isEmpty);

        h.store.readErrors.remove(collection);
        expect(await h.store.readAll(collection), isEmpty);
        expect(await save(), room ? 'parent' : sessionId);
        expect((await h.store.readAll(collection)).single['id'], sessionId);
        expect(h.enqueued, hasLength(room ? 0 : 1));
        expect(h.queue.rooms, hasLength(room ? 1 : 0));
        expect(await h.sessions.loadGuided(), isNull);
      },
    );
  }

  test('a failed save keeps the record; the retry writes one asset', () async {
    h = GuidedHarness();
    await h.start();
    await captureToNaming(h);
    h.enqueueErrors.add(StateError('queue is down'));

    final first = await h.c.save('Hall', 'user-1', defaultName: 'Untitled');
    expect(first, isNull);
    expect(h.s.phase, GuidedPhase.error);
    expect(h.s.error, GuidedError.saveFailed);
    expect(await h.sessions.loadGuided(), isNotNull);

    final id = await h.c.save('Hall', 'user-1', defaultName: 'Untitled');
    expect(id, isNotNull);
    expect(await h.store.readAll('assets'), hasLength(1));
    expect(h.enqueued.single.id, id);
    expect(await h.sessions.loadGuided(), isNull);
  });

  test('a room for a deleted tour fails to save and changes nothing', () async {
    h = GuidedHarness();
    await h.start(intoAssetId: 'gone');
    await captureToNaming(h);

    final id = await h.c.save('Kitchen', 'user-1', defaultName: 'Untitled');
    expect(id, isNull);
    expect(h.s.error, GuidedError.saveFailed);
    expect(h.queue.rooms, isEmpty);
    expect(await h.store.readAll('rooms'), isEmpty);
    expect(await h.sessions.loadGuided(), isNotNull);
  });
}
