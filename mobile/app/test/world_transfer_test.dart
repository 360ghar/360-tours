import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/world_input.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/settings/data/local_account_purge.dart';
import 'package:tours360/features/worlds/data/walkthrough.dart';

import 'contract/support.dart';
import 'fakes.dart';

void main() {
  test(
    'only untracked phone video accepts QuickTime in the picker and queue',
    () {
      final imported = WorldInput.video('phone', 3);
      expect(imported.extensions, ['mp4', 'mov']);
      expect(imported.sourceFor('IMG_0123.MOV'), WorldSource.mov);
      for (final name in [
        'clip.mov.exe',
        'notmov',
        'x.webm',
        'img.heic',
        'x.json',
        'x.m4v',
      ]) {
        expect(() => imported.sourceFor(name), throwsFormatException);
      }
      for (final input in [
        WorldInput.video('360', 3),
        WorldInput.video('drone', 3, lat: 0, lng: 0),
        const WorldInput.roomPlan(),
      ]) {
        expect(() => input.sourceFor('x.mov'), throwsFormatException);
      }
    },
  );
  for (final mode in ['360', 'RoomPlan', 'phone', 'MOV', 'MP4']) {
    final plan = mode == 'RoomPlan';
    final mov = mode == 'MOV';
    final mime = plan
        ? 'application/json'
        : mov
        ? 'video/quicktime'
        : 'video/mp4';
    test(
      'private $mode resumes at second part and verifies delivery',
      () async {
        final root = Directory.systemTemp.createTempSync();
        addTearDown(() => root.deleteSync(recursive: true));
        final ext = plan
            ? 'json'
            : mov
            ? 'MOV'
            : 'mp4';
        final source = File('${root.path}/sample.$ext')
          ..writeAsBytesSync([1, 2, 3, 4]);
        final store = InMemoryStore();
        final storage = FakeR2Transfer();
        ScanAsset? asset;
        final kind = plan ? 'roomplan' : 'video';
        final worldKind = plan ? 'dollhouse' : 'splat';
        const version = '2026-12-20T00:00:00.123456Z';
        final adapter = FakeAdapter((o) {
          if (o.path == '/tours') {
            return jsonBody({
              'id': 'T',
              'title': 'Draft',
              'visibility': 'unlisted',
              'status': 'draft',
            });
          }
          if (o.path.endsWith('/uploads') || o.path.endsWith('/refresh')) {
            return jsonBody({
              'key': 'private',
              'method': 'PUT',
              'kind': kind,
              'multipart': true,
              'multipart_upload_id': 'mp',
              'part_size': 2,
              'headers': {},
              'expires_at': '2099-01-01T00:00:00Z',
              'parts': [
                for (int i = 1; i <= 2; i++)
                  {
                    'part_number': i,
                    'url': 'https://private.invalid/$i?secret=abc',
                  },
              ],
            });
          }
          if (o.path.endsWith('/complete')) {
            return jsonBody({
              'key': 'private',
              'kind': kind,
              'size_bytes': 4,
              'content_type': mime,
            });
          }
          if (o.path.contains('/plan-model/')) {
            return jsonBody({
              'tour_id': 'T',
              'source': 'roomplan',
              'floor_index': 0,
              'updated_at': version,
              'verified': o.path.endsWith('/confirm'),
              'plan': {
                'units': 'm',
                'rooms': [
                  {
                    'polygon': [
                      [0, 0],
                      [0, 2],
                      [3, 0],
                    ],
                  },
                ],
              },
            });
          }
          if (o.path.endsWith('/builds')) {
            return jsonBody({'world_id': 'W', 'job_id': 'J'});
          }
          if (o.path == '/ai/jobs/J') {
            return jsonBody({
              'job': {
                'id': 'J',
                'tour_id': 'T',
                'job_type': plan ? 'floorplan_build' : 'video_to_world',
                'status': 'completed',
                'progress': 100,
              },
            });
          }
          if (o.path == '/tours/T') {
            return jsonBody({
              'id': 'T',
              'worlds': [
                {
                  'id': 'W',
                  'tour_id': 'T',
                  'status': 'ready',
                  'url': 'https://media.invalid/world',
                  'job_id': 'J',
                  'kind': worldKind,
                },
              ],
            });
          }
          throw StateError('Unexpected request');
        });
        final api = BackendApi(dioWith(adapter));
        UploadQueue open() => UploadQueue(
          store,
          api,
          storage: storage,
          capturesRoot: Directory('${root.path}/captures'),
          currentOwnerId: () => 'owner',
          getAsset: (_) async => asset,
          saveAsset: (a) async => asset = a,
          connectivityChanges: const Stream.empty(),
        );
        var queue = open();
        storage.onPut = (_) async {
          if (storage.parts.length == 2) {
            throw const FileSystemException('interrupted');
          }
        };
        // The native recorder skips unavailable frames. Keep the original
        // relative presentation times, pose convention and orientation.
        final sidecar = [
          for (int i = 0; i <= 60; i++)
            if (i < 8 || i > 16)
              {
                'time_s': (i * 4000) / 60000,
                'x': i * .05,
                'y': 1.6,
                'z': -i * .04,
                'qx': 0.0,
                'qy': math.sin(i / 200),
                'qz': 0.0,
                'qw': math.cos(i / 200),
              },
        ];
        final input = switch (mode) {
          'RoomPlan' => const WorldInput.roomPlan(),
          'MOV' || 'MP4' => WorldInput.video('phone', 4),
          'phone' => Walkthrough.input({
            'path': source.path,
            'duration_s': 4.0,
            'poses': sidecar,
          }),
          _ => WorldInput.video('360', 25),
        };
        if (mode == 'phone') {
          expect(input.extensions, ['mp4']);
          await expectLater(
            queue.submitWorld(
              'owner',
              input,
              source: File('${root.path}/camera.mov'),
            ),
            throwsFormatException,
          );
          expect(await store.readAll('upload_queue'), isEmpty);
        }
        final id = await queue.submitWorld('owner', input, source: source);
        await queue.pump();
        await queue.dispose();
        final row = (await store.readAll('upload_queue')).single;
        expect(jsonEncode(row), isNot(contains('secret')));
        expect(row['source']['etags'], {'1': '"tag-0"'});
        if (mode == 'MP4') {
          // Legacy video jobs did not journal their source extension.
          row['source'].remove('extension');
        }
        row.remove('nextRetryAt');
        await store.upsert('upload_queue', row);
        storage.onPut = null;
        queue = open();
        addTearDown(queue.dispose);
        await queue.pump();
        if (plan) {
          expect(
            adapter.requests.where((o) => o.path.endsWith('/builds')),
            isEmpty,
          );
          await expectLater(
            queue.approveRoomPlan(id, 'stale'),
            throwsStateError,
          );
          await queue.approveRoomPlan(id, version);
          await queue.pump();
        }
        expect(
          asset!.status,
          AssetStatus.ready,
          reason: (await store.readAll('upload_queue')).single.toString(),
        );
        expect(asset!.published, isFalse);
        expect(storage.parts.map((p) => p.offset), [0, 2, 2]);
        final build = adapter.requests.singleWhere(
          (o) => o.path.endsWith('/builds'),
        );
        expect(
          build.data[plan ? 'expected_updated_at' : 'input_key'],
          plan ? version : 'private',
        );
        expect(build.headers['Idempotency-Key'], row['flowId']);
        final ticket = adapter.requests.singleWhere(
          (r) => r.path.endsWith('/uploads'),
        );
        final refresh = adapter.requests.singleWhere(
          (r) => r.path.endsWith('/refresh'),
        );
        expect(ticket.data['content_type'], mime);
        expect(refresh.data['content_type'], mime);
        if (!plan) {
          expect(
            ticket.data['filename'],
            mov ? 'walkthrough.mov' : 'walkthrough.mp4',
          );
        }
        if (mov || mode == 'MP4') {
          expect(build.data['video_mode'], 'phone');
          expect(build.data.containsKey('poses'), isFalse);
          final privateFile = File(asset!.framePaths.single);
          expect(privateFile.path, endsWith(mov ? '.mov' : '.mp4'));
          expect(privateFile.readAsBytesSync(), source.readAsBytesSync());
          await store.upsert('assets', asset!.toJson());
          final purge = LocalAccountPurge(
            store,
            capturesRoot: Directory('${root.path}/captures'),
            purgeCaches: () async {},
          );
          await purge.purge('other');
          expect(privateFile.existsSync(), isTrue);
          await purge.purge('owner');
          expect(privateFile.existsSync(), isFalse);
          expect(source.existsSync(), isTrue);
        }
        if (mode == 'phone') {
          expect(build.data, {
            'kind': 'splat',
            'video_mode': 'phone',
            'duration_s': 4.0,
            'poses': sidecar,
            'input_key': 'private',
          });
          expect(
            (await store.readAll('upload_queue')).single.containsKey('request'),
            isFalse,
          );
          expect(adapter.requests.first.data['source_mode'], 'video');
          expect(adapter.requests.first.data['visibility'], 'unlisted');
          expect(
            adapter.requests
                .where((o) => o != build)
                .any((o) => jsonEncode(o.data).contains('poses')),
            isFalse,
          );
        }
        expect(
          adapter.requests.any((o) => o.path.endsWith('/publish')),
          isFalse,
        );
      },
    );
  }
}
