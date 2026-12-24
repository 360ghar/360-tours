import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_quality.dart';
import 'package:tours360/features/capture/domain/stitching/stitcher_service.dart';
import 'package:tours360/features/capture/presentation/capture_controller.dart';

import 'support/panorama_api.dart';

class _FakeStitcher extends StitcherService {
  _FakeStitcher({required this.outDir, this.fail = false});

  final String outDir;
  final bool fail;

  /// Number of [stitch] calls.
  int calls = 0;

  @override
  Future<StitchResult> stitch({
    required List<String> framePaths,
    required List<FrameOrientation> orientations,
    required String outDir,
    CameraProfile? profile,
    List<bool>? lowQualityFlags,
    bool preferDevice = true,
    int? blendWidth,
    int? blendHeight,
  }) async {
    calls++;
    if (fail) throw StateError('stitch boom');
    final pano = '$outDir/panorama.jpg';
    await File(pano).writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);
    await File('$outDir/thumb.jpg').writeAsBytes([0xFF, 0xD8, 0xFF, 0xD9]);
    return StitchResult(
      panoramaPath: pano,
      thumbnailPath: '$outDir/thumb.jpg',
      metrics: const PanoramaMetrics(
        width: 2,
        height: 1,
        coveragePercent: 100,
        horizontalCoveragePercent: 100,
        verticalCoveragePercent: 100,
        sharpnessScore: 100,
        overallScore: 100,
      ),
    );
  }
}

