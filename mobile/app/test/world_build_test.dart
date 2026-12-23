import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/world_input.dart';
import 'package:tours360/core/upload/upload_queue.dart';

import 'contract/support.dart';
import 'fakes.dart';

void main() {
  test('phone sidecar rejects non-monotonic or unnormalised samples', () async {
    final pose = {
      'time_s': 0,
      'x': 0,
      'y': 0,
      'z': 0,
      'qx': 0,
      'qy': 0,
      'qz': 0,
      'qw': 1,
    };
    for (final bad in [
      pose,
      {...pose, 'time_s': 4},
      {...pose, 'time_s': 1, 'qw': 2},
      {...pose, 'time_s': 1, 'gps': 'unsafe'},
    ]) {
      expect(
        () => WorldInput.video(
          'phone',
          2,
          poses: [
            pose,
            bad,
            {...pose, 'time_s': 2, 'x': .5},
          ],
        ),
        throwsFormatException,
      );
    }
    for (final samples in [
      [
        pose,
        {...pose, 'time_s': 2, 'x': 1},
      ],
      [
        pose,
        {...pose, 'time_s': 1},
        {...pose, 'time_s': 2, 'x': .01},
      ],
      [
        pose,
        {...pose, 'time_s': 1},
        {...pose, 'time_s': 1.1, 'x': 1},
      ],
    ]) {
      expect(
        () => WorldInput.video('phone', 2, poses: samples),
        throwsFormatException,
      );
    }
    expect(() => WorldInput.video('360', 1), throwsFormatException);
    final valid = WorldInput.video(
      'phone',
      2,
      poses: [
        pose,
        {...pose, 'time_s': 1, 'x': .2},
        {...pose, 'time_s': 2, 'x': .5},
      ],
    );
    expect(valid.fields['kind'], 'splat');
    expect(valid.insufficientMotion, isTrue);
    final store = InMemoryStore();
    final queue = UploadQueue(
      store,
      FakeBackendApi(),
      currentOwnerId: () => 'A',
      getAsset: (_) async => null,
      saveAsset: (_) async => fail('invalid clips must stay outside the queue'),
      connectivityChanges: const Stream.empty(),
    );
    addTearDown(queue.dispose);
    await expectLater(
      queue.submitWorld('A', valid),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Walk farther'),
        ),
      ),
    );
    expect(await store.readAll('upload_queue'), isEmpty);
    for (final mode in ['phone', '360', 'drone']) {
      expect(
        WorldInput.video(mode, 10, lat: 0, lng: 0).insufficientMotion,
        isFalse,
      );
    }
    expect(() => WorldInput.video('drone', 2), throwsFormatException);
    expect(() => WorldInput.video('360', 601), throwsFormatException);
    expect(
      WorldInput.video('drone', 2, lat: 0, lng: 0).fields['kind'],
      'exterior',
    );
  });
  test('draft massing only for selecting owner and stable build key', () async {
    expect(() => WorldInput.map(2, 2, 0, 0), throwsFormatException);
    final store = InMemoryStore();
    String? owner = 'A';
    ScanAsset? asset;
    final adapter = FakeAdapter((o) {
      if (o.path == '/tours') {
        return jsonBody({
          'id': 'T',
          'title': 'Home',
          'visibility': 'unlisted',
          'status': 'draft',
        });
      }
      if (o.path == '/tours/T/builds') {
        return jsonBody({'world_id': 'W', 'job_id': 'J'});
      }
      return jsonBody({
        'error': {'code': 'NO_JOB', 'message': 'Missing job'},
      }, status: 404);
    });
    final queue = UploadQueue(
      store,
      BackendApi(dioWith(adapter)),
      getAsset: (_) async => asset,
      saveAsset: (a) async => asset = a,
      currentOwnerId: () => owner,
      connectivityChanges: const Stream.empty(),
    );
    addTearDown(queue.dispose);
    await queue.submitWorld('A', WorldInput.map(3, 2, 28, 77));
    await queue.pump();
    final job = (await store.readAll('upload_queue')).single;
    expect(job['worldId'], 'W');
    expect(asset!.published, isFalse);
    final build = adapter.requests.singleWhere(
      (r) => r.path.endsWith('/builds'),
    );
    expect(build.headers['Idempotency-Key'], job['flowId']);
    expect(build.data['unit_floor'], 2);
    owner = 'B';
    await expectLater(
      queue.submitWorld('A', WorldInput.map(3, 1, 0, 0)),
      throwsStateError,
    );
    await queue.retry(asset!.id);
    await queue.pump();
    expect(
      adapter.requests.where((r) => r.path.endsWith('/builds')),
      hasLength(1),
    );
  });
  test(
    'roomplan parse and confirmation use source key and exact version',
    () async {
      final adapter = FakeAdapter(
        (o) => jsonBody({
          'tour_id': 'T',
          'source': 'roomplan',
          'floor_index': 0,
          'updated_at': '2026-01-01T12:34:56.987654Z',
          'verified': o.path.endsWith('/confirm'),
          'plan': {
            'units': 'm',
            'rooms': [
              {
                'polygon': [
                  [0, 0],
                  [0, 1],
                  [1, 1],
                ],
              },
            ],
          },
        }),
      );
      final api = BackendApi(dioWith(adapter));
      final model = await api.parseRoomPlan('T', 'private/key', 'flow');
      await api.confirmRoomPlan('T', model.version, 'flow');
      expect(adapter.requests.first.headers['Idempotency-Key'], 'parse-flow');
      expect(adapter.requests.last.headers['Idempotency-Key'], 'confirm-flow');
      expect(adapter.requests.first.data['input_key'], 'private/key');
      expect(
        adapter.requests.last.queryParameters['expected_updated_at'],
        '2026-01-01T12:34:56.987654Z',
      );
    },
  );
}
