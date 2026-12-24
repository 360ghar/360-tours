import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/capture_session_dtos.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/wire_enums.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/core/upload/upload_sweep.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/data/capture_upload_loader.dart';

import 'fakes.dart';
import 'support/cloud_api.dart';
import 'support/cloud_folder.dart';
import 'support/room_tour.dart';

void main() {
  late CloudFolder f;
  late UploadQueue queue;
  late CloudApi api;
  late InMemoryStore store;
  late LocalAssetRepository repo;
  late ScanAsset asset;
  String? owner;
  UploadQueue makeQueue() => UploadQueue(
    store,
    api,
    getAsset: repo.getAsset,
    saveAsset: repo.saveAsset,
    saveAssetMerged: (a, merge) =>
        repo.saveAssetMerged(a, merge, requireExisting: true),
    saveRoomMerged: (r, merge) =>
        repo.saveRoomMerged(r, merge, requireExisting: true),
    getRooms: repo.getRooms,
    saveRoom: repo.saveRoom,
    captureUploadLoader: captureUploadLoader(f.root),
    storage: api.storage,
    currentOwnerId: () => owner,
    connectivityChanges: const Stream.empty(),
  );

  setUp(() async {
    owner = 'owner';
    final root = Directory.systemTemp.createTempSync('capture-queue');
    addTearDown(() => root.deleteSync(recursive: true));
    f = CloudFolder(root)..prepare();
    api = CloudApi();
    store = InMemoryStore();
    repo = LocalAssetRepository(store, capturesRoot: root);
    asset = ScanAsset(
      id: f.id,
      ownerId: 'owner',
      name: 'Bedroom',
      propertyId: 42,
      status: AssetStatus.stitching,
      createdAt: DateTime.utc(2026),
      panoramaPath: f.preview,
      captureLogDir: f.dir.path,
    );
    await repo.saveAsset(asset);
    queue = makeQueue();
    addTearDown(() => queue.dispose());
  });
  Future<ScanAsset> current() async => (await repo.getAsset(asset.id))!;
  Future<Map<String, dynamic>> job() async =>
      (await store.readAll('upload_queue')).single;
  Future<void> run() async {
    await queue.enqueue(asset);
    await queue.pump();
  }

  Future<void> retry() async {
    await Future.wait([
      queue.retryRefinement(asset.id),
      queue.retryRefinement(asset.id),
    ]);
    await queue.pump();
  }

  test('a missing planned target cannot create a remote session', () async {
    f.write('cloud_meta', {...f.meta, 'target_count': 3});
    await run();
    expect(api.sent('createCaptureSession'), isEmpty);
    expect((await job())['csErrorCode'], 'LOG_UNREADABLE');
  });

  for (final derive in [false, true]) {
    test(
      'new capture, delivery derive=$derive, repeated save and no legacy upload',
      () async {
        api.derive = derive;
        await run();
        final saved = await current();
        expect(saved.status, AssetStatus.ready);
        expect(saved.panoramaPath, f.preview);
        expect(saved.published, isTrue);
        expect(saved.panoramaUrl, 'https://cdn.test/web');
        expect(saved.remoteTourId, 'tour');
        expect(saved.remoteSceneId, 'scene');
        expect(saved.cloudStitchFailed, isFalse);
        expect(saved.cloudStitchPending, isFalse);
        expect(api.storage.singles, ['k-0', 'k-1']);
        expect(
          api.calls,
          containsAllInOrder([
            'createCaptureSession',
            'createUploadTicket',
            'completeUpload',
            'addCaptureFrame',
            'createUploadTicket',
            'completeUpload',
            'addCaptureFrame',
            'completeCaptureSession',
            'job:stitch-cs-0',
            'job:delivery',
            'getTour',
            'setUnlisted',
            'publish:tour',
          ]),
        );
        expect(
          (api.sent('createCaptureSession').single.first
                  as CaptureSessionCreateBody)
              .propertyId,
          42,
        );
        expect(api.calls, isNot(contains('putCloudinary')));
        expect(jsonEncode(await job()), isNot(contains('signature=')));
        await run();
        expect(api.sent('createCaptureSession'), hasLength(1));
        expect(api.calls.where((s) => s.startsWith('publish')), hasLength(1));
      },
    );
  }

  test(
    'the local sharing decision is required even for a verified draft',
    () async {
      f.write('cloud_owner', {
        'schema': 'tours360.capture-owner/1',
        'owner_id': 'owner',
        'session_id': asset.id,
        'parent_id': null,
        'share_by_link': false,
      });
      await run();
      expect((await current()).remoteSceneId, 'scene');
      expect((await current()).published, isFalse);
      expect(api.calls, isNot(contains('setUnlisted')));
      expect(api.calls, isNot(contains('publish:tour')));
    },
  );

  test(
    'an existing tour is never published or changed to unlisted by a capture',
    () async {
      asset = asset.copyWith(remoteTourId: 'tour', remoteSceneId: 'old');
      await repo.saveAsset(asset);
      api.tourScenes.add(api.empty('old'));
      await run();
      final saved = await current();
      expect(saved.remoteSceneId, 'old');
      expect(saved.cloudStitchFailed, isFalse);
      expect(saved.published, isFalse);
      expect(api.replace, isTrue);
      expect(api.calls, isNot(contains('setUnlisted')));
      expect(api.calls, isNot(contains('publish:tour')));
    },
  );

  for (final stop in [
    'createCaptureSession',
    'createUploadTicket',
    'PUT',
    'completeUpload',
    'addCaptureFrame',
    'completeCaptureSession',
    'setUnlisted',
  ]) {
    test(
      'restart after $stop never borrows another account or duplicates a frame',
      () async {
        void interrupt(String step) {
          if (step == stop) owner = 'other';
        }

        api.after = interrupt;
        api.storage.onPut = (_) async => interrupt('PUT');
        await run();
        final paused = List.of(api.calls);
        await queue.dispose();
        queue = makeQueue();
        await queue.pump();
        expect(api.calls, paused);
        expect(await queue.watchJob(asset.id).first, isNull);
        owner = 'owner';
        api.after = null;
        api.storage.onPut = null;
        await queue.pump();
        expect((await current()).published, isTrue);
        expect(api.receipts, hasLength(1));
        expect(api.registered.values.single, hasLength(2));
        expect(api.storage.singles, hasLength(2));
        expect((await job())['step'], 'done');
        if (stop == 'addCaptureFrame') {
          expect(api.calls, contains('getCaptureSession'));
        }
      },
    );
  }

  for (final failure in [
    (402, 'QUOTA_EXCEEDED'),
    (400, 'CAPTURE_NOT_STITCHABLE'),
    (503, 'R2_NOT_CONFIGURED'),
    (404, 'UPLOAD_NOT_FOUND'),
    (409, 'UPLOAD_NOT_IN_STORAGE'),
  ]) {
    test('${failure.$2} keeps a ready local panorama', () async {
      api.completeError = ApiException(
        statusCode: failure.$1,
        code: failure.$2,
        message: 'private',
      );
      await run();
      expect((await job())['csErrorCode'], failure.$2);
      expect((await current()).cloudStitchFailed, isTrue);
      expect((await current()).status, AssetStatus.ready);
      expect((await current()).published, isFalse);
      expect(File(f.preview).existsSync(), isTrue);
      expect(jsonEncode(await job()), isNot(contains('private')));
    });
  }
  test(
    'only an explicit retry of a failed stitch starts a paid replacement',
    () async {
      api.stitchFailure = 'STITCH_QUALITY_FAILED';
      await run();
      expect((await job())['csErrorCode'], 'STITCH_QUALITY_FAILED');
      await queue.enqueue(await current());
      await queue.pump();
      expect(api.receipts, hasLength(1));
      api.after = (name) {
        if (name == 'createCaptureSession') api.stitchFailure = null;
      };
      await retry();
      expect(api.receipts, hasLength(2));
      expect(api.storage.singles, hasLength(2));
      expect(api.sent('createUploadTicket'), hasLength(2));
      final second =
          api.sent('createCaptureSession').last.first
              as CaptureSessionCreateBody;
      expect(second.tourId, 'tour');
      expect(second.location, isNull);
      final targets =
          api.sent('completeCaptureSession').last[1] as List<CaptureReplace>;
      expect(targets.single.sceneId, 'scene');
      expect(api.calls.where((s) => s == 'job:stitch-cs-0'), hasLength(2));
      expect((await current()).cloudStitchFailed, isFalse);
    },
  );
  test('a failed privacy job retries the original at zero credits', () async {
    api.imageFailure = 'PRIVACY_UNAVAILABLE';
    await run();
    expect((await current()).published, isFalse);
    expect((await job())['csErrorCode'], 'PRIVACY_UNAVAILABLE');
    api.after = (name) {
      if (name == 'preprocessScene') api.imageFailure = null;
    };
    await retry();
    expect(api.sent('preprocessScene').single, ['scene']);
    expect(api.receipts, hasLength(1));
    expect(api.calls, contains('job:retry-image'));
    expect((await current()).published, isTrue);
  });

  test(
    'a rejected image retry can resume polling without a new stitch',
    () async {
      api.imageFailure = 'PRIVACY_UNAVAILABLE';
      await run();
      api.after = (name) {
        if (name == 'preprocessScene') {
          throw const ApiException(
            statusCode: 503,
            code: 'R2_NOT_CONFIGURED',
            message: 'offline',
          );
        }
      };
      await retry();
      expect((await job())['lastStep'], 'csRetryImage');
      expect((await current()).published, isFalse);
      api.after = (name) {
        if (name == 'preprocessScene') api.imageFailure = null;
      };
      await retry();
      expect(api.sent('preprocessScene'), hasLength(2));
      expect(api.receipts, hasLength(1));
      expect(api.calls, contains('job:retry-image'));
      expect((await current()).published, isTrue);
      expect((await job())['step'], 'done');
    },
  );

  for (final stale in ['result', 'server', 'unchecked']) {
    test('$stale image cannot publish or trigger another charge', () async {
      if (stale == 'result') api.forcedImage = 'https://cdn.test/replaced';
      if (stale == 'server') api.imageFailure = 'SCENE_IMAGE_REPLACED';
      if (stale == 'unchecked') api.privacyChecked = false;
      await run();
      expect((await current()).published, isFalse);
      expect((await current()).cloudStitchFailed, isTrue);
      await retry();
      expect(api.receipts, hasLength(1));
      expect(api.calls, isNot(contains('publish:tour')));
    });
  }
  test(
    'timeout rechecks the existing jobs and sweep preserves the open chain',
    () async {
      api.processing = true;
      await run();
      expect((await current()).cloudStitchPending, isTrue);
      expect((await current()).status, AssetStatus.ready);
      await sweepStuckUploads(
        store: store,
        ownerId: 'owner',
        queue: queue,
        api: api,
      );
      final waiting = await job();
      expect(waiting['step'], 'csFollow');
      await store.upsert('upload_queue', {
        ...waiting,
        'csStartedAt': 0,
        'nextPollAt': 0,
      });
      await queue.pump();
      expect((await job())['csErrorCode'], 'TIMEOUT');
      api.processing = false;
      await retry();
      expect(api.receipts, hasLength(1));
      expect((await current()).published, isTrue);
    },
  );
  test('a backend 401 parks and resumes the same request', () async {
    api.completeError = const ApiException(statusCode: 401, message: 'expired');
    await run();
    expect((await job())['step'], 'waiting-auth');
    api.completeError = null;
    await queue.pump();
    expect(api.receipts, hasLength(1));
    expect((await current()).published, isTrue);
  });
  test('invalid log never starts a draft or sends the preview', () async {
    f.write('session', {});
    await run();
    expect(api.calls, isEmpty);
    expect((await job())['csErrorCode'], 'LOG_UNREADABLE');
    expect((await current()).status, AssetStatus.ready);
  });
  test('a pending removal blocks fresh capture work across restarts', () async {
    await repo.saveAsset(asset.copyWith(deletePending: true));
    await queue.enqueue(asset);
    await queue.pump();
    await queue.dispose();
    queue = makeQueue();
    await sweepStuckUploads(
      store: store,
      ownerId: 'owner',
      queue: queue,
      api: api,
    );
    await queue.pump();
    expect(api.calls, isEmpty);
    expect((await current()).deletePending, isTrue);
  });

  test('a deleted asset is not recreated by a late upload', () async {
    api.after = (method) async {
      if (method == 'completeUpload') await repo.deleteAsset(asset.id);
    };
    await run();
    expect(await repo.getAsset(asset.id), isNull);
    expect(await store.readAll('upload_queue'), isEmpty);
    expect(api.sent('addCaptureFrame'), isEmpty);
  });

  test(
    'a second guided room waits for main then clears the privacy hold',
    () async {
      final extra = CloudFolder(f.root, name: '67890');
      extra.log['session_id'] = extra.name;
      extra.prepare(parent: asset.id);
      final room = Room(
        id: extra.id,
        assetId: asset.id,
        name: 'Hall',
        panoramaPath: extra.preview,
      );
      await repo.saveRoom(room);
      await run();
      expect((await current()).published, isFalse);
      expect(api.calls, isNot(contains('publish:tour')));
      api.newSceneId = 'hall';
      await queue.enqueueRoom(await current(), room);
      await queue.pump();
      expect((await repo.getRooms(asset.id)).single.remoteSceneId, 'hall');
      expect((await current()).published, isTrue);
      expect(api.calls.where((s) => s == 'publish:tour'), hasLength(1));
      expect(api.calls.last, 'publish:tour');
      expect(api.calls.where((s) => s == 'getTour').length, lessThan(8));
    },
  );

  for (final scenario in [
    'cancel',
    'ready',
    'failed',
    'wrongTour',
    'wrongSession',
    'wrongRoom',
    'wrongScene',
    'wrongWaypoint',
    'main',
    'ownerChange',
    'pending',
  ]) {
    test(
      'room removal reconciles the session before deleting: $scenario',
      () async {
        final removed = <String>[];
        final terminal = scenario != 'cancel';
        final scene = scenario == 'main' ? 'main' : 'finished';
        final response = CaptureSessionDto(
          id: scenario == 'wrongSession' ? 'other' : 'session',
          tourId: scenario == 'wrongTour' ? 'other' : 'tour',
          status: switch (scenario) {
            'cancel' => CaptureSessionStatus.cancelled,
            'failed' => CaptureSessionStatus.failed,
            'pending' => CaptureSessionStatus.processing,
            _ => CaptureSessionStatus.ready,
          },
          createdTour: false,
          processing: CaptureProcessingDto([
            CaptureProcessingItemDto(
              roomId: scenario == 'wrongRoom' ? 'other' : 'living',
              waypointId: scenario == 'wrongWaypoint' ? 'other' : 'w0',
              sceneId: scenario == 'wrongScene' ? 'other' : scene,
              jobId: 'job',
              frameCount: 2,
              replaced: false,
              status: AIJobStatus.completed,
            ),
          ]),
        );
        repo = LocalAssetRepository(
          store,
          capturesRoot: f.root,
          currentOwnerId: () => owner,
          cancelRoomCapture: (session) async {
            expect(session, 'session');
            if (terminal) {
              throw const ApiException(statusCode: 400, message: 'Terminal');
            }
            return response;
          },
          readRoomCapture: (session) async {
            if (scenario == 'ownerChange') owner = 'other';
            return response;
          },
          readRoomTour: (id) => roomTour(id, main: 'main', target: 'finished'),
          remoteDeleteScene: (id) async => removed.add(id),
        );
        await repo.saveAsset(
          asset.copyWith(remoteTourId: 'tour', remoteSceneId: 'main'),
        );
        await repo.saveRoom(
          Room(id: 'living', assetId: asset.id, name: 'Living'),
        );
        await store.upsert('upload_queue', {
          'id': 'room-living',
          'assetId': asset.id,
          'roomId': 'living',
          'roomKey': 'living',
          'ownerId': 'owner',
          'tourId': 'tour',
          'sceneId': scene,
          'kind': 'room',
          'step': 'failed',
          'csSessionId': 'session',
        });
        if (['cancel', 'ready', 'failed'].contains(scenario)) {
          await repo.deleteRoom(asset.id, 'living');
          expect(removed, ['finished']);
          expect(await store.readAll('upload_queue'), isEmpty);
        } else {
          await expectLater(
            repo.deleteRoom(asset.id, 'living'),
            throwsA(anyOf(isA<StateError>(), isA<ApiException>())),
          );
          expect(removed, isEmpty);
          expect(await repo.getRooms(asset.id), hasLength(1));
          expect(await store.readAll('upload_queue'), hasLength(1));
        }
      },
    );
  }

  for (final mismatch in ['main', 'key', 'job', 'tour', 'missing']) {
    test(
      'a stale completed room never deletes a remote scene: $mismatch',
      () async {
        final removed = <String>[];
        repo = LocalAssetRepository(
          store,
          currentOwnerId: () => owner,
          readRoomTour: (id) => roomTour(
            mismatch == 'tour' ? 'other' : id,
            main: mismatch == 'main' ? 'finished' : 'main',
            target: mismatch == 'missing' ? 'other' : 'finished',
            source: mismatch == 'key' ? 'other' : 'original',
          ),
          remoteDeleteScene: (id) async => removed.add(id),
        );
        await repo.saveAsset(
          asset.copyWith(remoteTourId: 'tour', remoteSceneId: 'main'),
        );
        await repo.saveRoom(
          Room(
            id: 'living',
            assetId: asset.id,
            name: 'Living',
            remoteSceneId: 'finished',
          ),
        );
        await store.upsert('upload_queue', {
          'id': 'room-living',
          'assetId': asset.id,
          'roomId': 'living',
          'ownerId': 'owner',
          'tourId': 'tour',
          'sceneId': mismatch == 'job' ? 'other' : 'finished',
          'kind': 'room',
          'step': 'done',
          'privatePano': true,
          'originalKey': 'original',
        });
        await expectLater(
          repo.deleteRoom(asset.id, 'living'),
          throwsStateError,
        );
        expect(removed, isEmpty);
        expect(await repo.getRooms(asset.id), hasLength(1));
      },
    );
  }

  test('a repeated room save cannot authorize another paid attempt', () async {
    f.prepare(parent: 'parent');
    final parent = ScanAsset(
      id: 'parent',
      ownerId: 'owner',
      name: 'Home',
      status: AssetStatus.ready,
      createdAt: DateTime.utc(2026),
      remoteTourId: 'tour',
      remoteSceneId: 'main',
    );
    final room = Room(
      id: f.id,
      assetId: parent.id,
      name: 'Room',
      panoramaPath: f.preview,
    );
    api.tourScenes.add(api.empty('main'));
    await repo.saveAsset(parent);
    await repo.saveRoom(room);
    api.stitchFailure = 'STITCH_QUALITY_FAILED';
    await queue.enqueueRoom(parent, room);
    await queue.pump();
    await queue.enqueueRoom(parent, room);
    await queue.retry(parent.id);
    await queue.pump();
    expect(api.receipts, hasLength(1));
    api.after = (name) {
      if (name == 'createCaptureSession') api.stitchFailure = null;
    };
    await queue.retryRoomRefinement(parent.id, room.id);
    await queue.pump();
    expect(api.receipts, hasLength(1));
    await queue.retryRoomRefinement(parent.id, room.id, paidConsent: true);
    await queue.pump();
    expect(api.receipts, hasLength(2));
    expect(api.storage.singles, hasLength(2));
    expect((await repo.getRooms(parent.id)).single.status, 'ready');
  });

  for (final choice in ['add', 'replace', 'delete']) {
    test(
      'room $choice preserves the parent, concurrent edits and visibility',
      () async {
        f.prepare(parent: 'parent');
        asset = ScanAsset(
          id: 'parent',
          ownerId: 'owner',
          name: 'Tour',
          remoteTourId: 'tour',
          remoteSceneId: 'main',
          published: true,
          status: AssetStatus.ready,
          createdAt: DateTime.utc(2026),
        );
        await repo.saveAsset(asset);
        final room = Room(
          id: f.id,
          assetId: asset.id,
          name: 'Bedroom',
          panoramaPath: f.preview,
          remoteSceneId: choice == 'replace' ? 'old' : null,
        );
        api.tourScenes.add(api.empty('main'));
        if (choice == 'replace') api.tourScenes.add(api.empty('old'));
        await repo.saveRoom(room);
        api.after = (method) async {
          if (method == 'completeCaptureSession') {
            if (choice == 'delete') {
              await repo.deleteRoom(asset.id, room.id);
            } else {
              await repo.saveRoom(room.copyWith(name: 'Renamed'));
            }
          }
        };
        await queue.enqueueRoom(asset, room);
        await queue.pump();
        expect(api.calls, isNot(contains('setUnlisted')));
        expect(api.calls, isNot(contains('publish:tour')));
        final saved = await repo.getRooms(asset.id);
        if (choice == 'delete') {
          expect(saved, isEmpty);
          expect(api.calls, isNot(contains('job:delivery')));
          return;
        }
        expect(saved.single.name, 'Renamed');
        expect(saved.single.status, 'ready');
        expect(
          saved.single.remoteSceneId,
          choice == 'replace' ? 'old' : 'scene',
        );
        expect((await current()).remoteSceneId, 'main');
        final create =
            api.sent('createCaptureSession').single.first
                as CaptureSessionCreateBody;
        expect(create.location, isNull);
        expect(create.tourId, 'tour');
        expect(api.replace, choice == 'replace');
      },
    );
  }
}
