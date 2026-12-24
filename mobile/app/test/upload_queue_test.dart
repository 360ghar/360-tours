import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/core/upload/upload_queue.dart';

import 'support/panorama_api.dart';

void main() {
  late Directory dir;
  late LocalStore store;
  late PanoramaApi api;
  late Map<String, ScanAsset> assets;
  late List<Room> rooms;
  late UploadQueue queue;
  late bool saveAssetThrowsOnce;

  ScanAsset makeAsset(
    String id, {
    String? panoPath,
    String? tourId,
    int? propertyId,
  }) => ScanAsset(
    id: id,
    ownerId: 'u1',
    name: 'Room $id',
    status: AssetStatus.stitching,
    createdAt: DateTime(2026, 7, 23),
    panoramaPath: panoPath,
    remoteTourId: tourId,
    propertyId: propertyId,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('queue_test');
    store = LocalStore(dir);
    api = PanoramaApi();
    assets = {};
    rooms = [];
    saveAssetThrowsOnce = false;
    queue = UploadQueue(
      store,
      api,
      storage: api.storage,
      getAsset: (id) async => assets[id],
      saveAsset: (a) async {
        if (saveAssetThrowsOnce) {
          saveAssetThrowsOnce = false;
          throw StateError('asset store unavailable');
        }
        assets[a.id] = a;
      },
      getRooms: (assetId) async =>
          rooms.where((r) => r.assetId == assetId).toList(),
      saveRoom: (r) async {
        rooms.removeWhere((x) => x.id == r.id);
        rooms.add(r);
      },
      connectivityChanges: const Stream.empty(),
    );
  });

  tearDown(() async {
    await queue.dispose();
    await dir.delete(recursive: true);
  });

  Future<void> wake() async {
    final row = (await store.readAll('upload_queue')).single;
    await store.upsert('upload_queue', {...row, 'nextRetryAt': 0});
    await queue.pump();
  }

  Future<String> writePano() async {
    final f = File('${dir.path}/pano.jpg');
    await f.writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);
    return f.path;
  }

  test('full pipeline runs in order and marks the asset ready', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    await queue.enqueue(assets['a1']!);
    await queue.pump();

    expect(api.calls, [
      'createTour',
      'createUploadTicket',
      'completeUpload',
      'scenesFromUploads',
      'poll:job:k-0',
      'getTour',
      'publish:tour',
    ]);
    final done = assets['a1']!;
    expect(done.status, AssetStatus.ready);
    expect(done.remoteTourId, 'tour');
    expect(done.shareCode, 'abc12');
    expect(done.panoramaUrl, 'https://cdn.test/k-0');
  });

  test(
    'recovers from a failed step without duplicating earlier ones',
    () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.failPublishOnce = true;

      await queue.enqueue(assets['a1']!);
      await queue.pump();
      await wake();

      expect(
        api.calls.where((c) => c == 'createTour').length,
        1,
        reason: 'must not create a duplicate tour on retry',
      );
      expect(
        api.calls.where((c) => c == 'createUploadTicket').length,
        1,
        reason: 'earlier steps must not repeat',
      );
      expect(api.calls.where((c) => c.startsWith('publish')).length, 1);
      expect(assets['a1']!.status, AssetStatus.ready);
    },
  );

  test('deleted asset drops its queued job', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    await queue.enqueue(assets['a1']!);
    assets.remove('a1');
    await queue.pump();
    expect(api.calls, isEmpty);
  });

  test('room job waits for the tour, then uploads a scene', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    rooms.add(
      Room(id: 'r1', assetId: 'a1', name: 'Kitchen', panoramaPath: pano),
    );

    // Queue the room BEFORE the asset has a tour: it must not starve the
    // asset job that unblocks it.
    await queue.enqueueRoom(assets['a1']!, rooms.first);
    await queue.enqueue(assets['a1']!);
    await queue.pump();

    // The main scene is created first, so the server orders it first.
    expect(api.calls.where((c) => c.startsWith('scenesFromUploads')).length, 2);
    expect(assets['a1']!.remoteSceneId, 'scene-k-0');
    expect(rooms.single.remoteSceneId, 'scene-k-1');
    expect(
      api.calls,
      containsAllInOrder(['poll:job:k-0', 'poll:job:k-1', 'publish:tour']),
    );
    expect(rooms.single.panoramaUrl, isNotNull);
    expect(rooms.single.status, 'ready');
  });

  test(
    'a terminally failed room job marks the room failed with the error',
    () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
      rooms.add(
        Room(
          id: 'r1',
          assetId: 'a1',
          name: 'Kitchen',
          panoramaPath: pano,
          status: 'uploading',
        ),
      );
      api.errors['k-0'] = 'PROCESSING_FAILED';
      await queue.enqueueRoom(assets['a1']!, rooms.first);
      for (var i = 0; i < 8; i++) {
        await queue.pump();
      }
      expect(rooms.single.status, 'failed');
      expect(rooms.single.lastError, contains('PROCESSING_FAILED'));
      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'failed');
      expect(job['attempts'], 0);
    },
  );

  test('enqueue with an existing tour resumes with a private ticket, never re-creates it', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
    await queue.enqueue(assets['a1']!);
    await queue.pump();
    expect(api.calls.where((c) => c == 'createTour'), isEmpty);
    expect(api.calls.first, 'createUploadTicket');
    expect(assets['a1']!.status, AssetStatus.ready);
  });

  test(
    'auth-expired failures hold the job instead of burning attempts',
    () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.failWithAuth = true;
      await queue.enqueue(assets['a1']!);
      await queue.pump();

      final held = (await store.readAll('upload_queue')).single;
      expect(held['step'], 'waiting-auth');
      expect(
        held['attempts'],
        0,
        reason: 'auth holds must not consume retry attempts',
      );
      expect(held['lastError'], contains('Session expired'));
      expect(assets['a1']!.status, AssetStatus.stitching);

      // Session restored: the next pump resumes the job to completion.
      api.failWithAuth = false;
      await queue.pump();
      expect(assets['a1']!.status, AssetStatus.ready);
    },
  );

  test('a permanently expired session eventually fails the job', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    api.failWithAuth = true; // never recovers
    await queue.enqueue(assets['a1']!);

    // Every pump releases the held job, it 401s again and is re-held. Without
    // a bound on the holds this loops forever and the UI is stuck on
    // "Uploading…" with no retry, no delete and no error.
    for (var i = 0; i < 10; i++) {
      await queue.pump();
    }

    final job = (await store.readAll('upload_queue')).single;
    expect(job['step'], 'failed');
    expect(job['lastError'], contains('Session expired'));
    expect(assets['a1']!.status, AssetStatus.failed);
  });

  test('a failure after createTour never creates a second tour', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    // POST /tours succeeds, then persisting the id throws — the job is left on
    // the createTour step with its tourId already recorded.
    saveAssetThrowsOnce = true;

    await queue.enqueue(assets['a1']!);
    await queue.pump(); // createTour succeeds, save throws → backoff
    await wake();

    expect(
      api.calls.where((c) => c == 'createTour').length,
      1,
      reason: 'the backoff retry must not POST /tours again',
    );
    expect(assets['a1']!.status, AssetStatus.ready);
  });

  test(
    're-enqueuing an already-uploaded room does not duplicate the scene',
    () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
      rooms.add(
        Room(
          id: 'r1',
          assetId: 'a1',
          name: 'Kitchen',
          panoramaPath: pano,
          remoteSceneId: 'scene-9',
          status: 'ready',
        ),
      );

      await queue.enqueueRoom(assets['a1']!, rooms.first);
      await queue.pump();

      expect(
        api.calls.where((c) => c.startsWith('scenesFromUploads')),
        isEmpty,
        reason: 'the room already has a scene; retry must be a no-op',
      );
      expect(rooms.single.remoteSceneId, 'scene-9');
    },
  );

  test('an asset without a panorama fails with a readable message', () async {
    assets['a1'] = makeAsset('a1'); // no panorama path
    await queue.enqueue(assets['a1']!);
    for (var i = 0; i < 8; i++) {
      await queue.pump();
    }
    expect(assets['a1']!.status, AssetStatus.failed);
    final job = (await store.readAll('upload_queue')).single;
    expect(job['step'], 'failed');
    expect(job['lastError'], contains('panorama file is missing'));
    expect(job['lastError'], contains('re-capture'));
  });

  test('watchJob emits the job map for the asset', () async {
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    final seen = <Map<String, dynamic>?>[];
    final sub = queue.watchJob('a1').listen(seen.add);
    await queue.enqueue(assets['a1']!);
    await queue.pump();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(seen, isNotEmpty);
    expect(seen.last?['assetId'], 'a1');
    expect(seen.last?['step'], 'done');
    await sub.cancel();
  });

  // ---- Pass A: contract rules ------------------------------------------------

  Future<List<String>> writeFrames(int n) async => [
    for (var i = 0; i < n; i++)
      (File(
        '${dir.path}/frame_$i.jpg',
      )..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9])).path,
  ];

  Map<String, dynamic> doneJob({
    required String sceneId,
    bool cloudStitch = false,
    List<String> frameUrls = const [],
    int missingFrames = 0,
  }) => {
    'id': 'a1',
    'kind': 'asset',
    'assetId': 'a1',
    'step': 'done',
    'tourId': 'tour',
    'sceneId': sceneId,
    'cloudStitch': cloudStitch,
    'frameUrls': frameUrls,
    'missingFrames': missingFrames,
    'attempts': 0,
  };

  test('a completed private job is not published twice', () async {
    assets['a1'] = makeAsset('a1', panoPath: await writePano());
    await queue.enqueue(assets['a1']!);
    await queue.pump();
    await queue.enqueue(assets['a1']!);
    await queue.pump();
    expect(api.calls.where((c) => c == 'publish:tour'), hasLength(1));
    expect(api.storage.singles, ['k-0']);
  });

  for (final step in [
    'uploadFrames',
    'requestStitch',
    'awaitStitch',
    'publish',
  ]) {
    test('legacy $step cannot expose unprocessed scenes or frames', () async {
      assets['a1'] = makeAsset(
        'a1',
        tourId: 'tour',
        panoPath: await writePano(),
      ).copyWith(remoteSceneId: 'old', framePaths: await writeFrames(2));
      await store.upsert(
        'upload_queue',
        doneJob(sceneId: 'old', cloudStitch: true)..['step'] = step,
      );
      await queue.pump();
      expect(api.calls, ['getTour']);
      expect(assets['a1']!.status, AssetStatus.failed);
      expect(assets['a1']!.published, isFalse);
    });
  }
  group('guided capture', () {
    test('a finished guided job cannot republish on retry', () async {
      final pano = await writePano();
      assets['a1'] = ScanAsset(
        id: 'a1',
        ownerId: 'u1',
        name: 'Room a1',
        status: AssetStatus.pendingCloudStitch,
        createdAt: DateTime(2026, 7, 23),
        panoramaPath: pano,
        framePaths: await writeFrames(2),
        remoteTourId: 'tour',
        captureLogDir: '${dir.path}/captures/1',
      );
      await store.upsert(
        'upload_queue',
        doneJob(
          sceneId: 'scene-9',
          cloudStitch: true,
          frameUrls: [
            'https://res.cloudinary.com/a',
            'https://res.cloudinary.com/b',
          ],
        ),
      );
      await queue.enqueue(assets['a1']!);
      await queue.pump();

      expect(api.calls, isEmpty);
      expect(api.calls.where((c) => c.startsWith('requestStitch')), isEmpty);
      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'awaitingCaptureSession');
      expect(job['cloudStitch'], isFalse);
      expect(assets['a1']!.status, AssetStatus.ready);
    });

    for (final step in [
      'createTour',
      'presign',
      'putCloudinary',
      'confirm',
      'createScene',
      'publish',
      'uploadFrames',
      'requestStitch',
      'awaitStitch',
      'waiting-auth',
    ]) {
      test(
        'a stored guided job at $step is held without sending previews or frames '
        '(review F51)',
        () async {
          final pano = await writePano();
          assets['a1'] = ScanAsset(
            id: 'a1',
            ownerId: 'u1',
            name: 'Room a1',
            status: AssetStatus.pendingCloudStitch,
            createdAt: DateTime(2026, 7, 23),
            panoramaPath: pano,
            framePaths: await writeFrames(2),
            remoteTourId: 'tour',
            remoteSceneId: 'scene-9',
            captureLogDir: '${dir.path}/captures/1',
          );
          // Written by an older build; the pump reads it with no enqueue.
          await store.upsert('upload_queue', {
            ...doneJob(
              sceneId: 'scene-9',
              cloudStitch: true,
              frameUrls: [
                'https://res.cloudinary.com/a',
                'https://res.cloudinary.com/b',
              ],
            ),
            'step': step,
            'frameIndex': 0,
            'panoramaUrl': 'https://old.invalid/raw',
            'presigned': {'url': 'https://old.invalid/temporary'},
            'stitchJobId': 'outstanding-legacy-job',
          });
          await queue.pump();

          expect(api.calls, isEmpty);
          final job = (await store.readAll('upload_queue')).single;
          expect(job['step'], 'awaitingCaptureSession');
          expect(job['sceneId'], 'scene-9');
          expect(job['stitchJobId'], 'outstanding-legacy-job');
          expect(job['presigned'], isNull);
          expect(job['panoramaUrl'], isNull);
          expect(job['frameUrls'], isNull);
          expect(job['cloudStitch'], isFalse);
          expect(assets['a1']!.status, AssetStatus.ready);
        },
      );
    }

    test('a new guided job never asks for the cloud stitch', () async {
      final pano = await writePano();
      assets['a1'] = ScanAsset(
        id: 'a1',
        ownerId: 'u1',
        name: 'Room a1',
        status: AssetStatus.pendingCloudStitch,
        createdAt: DateTime(2026, 7, 23),
        panoramaPath: pano,
        framePaths: await writeFrames(2),
        captureLogDir: '${dir.path}/captures/1',
      );
      await queue.enqueue(assets['a1']!);
      expect(
        (await store.readAll('upload_queue')).single['cloudStitch'],
        isFalse,
      );
      await queue.pump();

      expect(api.calls, isEmpty);
      expect(assets['a1']!.published, isFalse);
      expect(
        assets['a1']!.framePaths.every((path) => File(path).existsSync()),
        isTrue,
      );
      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'awaitingCaptureSession');
      expect(job['cloudStitch'], isFalse);
      expect(assets['a1']!.status, AssetStatus.ready);
    });
    test(
      'an old standard-camera publish cannot expose a guided room',
      () async {
        assets['a1'] = makeAsset(
          'a1',
          tourId: 'tour',
        ).copyWith(remoteSceneId: 'main');
        rooms.add(
          Room(
            id: 'r1',
            assetId: 'a1',
            name: 'Kitchen',
            panoramaPath: '${dir.path}/captures/2/stitch/panorama.jpg',
            remoteSceneId: 'pending-guided-scene',
          ),
        );
        await store.upsert('upload_queue', {
          'id': 'a1',
          'kind': 'asset',
          'assetId': 'a1',
          'tourId': 'tour',
          'sceneId': 'main',
          'step': 'publish',
        });
        await queue.pump();
        expect(api.calls, isEmpty);
        expect(assets['a1']!.published, isFalse);
        expect(
          (await store.readAll('upload_queue')).single['step'],
          'awaitingPrivacyProcessing',
        );
      },
    );

    for (final stage in ['new', 'confirm', 'createScene']) {
      test('a guided room at $stage stays on the phone', () async {
        final pano = await File('${dir.path}/captures/1/stitch/panorama.jpg')
            .create(recursive: true);
        await pano.writeAsBytes([0xff, 0xd8, 0xff, 0xd9]);
        final parent = makeAsset(
          'a1',
          tourId: 'tour',
        ).copyWith(remoteSceneId: 'main');
        assets['a1'] = parent;
        rooms.add(
          Room(
            id: 'r1',
            assetId: 'a1',
            name: 'Kitchen',
            panoramaPath: pano.path,
          ),
        );
        if (stage == 'new') {
          await queue.enqueueRoom(parent, rooms.single);
        } else {
          await store.upsert('upload_queue', {
            'id': 'room-r1',
            'kind': 'room',
            'assetId': 'a1',
            'roomId': 'r1',
            'step': stage,
            'panoramaUrl': 'https://old.invalid/raw',
          });
        }
        await queue.pump();
        expect(api.calls, isEmpty);
        final job = (await store.readAll('upload_queue')).single;
        expect(job['step'], 'awaitingCaptureSession');
        expect(job['roomId'], 'r1');
        expect(job['panoramaUrl'], isNull);
        expect(pano.existsSync(), isTrue);
      });
    }
  });

  group('failures', () {
    const nameTooLong = ApiException(
      statusCode: 422,
      code: 'VALIDATION_ERROR',
      message: 'Request validation failed',
      fields: [
        ApiFieldError(
          field: 'body.title',
          msg: 'String should have at most 255 characters',
          type: 'string_too_long',
        ),
      ],
    );

    test('a 4xx other than 408 and 429 fails the job at once, with the machine code', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.tourError = nameTooLong;
      await queue.enqueue(assets['a1']!);
      await queue.pump();

      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'failed');
      expect(job['attempts'], 0, reason: 'no backoff retry for a 422');
      expect(job['lastError'], contains('VALIDATION_ERROR'));
      expect(assets['a1']!.status, AssetStatus.failed);
    });

    test('a 429 is retried and its Retry-After is honoured', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.tourError = const ApiException(
        statusCode: 429,
        code: 'RATE_LIMIT_EXCEEDED',
        message: 'Too many requests',
        retryAfter: Duration(seconds: 120),
      );
      await queue.enqueue(assets['a1']!);
      await queue.pump();

      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'createTour');
      expect(job['attempts'], greaterThan(0));
      final wait =
          (job['nextRetryAt'] as int) - DateTime.now().millisecondsSinceEpoch;
      expect(
        wait,
        greaterThan(100 * 1000),
        reason: 'the server asked for 120 s; the backoff would be 10 s',
      );
    });

    test('a 404 is terminal and the stored text is sanitized', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
      api.storageError = const ApiException(
        statusCode: 404,
        code: 'NOT_FOUND',
        message: 'Tour not found',
      );
      await queue.enqueue(assets['a1']!);
      await queue.pump();
      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'failed');
      expect(job['lastError'], contains('NOT_FOUND'));
      expect(job['lastError'], isNot(contains('DioException')));
    });

    test(
      'a network failure reads as a connection problem, never Dio text',
      () async {
        final pano = await writePano();
        assets['a1'] = makeAsset('a1', panoPath: pano);
        api.tourError = const ApiException(
          message:
              'Could not reach the server. Check your connection and try '
              'again.',
          isNetwork: true,
        );
        await queue.enqueue(assets['a1']!);
        await queue.pump();
        final job = (await store.readAll('upload_queue')).single;
        expect(job['step'], 'createTour');
        expect(job['lastError'], contains('Check your connection'));
      },
    );

    test('a stored presign that cannot be read is signed again', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
      await store.upsert('upload_queue', {
        'id': 'a1',
        'kind': 'asset',
        'assetId': 'a1',
        'step': 'putCloudinary',
        'tourId': 'tour',
        'presigned': {'upload_id': 'old', 'token': 'old-shape'},
        'presignedAt': DateTime.now().millisecondsSinceEpoch,
        'attempts': 0,
      });
      await queue.pump();
      expect(api.calls.first, 'createUploadTicket');
      expect(assets['a1']!.status, AssetStatus.ready);
    });
  });

  group('idempotency', () {
    test('the property picked after capture links the new tour', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, propertyId: 42);
      await queue.enqueue(assets['a1']!);
      await queue.pump();

      expect(api.tourPropertyIds, [42]);
    });

    test(
      'a retry after a lost scene response adopts the scene it finds',
      () async {
        final pano = await writePano();
        assets['a1'] = makeAsset('a1', panoPath: pano);
        api.lostBatch = true;
        await queue.enqueue(assets['a1']!);
        await queue.pump();
        await wake();
        expect(api.tourKeys, ['tour-a1']);
        expect(api.storage.singles, ['k-0']);
        expect(api.remote, {'k-0': 'scene-k-0'});
        expect(assets['a1']!.remoteSceneId, 'scene-k-0');
        expect(assets['a1']!.status, AssetStatus.ready);
      },
    );
  });

  group('account scope', () {
    test('the queue runs only the signed-in account jobs', () async {
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano); // owned by u1
      String? owner = 'u2';
      final scoped = UploadQueue(
        store,
        api,
        storage: api.storage,
        getAsset: (id) async => assets[id],
        saveAsset: (a) async => assets[a.id] = a,
        currentOwnerId: () => owner,
        connectivityChanges: const Stream.empty(),
      );
      await scoped.enqueue(assets['a1']!);
      await scoped.pump();
      expect(api.calls, isEmpty, reason: 'u2 must not upload u1 scans');

      owner = null; // signed out
      await scoped.pump();
      expect(api.calls, isEmpty);

      owner = 'u1';
      await scoped.pump();
      expect(assets['a1']!.status, AssetStatus.ready);
      await scoped.dispose();
    });
  });
}
