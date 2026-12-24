import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/wire_enums.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/core/upload/upload_queue.dart';

import 'support/panorama_api.dart';

/// Phase 5 AI spatial-navigation queue tests.
///
/// The spatial job is a SEPARATE, non-fatal job kind: it is enqueued at
/// publish, polls the backend job, and its failure NEVER marks the asset
/// failed or hides the published tour (regression).
class _FailingSpatialEnqueueStore extends LocalStore {
  _FailingSpatialEnqueueStore(super.dir);

  bool failNextSpatialEnqueue = true;

  @override
  Future<void> upsert(String collection, Map<String, dynamic> item) {
    if (failNextSpatialEnqueue &&
        collection == 'upload_queue' &&
        item['kind'] == 'spatial') {
      failNextSpatialEnqueue = false;
      return Future<void>.error(StateError('spatial enqueue write failed'));
    }
    return super.upsert(collection, item);
  }
}

class _FakeApi extends PanoramaApi {
  final spatialRequests = <String>[];

  /// Served by [getAiJob] for 'spatial-*' job ids (one per poll).
  final spatialPollResults = <Map<String, dynamic>>[];
  bool failSpatialPoll = false;

  @override
  Future<Map<String, dynamic>> requestSpatialAi(String tourId) async {
    calls.add('requestSpatial');
    spatialRequests.add(tourId);
    return {'id': 'spatial-job-1', 'status': 'pending'};
  }

  @override
  Future<AiJobSnapshotDto> getAiJob(String jobId) async {
    if (jobId.startsWith('job:')) return super.getAiJob(jobId);
    calls.add('getAiJob:$jobId');
    Map<String, dynamic> raw;
    if (jobId.startsWith('spatial')) {
      if (failSpatialPoll) throw StateError('poll failed');
      if (spatialPollResults.isEmpty) {
        raw = {'id': jobId, 'status': 'processing', 'progress': 40};
      } else {
        raw = spatialPollResults.removeAt(0);
      }
    } else {
      raw = {'id': jobId, 'status': 'processing', 'progress': 0};
    }
    final status = AIJobStatus.fromJson(raw['status']);
    return AiJobSnapshotDto(
      job: AiJobDto(
        id: jobId,
        jobType: AIJobType.spatialConnect,
        status: status,
        progress: (raw['progress'] as num?)?.toInt() ?? 0,
        errorMessage: raw['error_message'] as String?,
      ),
      result: raw['result'] is Map
          ? Map<String, dynamic>.from(raw['result'] as Map)
          : null,
      outputData: raw['output_data'] is Map
          ? Map<String, dynamic>.from(raw['output_data'] as Map)
          : const {},
    );
  }
}

