import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/share/data/api_share_repository.dart';

import 'fakes.dart';
import 'support/panorama_api.dart';
import 'support/room_tour.dart';

void main() {
  late ScanAsset asset;
  late UploadQueue queue;
  late PanoramaApi api;
  late InMemoryStore store;
  late List<Room> rooms;
  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('fallback');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/pano.jpg')..writeAsBytesSync([1, 2, 3]);
    asset = ScanAsset(
      id: 'a',
      ownerId: 'me',
      name: 'Flat',
      createdAt: DateTime.utc(2026),
      status: AssetStatus.pendingCloudStitch,
      panoramaPath: file.path,
      framePaths: ['raw1', 'raw2'],
    );
    store = InMemoryStore();
    api = PanoramaApi();
    rooms = [];
    queue = UploadQueue(
      store,
      api,
      storage: api.storage,
      getAsset: (_) async => asset,
      saveAsset: (a) async => asset = a,
      getRooms: (_) async => rooms,
      saveRoom: (r) async => rooms = [r],
      connectivityChanges: const Stream.empty(),
    );
    addTearDown(queue.dispose);
  });
  Future<void> start() async {
    await queue.enqueue(asset);
    await queue.pump();
  }

  test(
    'unsupported phone only sends its locally stitched panorama privately',
    () async {
      await start();
      expect(api.storage.singles, ['k-0']);
      expect(
        api.calls,
        containsAllInOrder([
          'scenesFromUploads',
          'poll:job:k-0',
          'getTour',
          'publish:tour',
        ]),
      );
      expect(asset.panoramaUrl, 'https://cdn.test/k-0');
      expect(api.calls, isNot(contains('assembleTour')));
      expect(api.calls, isNot(contains('putCloudinary')));
    },
  );
  for (final step in ['presign', 'confirm', 'putCloudinary', 'createScene']) {
    test('restart at $step discards public credentials', () async {
      await store.upsert('upload_queue', {
        'id': 'a',
        'assetId': 'a',
        'tourId': 'tour',
        'step': step,
        'presigned': {'signedUrl': 'secret'},
        'panoramaUrl': 'raw',
      });
      await queue.pump();
      expect(api.storage.singles, ['k-0']);
      expect(
        jsonEncode(await store.readAll('upload_queue')),
        isNot(contains('secret')),
      );
      expect(api.calls, isNot(contains('createTour')));
    });
  }
  test(
    'room on published tour never republishes or exposes failed processing',
    () async {
      asset = asset.copyWith(
        remoteTourId: 'tour',
        remoteSceneId: 'main',
        published: true,
      );
      rooms = [
        Room(
          id: 'r',
          assetId: 'a',
          name: 'Room',
          panoramaPath: asset.panoramaPath,
        ),
      ];
      api.tourScenes.add(
        const SceneDto(
          id: 'main',
          tourId: 'tour',
          title: 'Main',
          imageUrl: 'https://cdn.test/main',
          orderIndex: 0,
        ),
      );
      api.errors['k-0'] = 'PRIVACY_UNAVAILABLE';
      await queue.enqueueRoom(asset, rooms.single);
      await queue.pump();
      expect(rooms.single.status, 'failed');
      expect(rooms.single.panoramaUrl, isNull);
      api.errors.clear();
      await queue.retry('a');
      await queue.pump();
      expect(rooms.single.status, 'ready');
      expect(api.storage.singles, ['k-0']);
      expect(api.calls, isNot(contains('publish:tour')));
      expect(api.calls, isNot(contains('assembleTour')));
    },
  );
  test(
    'a partially saved room resumes privately in an existing tour',
    () async {
      asset = asset.copyWith(
        remoteTourId: 'tour',
        remoteSceneId: 'main',
        published: true,
      );
      rooms = [
        Room(
          id: 'r',
          assetId: 'a',
          name: 'Kitchen',
          panoramaPath: asset.panoramaPath,
        ),
      ];
      api.tourScenes.add((await roomTour('tour', main: 'main')).scenes.first);
      await store.upsert('upload_queue', {
        'id': 'room-r',
        'kind': 'room',
        'assetId': 'a',
        'roomId': 'r',
        'step': 'confirm',
        'presigned': {'signedUrl': 'secret'},
      });
      await queue.pump();
      expect(rooms.single.status, 'ready');
      expect(api.calls, isNot(contains('publish:tour')));
      expect(api.storage.singles, ['k-0']);
      expect(
        jsonEncode(await store.readAll('upload_queue')),
        isNot(contains('secret')),
      );
    },
  );

  test(
    'a legacy known scene requires reprocessing of its private original',
    () async {
      asset = asset.copyWith(
        remoteTourId: 'tour',
        remoteSceneId: 'scene-original',
      );
      api.remote['original'] = 'scene-original';
      api.tourScenes.add(api.scene('original'));
      await store.upsert('upload_queue', {
        'id': 'a',
        'kind': 'asset',
        'assetId': 'a',
        'step': 'awaitingPrivacyProcessing',
        'tourId': 'tour',
        'sceneId': 'scene-original',
      });
      await queue.pump();
      expect(
        api.calls,
        containsAllInOrder([
          'preprocess:scene-original',
          'poll:job:original',
          'publish:tour',
        ]),
      );
      expect(api.storage.singles, isEmpty);
      expect(asset.panoramaUrl, 'https://cdn.test/original');
    },
  );

  for (final outcome in ['removed', 'verified', 'stale']) {
    test('mixed tour wakes after last held room is $outcome', () async {
      rooms = [
        const Room(
          id: 'r',
          assetId: 'a',
          name: 'Room',
          panoramaPath: '/room/stitch/panorama.jpg',
        ),
      ];
      await start();
      expect(asset.published, isFalse);
      expect(
        (await store.readAll('upload_queue')).single['step'],
        'awaitingPrivacyProcessing',
      );
      if (outcome == 'removed') {
        rooms.clear();
      } else {
        rooms = [
          rooms.single.copyWith(
            remoteSceneId: 'extra',
            panoramaUrl: 'https://cdn.test/extra',
            status: 'ready',
          ),
        ];
        await store.upsert('upload_queue', {
          'id': 'room-r',
          'kind': 'room',
          'assetId': 'a',
          'roomId': 'r',
          'ownerId': 'me',
          'tourId': 'tour',
          'step': 'done',
          'sceneId': 'extra',
          'csKey': 'capture',
          'originalKey': 'original',
          'webUrl': 'https://cdn.test/extra',
        });
        api.tourScenes.add(
          SceneDto(
            id: 'extra',
            tourId: 'tour',
            title: 'Room',
            imageUrl: 'https://cdn.test/extra',
            orderIndex: 1,
            originalKey: outcome == 'stale' ? 'other' : 'original',
            isProcessed: true,
          ),
        );
      }
      await queue.pump();
      expect(asset.published, outcome != 'stale');
      final share = ApiShareRepository(
        api,
        saveAsset: (a) async => asset = a,
        verifyShare: queue.verifyShare,
      );
      asset = asset.copyWith(shareCode: null);
      if (outcome == 'verified') {
        expect((await share.createLink(asset)).code, 'abc12');
        asset = asset.copyWith(shareCode: null);
        api.tourScenes.removeLast();
        await expectLater(share.createLink(asset), throwsStateError);
      } else if (outcome == 'stale') {
        await expectLater(share.createLink(asset), throwsStateError);
        expect(api.calls, isNot(contains('publish:tour')));
      }
    });
  }
  for (final problem in ['removed', 'missingId']) {
    test(
      'a room with a lost identity cannot become a main upload: $problem',
      () async {
        asset = asset.copyWith(
          remoteTourId: 'tour',
          remoteSceneId: 'main',
          published: true,
        );
        rooms = [
          Room(
            id: 'r',
            assetId: 'a',
            name: 'Kitchen',
            panoramaPath: asset.panoramaPath,
          ),
        ];
        api.pending = true;
        await queue.enqueueRoom(asset, rooms.single);
        await queue.pump();
        final row = (await store.readAll('upload_queue')).single;
        expect(row['step'], 'csFollow');
        if (problem == 'removed') {
          rooms.clear();
        } else {
          row.remove('roomId');
        }
        await store.upsert('upload_queue', {...row, 'nextPollAt': 0});
        api.pending = false;
        api.calls.clear();
        await queue.pump();
        expect(api.calls, isEmpty);
        expect(asset.remoteSceneId, 'main');
        expect(asset.published, isTrue);
        expect(asset.status, AssetStatus.pendingCloudStitch);
      },
    );
  }
  test('cancelled processing never falls back to a public upload', () async {
    api.cancelled = true;
    await start();
    expect(asset.status, AssetStatus.failed);
    expect(api.calls, isNot(contains('publish:tour')));
    expect(api.calls, isNot(contains('putCloudinary')));
    expect(api.calls, isNot(contains('assembleTour')));
  });
  test(
    'processing survives an interrupted poll without another upload',
    () async {
      api.pending = true;
      await start();
      expect(asset.published, isFalse);
      api.pending = false;
      await store.upsert('upload_queue', {
        ...(await store.readAll('upload_queue')).single,
        'nextPollAt': 0,
      });
      await queue.pump();
      expect(asset.published, isTrue);
      expect(api.storage.singles, ['k-0']);
      expect(api.sent('scenesFromUploads'), hasLength(1));
    },
  );

  test('replayed create has the original key', () async {
    api.tourError = const ApiException(
      statusCode: 503,
      message: 'Lost response',
    );
    await start();
    api.tourError = null;
    await store.upsert('upload_queue', {
      ...(await store.readAll('upload_queue')).single,
      'nextRetryAt': 0,
    });
    await queue.pump();
    expect(api.tourKeys, ['tour-a', 'tour-a']);
    expect(api.storage.singles, ['k-0']);
  });
  test('unpublished draft with a prior link is never republished', () async {
    api.draftShareCode = 'withdrawn';
    await start();
    expect(asset.published, isFalse);
    expect(api.calls, isNot(contains('publish:tour')));
    expect(asset.status, AssetStatus.failed);
  });
  for (final stale in [false, true]) {
    test(
      'processor refusal or mismatched original cannot publish ($stale)',
      () async {
        api.stale = stale;
        api.stalePrivacy = !stale;
        await start();
        expect(asset.status, AssetStatus.failed);
        expect(asset.published, isFalse);
        expect(api.calls, isNot(contains('publish:tour')));
      },
    );
  }
}
