import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/data/capture_providers.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/data/pano_capture_provider.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/frame_quality.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/overlap_residual.dart';
import 'package:tours360/features/capture/domain/stitching/preview_stitcher.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';
import 'package:tours360/features/capture/presentation/widgets/guided_preview.dart';
import 'package:tours360/features/capture/presentation/widgets/property_picker.dart';

import '../fakes.dart';
import 'fake_pano_capture.dart';
import 'pose_replay.dart';

/// Shared set-up of the guided capture controller tests (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Validation C1): a fake plugin, a pose feed, a
/// temp captures root, an in-memory store, a recording asset repository
/// and upload queue, an injectable quality evaluator and stitch runner.

/// A small K with the FOV of the main lens (4032×3024, f 2843.5): the
/// plan is the same, the fake previews are small.
IntrinsicsMsg smallMainK() => IntrinsicsMsg(
  fx: 2843.5 * 320 / 4032,
  fy: 2843.5 * 240 / 3024,
  cx: 160,
  cy: 120,
  width: 320,
  height: 240,
);

/// A small K with the FOV of the ultra-wide lens (f 1575 at 4032×3024).
IntrinsicsMsg smallUltraWideK() => IntrinsicsMsg(
  fx: 1575 * 320 / 4032,
  fy: 1575 * 240 / 3024,
  cx: 160,
  cy: 120,
  width: 320,
  height: 240,
);

CameraIntrinsics kOf(IntrinsicsMsg k) => CameraIntrinsics(
  fx: k.fx,
  fy: k.fy,
  cx: k.cx,
  cy: k.cy,
  width: k.width,
  height: k.height,
);

/// Quality of a sharp, mid-grey preview: the gate accepts it.
const goodQuality = FrameQuality(sharpness: 500, brightness: 0.5);

/// Quality the gate rejects as too dark.
const darkQuality = FrameQuality(sharpness: 500, brightness: 0.01);

/// Records each call and writes a small panorama and thumbnail. The report
/// flags [weakTargets] (reason `residual`), or the call throws [error].
class FakeStitchRunner {
  final List<List<PreviewFrameInput>> calls = [];
  final List<PreviewStitchOptions> options = [];
  List<int> weakTargets = const [];
  Object? error;

  Future<PreviewStitchResult> call(
    List<PreviewFrameInput> frames,
    List<GuidedTarget> targets,
    String outDir,
    PreviewStitchOptions opts,
  ) async {
    calls.add(List.of(frames));
    options.add(opts);
    final e = error;
    if (e != null) throw e;
    Directory(outDir).createSync(recursive: true);
    final pano = File('$outDir/$kPreviewPanoramaFile')
      ..writeAsBytesSync(fakeTexturedJpeg(64, 32));
    final thumb = File('$outDir/$kPreviewThumbnailFile')
      ..writeAsBytesSync(fakeTexturedJpeg(32, 16));
    return PreviewStitchResult(
      panoramaPath: pano.path,
      thumbnailPath: thumb.path,
      report: ResidualReport(
        frames: [
          for (final f in frames)
            FrameResidual(
              targetIndex: f.targetIndex,
              meanAbsDiff: weakTargets.contains(f.targetIndex) ? 25 : 3,
              overlapPx: 500,
              pairCount: 2,
              weak: weakTargets.contains(f.targetIndex)
                  ? WeakReason.residual
                  : null,
            ),
        ],
        coverageFraction: 0.97,
        coverageMask: Uint8List(8 * 4),
        maskWidth: 8,
        maskHeight: 4,
        weakTargets: List.of(weakTargets),
        weakReasons: {for (final t in weakTargets) t: WeakReason.residual},
      ),
      exposureScore: 80,
      sharpnessScore: 70,
      elapsedMs: 5,
      timings: const PreviewStitchTimings(
        decodeMs: 1,
        blendMs: 2,
        encodeMs: 1,
        residualMs: 1,
      ),
      decodedPixels: frames.length * 320 * 240,
    );
  }
}

/// An upload queue that records the room jobs it gets and runs nothing.
class RecordingUploadQueue extends UploadQueue {
  RecordingUploadQueue(LocalStore store)
    : super(
        store,
        FakeBackendApi(),
        getAsset: (_) async => null,
        saveAsset: (_) async {},
        connectivityChanges: const Stream.empty(),
      );

  final List<(ScanAsset, Room)> rooms = [];

  @override
  Future<void> enqueueRoom(ScanAsset asset, Room room) async =>
      rooms.add((asset, room));
}