void main() {
  late Directory dir;
  late LocalStore store;
  late _FakeApi api;
  late Map<String, ScanAsset> assets;
  late UploadQueue queue;

  ScanAsset makeAsset(String id, {String? panoPath, String? tourId}) =>
      ScanAsset(
        id: id,
        ownerId: 'u1',
        name: 'Room $id',
        status: AssetStatus.stitching,
        createdAt: DateTime(2026, 7, 23),
        panoramaPath: panoPath,
        remoteTourId: tourId,
      );

  void setUpQueue({
    required bool spatialAiEnabled,
    Duration pollDelay = Duration.zero,
    String? Function()? currentOwner,
  }) {
    queue = UploadQueue(
      store,
      api,
      storage: api.storage,
      getAsset: (id) async => assets[id],
      saveAsset: (a) async => assets[a.id] = a,
      connectivityChanges: const Stream.empty(),
      pollInterval: (_) => pollDelay,
      spatialAiEnabled: spatialAiEnabled,
      currentOwnerId: currentOwner,
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('spatial_queue_test');
    store = LocalStore(dir);
    api = _FakeApi();
    assets = {};
  });

  tearDown(() => dir.delete(recursive: true));

  Future<String> writePano() async {
    final f = File('${dir.path}/pano.jpg');
    await f.writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);
    return f.path;
  }

  test('retries spatial enqueue when the child store write fails', () async {
    final failingStore = _FailingSpatialEnqueueStore(dir);
    store = failingStore;
    setUpQueue(spatialAiEnabled: true);
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);

    await store.upsert('upload_queue', {
      'id': 'a1',
      'kind': 'asset',
      'assetId': 'a1',
      'step': 'createTour',
      'attempts': 0,
    });
    await queue.pump();

    var jobs = await store.readAll('upload_queue');
    expect(jobs.where((j) => j['kind'] == 'spatial'), isEmpty);
    expect(jobs.single['spatialEnqueued'], isNull);

    await store.upsert('upload_queue', {...jobs.single, 'nextRetryAt': 0});
    await queue.pump();
    jobs = await store.readAll('upload_queue');
    expect(jobs.any((j) => j['kind'] == 'spatial'), isTrue);
    expect(
      jobs.singleWhere((j) => j['kind'] == 'asset')['spatialEnqueued'],
      isTrue,
    );
  });

  test(
    'spatial job runs after publish when enabled and stores the score',
    () async {
      setUpQueue(spatialAiEnabled: true);
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.spatialPollResults.add({
        'id': 'spatial-job-1',
        'status': 'completed',
        'result': {
          'quality': {'overall_score': 88.4},
        },
      });

      await queue.enqueue(assets['a1']!);
      await queue.pump();
      await queue.pump(); // drive the spatial job (poll timer)

      expect(api.calls, contains('publish:tour'));
      expect(api.calls, contains('requestSpatial'));
      expect(api.spatialRequests.single, 'tour');

      final done = assets['a1']!;
      expect(done.status, AssetStatus.ready);
      expect(done.published, isTrue);
      expect(done.spatialAiPending, isFalse);
      expect(done.spatialAiFailed, isFalse);
      expect(done.spatialQualityScore, 88.4);
      expect(done.canViewTour, isTrue);
    },
  );

  test('spatial job is NOT enqueued when disabled', () async {
    setUpQueue(spatialAiEnabled: false); // default
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);

    await queue.enqueue(assets['a1']!);
    await queue.pump();

    expect(api.calls, isNot(contains('requestSpatial')));
    final jobs = await store.readAll('upload_queue');
    expect(jobs.where((j) => j['kind'] == 'spatial'), isEmpty);
    final done = assets['a1']!;
    expect(done.status, AssetStatus.ready);
    expect(done.spatialAiPending, isFalse);
  });

  test('uses output_data quality when the result field is absent', () async {
    setUpQueue(spatialAiEnabled: true);
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    api.spatialPollResults.add({
      'id': 'spatial-job-1',
      'status': 'completed',
      'output_data': {
        'quality': {'overall_score': 82.1},
      },
    });

    await queue.enqueue(assets['a1']!);
    await queue.pump();
    await queue.pump();

    expect(assets['a1']!.spatialQualityScore, 82.1);
  });

  test(
    'spatial job failure is non-fatal: tour stays published and viewable',
    () async {
      setUpQueue(spatialAiEnabled: true);
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano);
      api.spatialPollResults.add({
        'id': 'spatial-job-1',
        'status': 'failed',
        'error_message': 'AI provider unavailable',
      });

      await queue.enqueue(assets['a1']!);
      await queue.pump();
      await queue.pump();

      final done = assets['a1']!;
      // Regression: AI failure never hides or breaks the published tour.
      expect(done.status, AssetStatus.ready);
      expect(done.published, isTrue);
      expect(done.canViewTour, isTrue);
      expect(done.spatialAiPending, isFalse);
      expect(done.spatialAiFailed, isTrue);
      final jobs = await store.readAll('upload_queue');
      final spatialJob = jobs.singleWhere((j) => j['kind'] == 'spatial');
      expect(spatialJob['step'], 'spatialFailed');
    },
  );

  test('retry after spatial failure re-requests and recovers', () async {
    setUpQueue(spatialAiEnabled: true);
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    api.spatialPollResults.add({'id': 'spatial-job-1', 'status': 'failed'});

    await queue.enqueue(assets['a1']!);
    await queue.pump();
    await queue.pump();
    expect(assets['a1']!.spatialAiFailed, isTrue);

    // Manual retry: a fresh spatial job is requested and completes.
    api.spatialPollResults.add({
      'id': 'spatial-job-2',
      'status': 'completed',
      'result': {
        'quality': {'overall_score': 91.0},
      },
    });
    await queue.retry('a1');
    await queue.pump();
    await queue.pump();

    expect(api.spatialRequests.length, 2);
    final done = assets['a1']!;
    expect(done.spatialAiFailed, isFalse);
    expect(done.spatialQualityScore, 91.0);
    expect(done.canViewTour, isTrue);
  });

  test(
    'resumes polling an existing spatial job without re-requesting',
    () async {
      setUpQueue(spatialAiEnabled: true);
      final pano = await writePano();
      assets['a1'] = makeAsset('a1', panoPath: pano, tourId: 'tour');
      // Simulate a crash after the request landed: job id persisted, step
      // still 'requestSpatial'.
      await store.upsert('upload_queue', {
        'id': 'spatial-a1',
        'kind': 'spatial',
        'assetId': 'a1',
        'step': 'requestSpatial',
        'attempts': 0,
        'spatialJobId': 'spatial-job-1',
      });
      api.spatialPollResults.add({
        'id': 'spatial-job-1',
        'status': 'completed',
        'result': {
          'quality': {'overall_score': 77.0},
        },
      });

      await queue.pump();
      await queue.pump();

      expect(api.calls.where((c) => c == 'requestSpatial'), isEmpty);
      expect(assets['a1']!.spatialQualityScore, 77.0);
    },
  );

  test('persists the spatial job id before polling can fail', () async {
    setUpQueue(spatialAiEnabled: true);
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    api.failSpatialPoll = true;

    await queue.enqueue(assets['a1']!);
    await queue.pump();

    final jobs = await store.readAll('upload_queue');
    final spatialJob = jobs.singleWhere((j) => j['kind'] == 'spatial');
    expect(spatialJob['spatialJobId'], 'spatial-job-1');
    expect(spatialJob['step'], 'pollSpatial');
  });

  test('unknown spatial steps become a terminal non-fatal failure', () async {
    setUpQueue(spatialAiEnabled: true);
    assets['a1'] = makeAsset('a1', tourId: 'tour');
    await store.upsert('upload_queue', {
      'id': 'spatial-a1',
      'kind': 'spatial',
      'assetId': 'a1',
      'step': 'unexpectedStep',
      'attempts': 7,
    });

    await queue.pump();

    final job = (await store.readAll('upload_queue')).single;
    expect(job['step'], 'spatialFailed');
    expect(job['lastStep'], 'unexpectedStep');
    expect(job['lastError'], contains('unknown spatial upload step'));
    expect(assets['a1']!.spatialAiFailed, isTrue);
  });

  test(
    'a spatial poll clears retry state and keeps its own poll budget',
    () async {
      setUpQueue(spatialAiEnabled: true, pollDelay: const Duration(minutes: 1));
      assets['a1'] = makeAsset('a1', tourId: 'tour');
      await store.upsert('upload_queue', {
        'id': 'spatial-a1',
        'kind': 'spatial',
        'assetId': 'a1',
        'step': 'pollSpatial',
        'spatialJobId': 'spatial-job-1',
        'pollCount': 12,
        'attempts': 7,
        'authHolds': 7,
        'nextRetryAt': 1,
        'lastError': 'Network timeout',
      });
      final before = DateTime.now().millisecondsSinceEpoch;

      await queue.pump();
      await queue.pump();

      final job = (await store.readAll('upload_queue')).single;
      expect(job['step'], 'pollSpatial');
      expect(job['pollCount'], 13);
      expect(job['nextPollAt'], greaterThan(before));
      expect(job['attempts'], 0);
      expect(job['authHolds'], isNull);
      expect(job['nextRetryAt'], isNull);
      expect(job['lastError'], isNull);
      expect(
        api.calls.where((c) => c == 'getAiJob:spatial-job-1'),
        hasLength(1),
      );
    },
  );

  for (final switched in [false, true]) {
    test(
      'recovery failure wakes only the returning owner (switched: $switched)',
      () async {
        var owner = 'u1';
        setUpQueue(
          spatialAiEnabled: true,
          currentOwner: () => owner,
          pollDelay: const Duration(minutes: 1),
        );
        addTearDown(queue.dispose);
        assets['a1'] = makeAsset('a1', tourId: 'tour');
        await store.upsert('upload_queue', {
          'id': 'spatial-a1',
          'kind': 'spatial',
          'assetId': 'a1',
          'step': 'pollSpatial',
          'spatialJobId': 'spatial-job-1',
          'nextPollAt': 1,
        });
        queue.accountChanged();
        final failure = FileSystemException('unrelated quarantine failure');
        await expectLater(
          queue.resumeAfterSignIn(owner, () async {
            if (switched) owner = 'u2';
            throw failure;
          }),
          throwsA(same(failure)),
        );
        expect(
          api.calls,
          switched ? isEmpty : equals(['getAiJob:spatial-job-1']),
        );
      },
    );
  }

  for (final deadline in ['nextRetryAt', 'nextPollAt']) {
    test(
      'spatial $deadline survives restart, repeated pumps and owner changes',
      () async {
        var owner = 'u1';
        setUpQueue(spatialAiEnabled: true, currentOwner: () => owner);
        assets['a1'] = makeAsset('a1', tourId: 'tour');
        final job = {
          'id': 'spatial-a1',
          'kind': 'spatial',
          'assetId': 'a1',
          'step': 'pollSpatial',
          'spatialJobId': 'spatial-job-1',
          'attempts': 2,
          'pollCount': 12,
          deadline: DateTime.now()
              .add(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
        };
        await store.upsert('upload_queue', job);

        await queue.dispose();
        store = LocalStore(dir);
        setUpQueue(spatialAiEnabled: true, currentOwner: () => owner);
        final alarms = <Timer>[];
        await runZoned(
          () async {
            for (var i = 0; i < 3; i++) {
              await queue.pump();
              expect(alarms.where((timer) => timer.isActive), hasLength(1));
              expect(api.calls, isEmpty);
            }
            expect((await store.readAll('upload_queue')).single, job);

            owner = 'u2';
            queue.accountChanged();
            await queue.pump();
            expect(alarms.where((timer) => timer.isActive), isEmpty);
            expect(api.calls, isEmpty);

            owner = 'u1';
            queue.accountChanged();
            await queue.pump();
            expect(alarms.where((timer) => timer.isActive), hasLength(1));
            await queue.dispose();
            expect(alarms.where((timer) => timer.isActive), isEmpty);
          },
          zoneSpecification: ZoneSpecification(
            createTimer: (self, parent, zone, duration, callback) {
              final timer = parent.createTimer(zone, duration, callback);
              if (duration > const Duration(seconds: 1)) alarms.add(timer);
              return timer;
            },
          ),
        );
      },
    );
  }

  test(
    'a failed spatial poll consumes one attempt before its retry deadline',
    () async {
      setUpQueue(spatialAiEnabled: true);
      addTearDown(queue.dispose);
      assets['a1'] = makeAsset('a1', tourId: 'tour');
      await store.upsert('upload_queue', {
        'id': 'spatial-a1',
        'kind': 'spatial',
        'assetId': 'a1',
        'step': 'pollSpatial',
        'spatialJobId': 'spatial-job-1',
        'pollCount': 5,
      });
      api.failSpatialPoll = true;
      for (var i = 0; i < 12; i++) {
        await queue.pump();
      }
      final job = (await store.readAll('upload_queue')).single;
      expect(api.calls, ['getAiJob:spatial-job-1']);
      expect(job['attempts'], 1);
      expect(job['pollCount'], 5);
      expect(job['step'], 'pollSpatial');
      await store.upsert('upload_queue', {...job, 'nextRetryAt': 0});
      api.failSpatialPoll = false;
      api.spatialPollResults.add({'status': 'completed'});
      await queue.pump();
      expect(api.calls, ['getAiJob:spatial-job-1', 'getAiJob:spatial-job-1']);
      expect((await store.readAll('upload_queue')).single['step'], 'done');
    },
  );

  test('preserves the spatial poll cap when resuming a stored job', () async {
    setUpQueue(spatialAiEnabled: true);
    assets['a1'] = makeAsset('a1', tourId: 'tour');
    await store.upsert('upload_queue', {
      'id': 'spatial-a1',
      'kind': 'spatial',
      'assetId': 'a1',
      'step': 'requestSpatial',
      'attempts': 0,
      'spatialJobId': 'spatial-job-1',
      'pollCount': 60,
    });

    await queue.pump();

    final job = (await store.readAll('upload_queue')).single;
    expect(job['step'], 'spatialFailed');
    expect(job['pollCount'], 61);
    expect(assets['a1']!.spatialAiFailed, isTrue);
    expect(api.calls, contains('getAiJob:spatial-job-1'));
  });

  test('poll give-up marks spatialAiFailed but keeps the tour live', () async {
    setUpQueue(spatialAiEnabled: true);
    final pano = await writePano();
    assets['a1'] = makeAsset('a1', panoPath: pano);
    // The fake returns 'processing' forever: the poll budget is exhausted.
    await queue.enqueue(assets['a1']!);
    // Drive the drain until the spatial job reaches its terminal state.
    var spatialDone = false;
    for (var i = 0; i < 200 && !spatialDone; i++) {
      await queue.pump();
      await Future<void>.delayed(const Duration(milliseconds: 1));
      final jobs = await store.readAll('upload_queue');
      spatialDone = jobs.any(
        (j) => j['kind'] == 'spatial' && j['step'] == 'spatialFailed',
      );
    }

    final done = assets['a1']!;
    expect(done.spatialAiFailed, isTrue);
    expect(done.status, AssetStatus.ready);
    expect(done.canViewTour, isTrue);
    final jobs = await store.readAll('upload_queue');
    final spatialJob = jobs.singleWhere((j) => j['kind'] == 'spatial');
    expect(spatialJob['step'], 'spatialFailed');
  });

  test(
    'spatial connection posts only the tour path and reads the job',
    () async {
      final dio = Dio();
      addTearDown(dio.close);
      late RequestOptions request;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            request = options;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: const {
                  'job': {'id': 'job-1'},
                },
              ),
            );
          },
        ),
      );
      final job = await BackendApi(dio).requestSpatialAi('tour-1');
      expect(request.method, 'POST');
      expect(request.path, '/ai/tours/tour-1/connect-spatial');
      expect(request.queryParameters, isEmpty);
      expect(request.data, isNull);
      expect(job['id'], 'job-1');
    },
  );

  test(
    'spatial completion preserves the local scene and capture metrics',
    () async {
      setUpQueue(spatialAiEnabled: true);
      final pano = await writePano();
      assets['a1'] = ScanAsset(
        id: 'a1',
        ownerId: 'u1',
        name: 'Room a1',
        status: AssetStatus.stitching,
        createdAt: DateTime(2026, 7, 23),
        panoramaPath: pano,

        captureCoveragePercent: 96.2,
        captureSeamScore: 81.0,
        captureExposureScore: 88.0,
        captureSharpnessScore: 60.0,
        captureFrameCount: 24,
        captureLowQualityCount: 2,
        capturePlanTargetCount: 24,
        captureSkippedCount: 1,
      );
      api.spatialPollResults.add({
        'id': 'spatial-job-1',
        'status': 'completed',
        'result': {
          'quality': {'overall_score': 90.0},
        },
      });

      await queue.enqueue(assets['a1']!);
      await queue.pump();
      await queue.pump();

      expect(api.spatialRequests.single, 'tour');
      final saved = assets['a1']!;
      expect(saved.remoteSceneId, 'scene-k-0');
      expect(saved.captureCoveragePercent, 96.2);
      expect(saved.captureSeamScore, 81.0);
      expect(saved.captureExposureScore, 88.0);
      expect(saved.captureSharpnessScore, 60.0);
      expect(saved.captureFrameCount, 24);
      expect(saved.captureLowQualityCount, 2);
      expect(saved.capturePlanTargetCount, 24);
      expect(saved.captureSkippedCount, 1);
      expect(saved.spatialQualityScore, 90.0);
    },
  );

  test('ScanAsset round-trips capture metrics and spatial state', () {
    final asset = ScanAsset(
      id: 'a1',
      ownerId: 'u1',
      name: 'Room',
      status: AssetStatus.ready,
      createdAt: DateTime(2026, 7, 23),
      captureCoveragePercent: 96.2,
      captureSeamScore: 81.0,
      captureExposureScore: 88.0,
      captureSharpnessScore: 60.0,
      captureFrameCount: 24,
      captureLowQualityCount: 2,
      capturePlanTargetCount: 24,
      captureSkippedCount: 1,
      spatialAiPending: true,
      spatialAiFailed: false,
      spatialQualityScore: 88.4,
      published: true,
    );

    final restored = ScanAsset.fromJson(asset.toJson());
    expect(restored.captureCoveragePercent, 96.2);
    expect(restored.captureSeamScore, 81.0);
    expect(restored.captureExposureScore, 88.0);
    expect(restored.captureSharpnessScore, 60.0);
    expect(restored.captureFrameCount, 24);
    expect(restored.captureLowQualityCount, 2);
    expect(restored.capturePlanTargetCount, 24);
    expect(restored.captureSkippedCount, 1);
    expect(restored.spatialAiPending, isTrue);
    expect(restored.spatialAiFailed, isFalse);
    expect(restored.spatialQualityScore, 88.4);
  });

  test('legacy ScanAsset JSON defaults the new fields safely', () {
    final restored = ScanAsset.fromJson({
      'id': 'a1',
      'ownerId': 'u1',
      'name': 'Room',
      'status': 'ready',
      'createdAt': '2026-07-23T00:00:00.000Z',
      'published': true,
    });
    expect(restored.captureCoveragePercent, isNull);
    expect(restored.captureFrameCount, isNull);
    expect(restored.spatialAiPending, isFalse);
    expect(restored.spatialAiFailed, isFalse);
    expect(restored.spatialQualityScore, isNull);
    expect(restored.published, isTrue);
  });
}
