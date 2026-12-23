import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/world_input.dart';
import 'package:tours360/core/upload/upload_queue.dart';

import 'contract/support.dart';
import 'fakes.dart';

void main() {
  const id = '00000000-0000-4000-8000-000000000001';
  const flow = '00000000-0000-4000-8000-000000000002';
  const version = '2026-12-20T01:02:03.123456Z';
  late InMemoryStore store;
  late Directory root;
  late File file;
  late ScanAsset asset;
  late String owner;
  setUp(() {
    store = InMemoryStore();
    owner = 'A';
    root = Directory.systemTemp.createTempSync();
    file = File('${root.path}/world-inputs/$id.json');
    file.parent.createSync();
    asset = ScanAsset(
      id: id,
      ownerId: 'A',
      name: 'Room',
      type: AssetType.lidar,
      createdAt: DateTime.utc(2026),
      status: AssetStatus.processing3d,
      framePaths: [file.path],
    );
  });
  tearDown(() => root.deleteSync(recursive: true));
  UploadQueue open(FakeAdapter adapter) {
    final queue = UploadQueue(
      store,
      BackendApi(dioWith(adapter)),
      getAsset: (_) async => asset,
      saveAsset: (a) async => asset = a,
      currentOwnerId: () => owner,
      capturesRoot: Directory('${root.path}/captures'),
      connectivityChanges: const Stream.empty(),
    );
    addTearDown(queue.dispose);
    return queue;
  }

  Future<void> seed(String step) => store.upsert('upload_queue', {
    'id': id,
    'assetId': id,
    'ownerId': 'A',
    'flowId': flow,
    'kind': 'world',
    'revision': 1,
    'mode': 'floor_plan',
    'step': step,
    'request': <String, dynamic>{},
    'source': {'sizeBytes': 4},
    if (step != 'worldPrepare') ...{'tourId': 'T', 'inputKey': 'private'},
  });
  Future<Map<String, dynamic>> job() async =>
      (await store.readAll('upload_queue')).single;

  for (final initial in ['processing', 'completed', 'failed']) {
    test(
      'world poll limit with $initial never repeats the paid build',
      () async {
        asset = asset.copyWith(remoteTourId: 'T');
        await seed('worldPoll');
        await store.upsert(
          'upload_queue',
          (await job())
            ..remove('request')
            ..addAll({
              'jobId': 'J',
              'worldId': 'W',
              'worldKind': 'dollhouse',
              'pollCount': 241,
            }),
        );
        var status = initial;
        final adapter = FakeAdapter((r) {
          if (r.path == '/ai/jobs/J') {
            return jsonBody({
              'job': {
                'id': 'J',
                'tour_id': 'T',
                'job_type': 'floorplan_build',
                'status': status,
                'progress': status == 'completed' ? 100 : 80,
              },
            });
          }
          if (r.path == '/tours/T') {
            return jsonBody({
              'id': 'T',
              'worlds': [
                {
                  'id': 'W',
                  'tour_id': 'T',
                  'status': 'ready',
                  'url': 'https://media.invalid/world',
                  'job_id': 'J',
                  'kind': 'dollhouse',
                },
              ],
            });
          }
          throw StateError('Unexpected request');
        });
        final queue = open(adapter);
        await queue.pump();
        if (initial == 'processing') {
          expect((await job())['lastError'], 'TIMEOUT');
          expect(asset.status, AssetStatus.failed);
          owner = 'B';
          await queue.retry(id);
          await queue.pump();
          expect(adapter.requests, hasLength(1));
          expect((await job())['pollCount'], 241);
          owner = 'A';
          await queue.retry(id);
          await queue.pump();
          final waiting = await job();
          expect(waiting['step'], 'worldPoll');
          expect(waiting['pollCount'], 1);
          expect(asset.status, AssetStatus.processing3d);
          expect(waiting.remove('nextPollAt'), isNotNull);
          await store.upsert('upload_queue', waiting);
          status = 'completed';
          await queue.pump();
        }
        final row = await job();
        expect(row['flowId'], flow);
        expect(row['jobId'], 'J');
        expect(row['worldId'], 'W');
        if (initial == 'failed') {
          expect(row['lastError'], 'WORLD_BUILD_FAILED');
          expect(asset.status, AssetStatus.failed);
          await queue.retry(id);
          await queue.pump();
        } else {
          expect(row['step'], 'done');
          expect(asset.status, AssetStatus.ready);
        }
        expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
          'GET /ai/jobs/J',
          if (initial == 'processing') ...['GET /ai/jobs/J', 'GET /ai/jobs/J'],
          if (initial != 'failed') 'GET /tours/T',
        ]);
      },
    );
  }
  test('no private copy or asset when the first journal write fails', () async {
    final original = File('${root.path}/scan.json')..writeAsStringSync('room');
    store.refuseUpsert = (collection, item) => collection == 'upload_queue';
    final queue = open(FakeAdapter((_) => throw StateError('No network')));
    await expectLater(
      queue.submitWorld('A', const WorldInput.roomPlan(), source: original),
      throwsA(isA<FileSystemException>()),
    );
    expect(asset.id, id);
    expect(file.parent.listSync(), isEmpty);
    expect(original.readAsStringSync(), 'room');
  });

  test(
    'lost request checkpoint requires reimport without exposing the source',
    () async {
      final original = File('${root.path}/scan.json')
        ..writeAsStringSync('room');
      final adapter = FakeAdapter((_) => throw StateError('No network'));
      final queue = open(adapter);
      store.refuseUpsert = (collection, item) =>
          collection == 'upload_queue' && item.containsKey('request');
      await expectLater(
        queue.submitWorld('A', const WorldInput.roomPlan(), source: original),
        throwsA(isA<FileSystemException>()),
      );
      expect((await job())['assetId'], asset.id);
      expect(file.parent.listSync(), isEmpty);
      store.refuseUpsert = null;
      await queue.pump();
      expect(adapter.requests, isEmpty);
      expect((await job())['lastError'], 'WORLD_INPUT_INCOMPLETE');
      expect(asset.status, AssetStatus.failed);
      expect(original.readAsStringSync(), 'room');
    },
  );

  test('pre-journal orphan is not inferred as a new upload', () async {
    final adapter = FakeAdapter((_) => throw StateError('No network'));
    final queue = open(adapter);
    file.writeAsStringSync('room');
    owner = 'B';
    await queue.markInterruptedWorld(asset);
    expect(await store.readAll('upload_queue'), isEmpty);
    owner = 'A';
    await queue.markInterruptedWorld(asset);
    await queue.retry(id);
    await queue.pump();
    expect(adapter.requests, isEmpty);
    expect((await job())['lastError'], 'WORLD_INPUT_INCOMPLETE');
    expect(asset.status, AssetStatus.failed);
    expect(file.readAsStringSync(), 'room');
  });
  for (final size in [0, 2, 4]) {
    test(
      'restart checks owner and staged file length $size before draft',
      () async {
        await seed('worldPrepare');
        if (size > 0) file.writeAsBytesSync(List.filled(size, 1));
        final adapter = FakeAdapter(
          (_) => jsonBody({
            'error': {'code': 'STOP'},
          }, status: 403),
        );
        owner = 'B';
        final queue = open(adapter);
        await queue.pump();
        expect(adapter.requests, isEmpty);
        expect((await job())['step'], 'worldPrepare');
        owner = 'A';
        await queue.pump();
        if (size == 4) {
          expect(
            adapter.requests.single.headers['Idempotency-Key'],
            'draft-$flow',
          );
          expect(
            (await job())['source']['modified'],
            file.lastModifiedSync().millisecondsSinceEpoch,
          );
        } else {
          expect((await job())['lastError'], 'WORLD_INPUT_INCOMPLETE');
          await queue.retry(id);
          await queue.pump();
          expect(adapter.requests, isEmpty);
        }
      },
    );
  }
  for (final stale in [false, true]) {
    test(
      'parse running and lost confirm replay receipts, changed=$stale',
      () async {
        asset = asset.copyWith(remoteTourId: 'T');
        await seed('worldParse');
        var parses = 0, confirms = 0;
        final adapter = FakeAdapter((r) {
          if (r.path.endsWith('/parse') && parses++ == 0) {
            return jsonBody({
              'error': {'code': 'PLAN_PARSE_RUNNING'},
            }, status: 409);
          }
          if (r.path.endsWith('/confirm')) {
            if (confirms++ == 0) return jsonBody({}, status: 503);
            if (stale) {
              return jsonBody({
                'error': {'code': 'PLAN_MODEL_CHANGED'},
              }, status: 409);
            }
          }
          if (r.path.endsWith('/builds')) {
            return jsonBody({
              'error': {'code': 'STOP'},
            }, status: 403);
          }
          return jsonBody({
            'tour_id': 'T',
            'floor_index': 0,
            'source': 'roomplan',
            'updated_at': version,
            'verified': r.path.endsWith('/confirm'),
            'plan': {
              'units': 'm',
              'rooms': [
                {
                  'polygon': [
                    [0, 0],
                    [0, 3],
                    [1, 0],
                  ],
                },
              ],
            },
          });
        });
        Future<UploadQueue> resume() async {
          final row = await job();
          expect(row.remove('nextRetryAt'), isNotNull);
          await store.upsert('upload_queue', row);
          final queue = open(adapter);
          await queue.pump();
          return queue;
        }

        final first = open(adapter);
        await first.pump();
        expect((await job())['step'], 'worldParse');
        await first.dispose();
        final second = await resume();
        expect((await job())['step'], 'worldReview');
        await second.approveRoomPlan(id, version);
        await second.pump();
        expect((await job())['step'], 'worldConfirm');
        await second.dispose();
        final third = await resume();
        if (stale) {
          expect((await job())['lastError'], 'PLAN_MODEL_CHANGED');
          await third.retry(id);
          await third.pump();
        }
        expect(adapter.requests.map((r) => r.headers['Idempotency-Key']), [
          'parse-$flow',
          'parse-$flow',
          'confirm-$flow',
          'confirm-$flow',
          if (!stale) flow,
        ]);
        for (final r in adapter.requests.where(
          (r) => r.path.endsWith('/confirm'),
        )) {
          expect(r.queryParameters['expected_updated_at'], version);
        }
      },
    );
  }
}