class GuidedHarness {
  GuidedHarness({
    this.mode = CaptureMode.precise,
    IntrinsicsMsg? intrinsics,
    CapabilityMsg? capability,
    this.evaluate,
    this.realEvaluator = false,
    this.firstShotSettleS = 0,
  }) : _capability = capability,
       api = FakePanoHostApi(
         capability: capability,
         intrinsics:
             intrinsics ??
             (mode == CaptureMode.precise ? smallMainK() : smallUltraWideK()),
       ) {
    root = Directory.systemTemp.createTempSync('guided_capture');
    captures = Directory('${root.path}/captures');
    sessions = CaptureSessionStore(store);
    queue = RecordingUploadQueue(store);
    assets = LocalAssetRepository(
      store,
      enqueue: (a) async {
        if (enqueueErrors.isNotEmpty) throw enqueueErrors.removeAt(0);
        enqueued.add(a);
      },
    );
    container = _newContainer();
  }

  final CapabilityMsg? _capability;

  /// The quality evaluator; null: [qualities], then [goodQuality].
  final FrameQualityEvaluator? evaluate;

  /// Use the default evaluator (off the UI isolate).
  final bool realEvaluator;

  /// The first-shot settle time; 0 lets the first hold fire at once.
  final double firstShotSettleS;

  /// A provider container over the shared fakes, store and captures root,
  /// with a live guided controller (its launch check starts at once).
  ProviderContainer _newContainer() {
    final container = ProviderContainer(
      overrides: [
        guidedPreviewBuilderProvider.overrideWithValue(
          (_) => const SizedBox.expand(),
        ),
        panoCaptureProvider.overrideWithValue(fakePanoCapture(api, feed)),
        captureCapabilityProvider.overrideWith(
          (ref) async => _capability ?? api.capability,
        ),
        capturesRootProvider.overrideWithValue(captures),
        captureSessionStoreProvider.overrideWithValue(sessions),
        localStoreProvider.overrideWithValue(store),
        if (!realEvaluator)
          frameQualityEvaluatorProvider.overrideWithValue(
            evaluate ??
                (path) async =>
                    qualities.isEmpty ? goodQuality : qualities.removeAt(0),
          ),
        previewStitchRunnerProvider.overrideWithValue(stitch.call),
        guidedFirstShotSettleProvider.overrideWithValue(firstShotSettleS),
        assetRepositoryProvider.overrideWithValue(assets),
        uploadQueueProvider.overrideWithValue(queue),
        // For the screen tests: a signed-in owner and no property list.
        authRepositoryProvider.overrideWithValue(auth),
        myPropertiesProvider.overrideWith((ref) async => const []),
      ],
    );
    container.listen(guidedCaptureControllerProvider, (_, _) {});
    return container;
  }

  /// A process kill and a new launch: the controller goes, the store, the
  /// captures root and the fake plugin stay, and a new controller runs its
  /// launch check. The old controller stops the plugin as it goes.
  Future<void> relaunch() async {
    container.dispose();
    await Future<void>.delayed(Duration.zero);
    container = _newContainer();
    await c.resumeCheck;
  }

  final CaptureMode mode;
  final FakePanoHostApi api;
  final feed = FakePoseFeed();
  final store = InMemoryStore();
  final auth = FakeAuthRepository(user: harnessUser);
  final stitch = FakeStitchRunner();
  final enqueued = <ScanAsset>[];

  /// Errors the next `enqueueUpload` calls throw, in order.
  final enqueueErrors = <Object>[];

  /// Qualities the fake evaluator returns, in order; then [goodQuality].
  final qualities = <FrameQuality>[];
  late final Directory root;
  late final Directory captures;
  late final CaptureSessionStore sessions;
  late final RecordingUploadQueue queue;
  late final LocalAssetRepository assets;
  late ProviderContainer container;

  /// Platform time of the next pose (30 Hz).
  double clock = 100;

  /// Raw yaw of app yaw 0 (the yaw origin the first level pose sets).
  double yawOffsetDeg = kReplayYawOffsetDeg;

  GuidedCaptureController get c =>
      container.read(guidedCaptureControllerProvider.notifier)
        ..requestAndroidCamera = () async => true;
  GuidedCaptureState get s => container.read(guidedCaptureControllerProvider);
  CameraIntrinsics get k => kOf(api.intrinsics);