void main() {
  late ProviderContainer container;
  late CaptureController controller;

  setUp(() {
    container = ProviderContainer();
    controller = container.read(captureControllerProvider.notifier);
  });

  tearDown(() => container.dispose());

  test('skip on last target with too few frames sets needMoreShots', () {
    controller.setStateForTest(
      CaptureState(
        phase: CapturePhase.aiming,
        targetIndex: kFallbackCapturePlan.total - 1,
        plan: kFallbackCapturePlan,
        framePaths: const ['a', 'b', 'c'],
      ),
    );
    controller.skipTarget();
    final state = container.read(captureControllerProvider);
    expect(state.phase, CapturePhase.aiming);
    expect(state.needMoreShots, isTrue);
    expect(state.targetIndex, kFallbackCapturePlan.total - 1);
  });

  test('skip on last target with >= 4 frames goes to review', () {
    controller.setStateForTest(
      CaptureState(
        phase: CapturePhase.aiming,
        targetIndex: kFallbackCapturePlan.total - 1,
        plan: kFallbackCapturePlan,
        framePaths: const ['a', 'b', 'c', 'd'],
      ),
    );
    controller.skipTarget();
    final state = container.read(captureControllerProvider);
    expect(state.phase, CapturePhase.review);
    expect(state.needMoreShots, isFalse);
  });

  test('skip mid-sequence advances targetIndex without review', () {
    controller.setStateForTest(
      const CaptureState(
        phase: CapturePhase.aiming,
        targetIndex: 2,
        framePaths: ['a'],
      ),
    );
    controller.skipTarget();
    final state = container.read(captureControllerProvider);
    expect(state.phase, CapturePhase.aiming);
    expect(state.targetIndex, 3);
    expect(state.needMoreShots, isFalse);
  });

  test('a device with no camera is cameraUnavailable, not unexpected '
      '(review F40)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/camera');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'availableCameras' ? <Object>[] : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await controller.initialize();

    final state = container.read(captureControllerProvider);
    expect(state.phase, CapturePhase.error);
    expect(state.errorKind, CaptureErrorKind.cameraUnavailable);
  });

  test('leaving the error phase clears the error kind and detail '
      '(review F61)', () {
    const failed = CaptureState(
      phase: CapturePhase.error,
      errorKind: CaptureErrorKind.cameraUnavailable,
      errorDetail: 'busy',
    );
    final retried = failed.copyWith(phase: CapturePhase.aiming);
    expect(retried.errorKind, isNull);
    expect(retried.errorDetail, isNull);
    // In the error phase the fields stay.
    expect(failed.copyWith(dwellProgress: 0.5).errorKind, failed.errorKind);
  });

  group('resume failure flag (no user text in the controller)', () {
    test('blocks skipTarget until dismissed, then aiming resumes', () {
      controller.setStateForTest(
        const CaptureState(
          phase: CapturePhase.aiming,
          targetIndex: 2,
          resumeFailed: true,
        ),
      );
      controller.skipTarget();
      expect(container.read(captureControllerProvider).targetIndex, 2);

      controller.dismissResumeError();
      final state = container.read(captureControllerProvider);
      expect(state.resumeFailed, isFalse);
      expect(state.phase, CapturePhase.aiming);

      controller.skipTarget();
      expect(container.read(captureControllerProvider).targetIndex, 3);
    });

    test('dismissResumeError does nothing without a failure', () {
      controller.setStateForTest(
        const CaptureState(phase: CapturePhase.initializing),
      );
      controller.dismissResumeError();
      expect(
        container.read(captureControllerProvider).phase,
        CapturePhase.initializing,
      );
    });
  });

  group('retryStitch', () {
    late Directory dir;
    late LocalStore store;
    late LocalAssetRepository repo;
    late UploadQueue queue;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('retry_test');
      store = LocalStore(dir);
      // Lazy closures: the queue and the repo are mutually wired, exactly
      // like main.dart's composition root.
      final api = PanoramaApi();
      queue = UploadQueue(
        store,
        api,
        storage: api.storage,
        getAsset: (id) => repo.getAsset(id),
        saveAsset: (a) => repo.saveAsset(a),
        getRooms: (assetId) => repo.getRooms(assetId),
        saveRoom: (r) => repo.saveRoom(r),
        connectivityChanges: const Stream.empty(),
      );
      repo = LocalAssetRepository(store, enqueue: queue.enqueue);
    });

    tearDown(() => dir.delete(recursive: true));

    ScanAsset failedAsset() => ScanAsset(
      id: 'a1',
      ownerId: 'u1',
      name: 'Room a1',
      status: AssetStatus.failed,
      createdAt: DateTime(2026, 7, 23),
      framePaths: ['${dir.path}/frame_0.jpg'],
      frameOrientations: const [FrameOrientation(yaw: 0, pitch: 0)],
    );

    test('re-stitches a failed asset and enqueues the upload', () async {
      await repo.saveAsset(failedAsset());
      final error = await retryStitch(
        asset: failedAsset(),
        assets: repo,
        queue: queue,
        outDir: '${dir.path}/out',
        stitcher: _FakeStitcher(outDir: '${dir.path}/out'),
      );
      expect(error, isNull);
      final saved = await repo.getAsset('a1');
      expect(saved!.status, AssetStatus.stitching);
      expect(saved.panoramaPath, '${dir.path}/out/panorama.jpg');
      // The enqueued job runs the full pipeline to ready.
      await queue.pump();
      expect((await repo.getAsset('a1'))!.status, AssetStatus.ready);
    });

    test('surfaces a clear message when stitching fails again', () async {
      await repo.saveAsset(failedAsset());
      final error = await retryStitch(
        asset: failedAsset(),
        assets: repo,
        queue: queue,
        outDir: '${dir.path}/out',
        stitcher: _FakeStitcher(outDir: '${dir.path}/out', fail: true),
      );
      expect(error, contains('Stitching failed'));
      expect(error, contains('stitch boom'));
      expect((await repo.getAsset('a1'))!.status, AssetStatus.failed);
    });

    test('refuses a guided asset: no stitch, no save, no upload', () async {
      final guided = failedAsset().copyWith(
        captureLogDir: '${dir.path}/captures/1',
      );
      await repo.saveAsset(guided);
      final stitcher = _FakeStitcher(outDir: '${dir.path}/out');
      final error = await retryStitch(
        asset: guided,
        assets: repo,
        queue: queue,
        outDir: '${dir.path}/out',
        stitcher: stitcher,
      );
      expect(error, isNotNull);
      expect(stitcher.calls, 0);
      expect(await store.readAll('assets'), [guided.toJson()]);
      expect(await store.readAll('upload_queue'), isEmpty);
    });

    test('refuses an asset without captured frames', () async {
      await repo.saveAsset(failedAsset().copyWith(framePaths: []));
      final error = await retryStitch(
        asset: failedAsset().copyWith(framePaths: []),
        assets: repo,
        queue: queue,
      );
      expect(error, contains('No captured frames'));
      expect((await repo.getAsset('a1'))!.status, AssetStatus.failed);
    });
  });

  group('sweepOrphanedCaptures', () {
    test('deletes only old, unreferenced capture directories', () async {
      final dir = await Directory.systemTemp.createTemp('sweep_test');
      addTearDown(() => dir.delete(recursive: true));
      final captures = Directory('${dir.path}/captures');

      // Session dirs are named with their creation epoch-ms (the same scheme
      // capture_controller uses); old sessions get small/old timestamps.
      final oldOrphan = Directory('${captures.path}/1111');
      await oldOrphan.create(recursive: true);
      await File('${oldOrphan.path}/frame_0.jpg').writeAsBytes([1]);

      final young = Directory(
        '${captures.path}/${DateTime.now().millisecondsSinceEpoch}',
      );
      await young.create(recursive: true);
      await File('${young.path}/frame_0.jpg').writeAsBytes([1]);

      final oldReferenced = Directory('${captures.path}/3333');
      await oldReferenced.create(recursive: true);
      final refPath = '${oldReferenced.path}/frame_0.jpg';
      await File(refPath).writeAsBytes([1]);

      final store = LocalStore(dir);
      await store.upsert('assets', {
        'id': 'a1',
        'ownerId': 'u1',
        'name': 'n',
        'type': 'pano360',
        'status': 'ready',
        'createdAt': DateTime(2026, 7, 23).toIso8601String(),
        'framePaths': [refPath],
      });

      await sweepOrphanedCaptures(store: store, docsDir: dir);

      expect(
        await oldOrphan.exists(),
        isFalse,
        reason: 'old + unreferenced capture dirs are swept',
      );
      expect(
        await young.exists(),
        isTrue,
        reason: 'fresh sessions must never be swept',
      );
      expect(
        await oldReferenced.exists(),
        isTrue,
        reason: 'frames referenced by an asset are kept for cloud re-stitch',
      );
    });
  });

  group('sweepOrphanedCaptures and guided sessions', () {
    test(
      'keeps a folder named by captureLogDir and the active_guided folder',
      () async {
        final dir = await Directory.systemTemp.createTemp('sweep_g');
        addTearDown(() => dir.delete(recursive: true));
        Directory session(String name) {
          final d = Directory('${dir.path}/captures/$name')
            ..createSync(recursive: true);
          File('${d.path}/frames/0000.jpg')
            ..createSync(recursive: true)
            ..writeAsBytesSync([1]);
          return d;
        }

        final saved = session('7777');
        final active = session('8888');
        final orphan = session('9999');
        final store = LocalStore(dir);
        await store.upsert('assets', {
          'id': 'a1',
          'ownerId': 'u1',
          'name': 'n',
          'type': 'pano360',
          'status': 'ready',
          'createdAt': DateTime(2026, 7, 23).toIso8601String(),
          'captureLogDir': saved.path,
        });
        // The guided record is read raw: an unreadable record (no mode)
        // still keeps its folder.
        await store.upsert('capture_sessions', {
          'id': 'active_guided',
          'sessionDir': active.path,
        });

        await sweepOrphanedCaptures(store: store, docsDir: dir);

        expect(saved.existsSync(), isTrue);
        expect(active.existsSync(), isTrue);
        expect(orphan.existsSync(), isFalse);
      },
    );
  });

  group('sweepOrphanedCaptures and set-aside data', () {
    test('keeps frames that a quarantined record owns', () async {
      final dir = await Directory.systemTemp.createTemp('sweep_q');
      addTearDown(() => dir.delete(recursive: true));
      final old = Directory('${dir.path}/captures/4444');
      await old.create(recursive: true);
      final frame = '${old.path}/frame_0.jpg';
      await File(frame).writeAsBytes([1]);
      final store = LocalStore(dir);
      await store.upsert('assets_quarantine', {
        'id': 'q1',
        'record': {
          'id': 'a9',
          'framePaths': [frame],
        },
      });

      await sweepOrphanedCaptures(store: store, docsDir: dir);

      expect(await old.exists(), isTrue);
    });

    test('a malformed quarantined record does not stop the cleanup', () async {
      final dir = await Directory.systemTemp.createTemp('sweep_m');
      addTearDown(() => dir.delete(recursive: true));
      final old = Directory('${dir.path}/captures/6666');
      await old.create(recursive: true);
      await File('${old.path}/frame_0.jpg').writeAsBytes([1]);
      final store = LocalStore(dir);
      await store.upsert('assets_quarantine', {
        'id': 'q2',
        'record': {'id': 'a8', 'framePaths': 'not a list'},
      });

      await sweepOrphanedCaptures(store: store, docsDir: dir);

      expect(await old.exists(), isFalse);
    });

    test(
      'deletes nothing while a corrupt collection file waits for restore',
      () async {
        final dir = await Directory.systemTemp.createTemp('sweep_c');
        addTearDown(() => dir.delete(recursive: true));
        final old = Directory('${dir.path}/captures/5555');
        await old.create(recursive: true);
        await File('${old.path}/frame_0.jpg').writeAsBytes([1]);
        await File('${dir.path}/assets.json.corrupt-1').writeAsString('{}');

        await sweepOrphanedCaptures(store: LocalStore(dir), docsDir: dir);

        expect(await old.exists(), isTrue);
      },
    );
  });
}