  /// A plugin pose aimed at app [yawDeg] / [pitchDeg], portrait hold. Precise
  /// poses are ARKit with a position; Quick poses are CoreMotion attitudes.
  PoseMsg poseAt(
    double yawDeg,
    double pitchDeg, {
    List<double> position = const [0, 0, 0],
    String tracking = 'good',
  }) {
    final logQ = portraitHoldQuat(yawDeg + yawOffsetDeg, pitchDeg);
    final t = clock;
    clock += 1 / 30;
    final precise = mode == CaptureMode.precise;
    // Android's independent device-to-world replay starts upright, aligned
    // with +Y. Rotate about world vertical, then pitch about device +X.
    final android = _capability?.device.platform == 'android';
    final q = android
        ? Quat.axisAngle(const [1, 0, 0], 90) *
              yawRotation(yawDeg + yawOffsetDeg) *
              Quat.axisAngle(const [1, 0, 0], pitchDeg)
        : precise
        ? logQ
        : deviceAttitudeForLogPose(logQ);
    return PoseMsg(
      qw: q.w,
      qx: q.x,
      qy: q.y,
      qz: q.z,
      px: precise ? position[0] : null,
      py: precise ? position[1] : null,
      pz: precise ? position[2] : null,
      frame: android
          ? PoseFrameMsg.androidDevice
          : precise
          ? PoseFrameMsg.arkitCamera
          : PoseFrameMsg.coremotionDevice,
      trackingQuality: tracking,
      timestampS: t,
    );
  }

  /// Adds [pose] and waits until no shot and no stitch is in flight.
  Future<void> feedPose(PoseMsg pose) async {
    feed.add(pose);
    await Future<void>.delayed(Duration.zero);
    await settle();
  }

  /// Waits until the controller is not in `shooting`, `checking` or
  /// `starting`.
  Future<void> settle() async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (const {
      GuidedPhase.shooting,
      GuidedPhase.checking,
      GuidedPhase.starting,
    }.contains(s.phase)) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError('controller stuck in ${s.phase}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Holds on [target] (app yaw) for up to [maxPoses] poses, until one shot
  /// was tried (accepted, rejected or failed) or shooting ends. Returns the
  /// poses fed.
  Future<int> holdOn(
    GuidedTarget target, {
    int maxPoses = 20,
    List<double> position = const [0, 0, 0],
  }) async {
    final shots = api.captureCalls.length;
    for (var i = 1; i <= maxPoses; i++) {
      await feedPose(
        poseAt(target.yawDeg, target.pitchDeg, position: position),
      );
      if (api.captureCalls.length != shots || s.phase != GuidedPhase.aiming) {
        return i;
      }
    }
    return maxPoses;
  }

  /// Feeds [count] still poses at app [yawDeg] / [pitchDeg] (for example
  /// to fill the 1.5 s pivot window, or to set the yaw origin).
  Future<void> dwell(
    double yawDeg,
    double pitchDeg, {
    required int count,
    List<double> position = const [0, 0, 0],
  }) async {
    for (var i = 0; i < count; i++) {
      await feedPose(poseAt(yawDeg, pitchDeg, position: position));
    }
  }

  /// Turns quickly away from the target and back, so the shutter needs a
  /// new hold.
  Future<void> wobble() async {
    for (final yaw in [40.0, 80.0, 40.0]) {
      await feedPose(poseAt(yaw, 0));
    }
  }

  /// Starts and waits for the plan.
  Future<void> start({String? intoAssetId, int? propertyId}) async {
    await c.start(mode, intoAssetId: intoAssetId, propertyId: propertyId);
    await settle();
  }

  /// Shoots every open target in order. Confirms the step-back before the
  /// nadir. Stops at a phase other than `aiming`.
  Future<void> shootAll() async {
    while (s.phase == GuidedPhase.aiming && s.currentTarget != null) {
      if (s.stepBackPending) c.confirmStepBack();
      final target = s.currentTarget!;
      final before = s.frames.length;
      await holdOn(target, maxPoses: 40);
      if (s.frames.length == before && s.phase == GuidedPhase.aiming) {
        throw StateError('no shot at target ${target.index}');
      }
    }
    await settle();
  }

  Future<void> dispose() async {
    container.dispose();
    await feed.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

/// The signed-in user of the harness (the screen's save reads it).
const harnessUser = AppUser(id: 'user-1', email: 'owner@example.com');

/// App yaw and pitch of a log pose.
({double yawDeg, double pitchDeg}) yawPitchOf(Quat q) => yawPitchFromLogPose(q);
