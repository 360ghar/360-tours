import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/capture_paths.dart';
import '../data/capture_providers.dart';
import '../data/capture_session_store.dart';
import '../data/guided_camera.dart';
import '../data/map_anchor_store.dart';
import '../data/pano_frame_mapping.dart';
import '../domain/camera_intrinsics.dart';
import '../domain/capture_log.dart';
import '../domain/capture_mode.dart';
import '../domain/capture_targets.dart';
import '../domain/coverage_grid.dart';
import '../domain/frame_quality.dart';
import '../domain/guided_plan.dart';
import '../domain/guided_session.dart';
import '../domain/stitching/preview_stitcher.dart';
import 'guided_aim.dart';
import 'guided_frames.dart';
import 'guided_resume.dart';

part 'guided_run_resume.dart';

/// The result of one shot.
class ShotOutcome {
  const ShotOutcome.accepted(GuidedFrame this.frame, {this.rejection});
  const ShotOutcome.rejected(FrameRejectionReason this.rejection)
    : frame = null;

  /// The accepted frame; null when the quality gate rejected the shot.
  final GuidedFrame? frame;

  /// Why the gate rejected the shot, or why an accepted frame is low
  /// quality (hysteresis).
  final FrameRejectionReason? rejection;

  bool get accepted => frame != null;
}

/// One running guided session: the plugin session, the pose pipeline, the
/// accepted frames, the coverage grid and the progress record (ExecPlan
/// `ws1-m1-1-capture-ux.md`, C1). The controller maps its results to
/// state. [reopen] rebuilds a run from disk after a kill and [restart]
/// starts the plugin again on a run (C2); neither deletes a file when it
/// fails.
class GuidedRun {
  GuidedRun._({
    required this.capture,
    required this.store,
    required this.aim,
    required this.frames,
    required this.k,
    required this._record,
  });

  final PanoCapture capture;
  final CaptureSessionStore store;
  final GuidedAim aim;
  final GuidedFrames frames;
  InitialBearing? initialBearing;

  /// K of the stored frames (`startSession`).
  final CameraIntrinsics k;
  final CoverageGrid coverage = CoverageGrid();

  /// Targets still to shoot, in visit order; the first is current.
  final List<int> queue = [];

  /// Targets skipped with no frame.
  final Set<int> skipped = {};

  GuidedSessionRecord _record;
  StreamSubscription<PoseMsg>? _poses;
  bool _live = true;
  bool _closed = false;
  bool _lockTried = false;
  int _rejects = 0;

  /// Set while a new plugin session waits for "Continue" (C2).
  GuidedReanchor? _reanchor;

  GuidedSessionRecord get record => _record;
  GuidedPlan get plan => _record.plan;
  String get sessionDir => _record.sessionDir;

  /// The plugin session runs (started, not stopped).
  bool get live => _live;

  /// The lock before the first shot was tried (it runs once per plugin
  /// session).
  bool get lockTried => _lockTried;

  /// Creates `<root>/<epochMs>/`, listens to poses, starts the plugin in
  /// [mode], plans the targets from the session K and saves the record.
  /// On failure it stops the plugin, deletes the new folder and rethrows.
  static Future<GuidedRun> open({
    required PanoCapture capture,
    required CaptureSessionStore store,
    required Directory root,
    required CaptureMode mode,
    required CapabilityMsg capability,
    required void Function(PoseMsg) onPose,
    required VoidCallback onLost,
    required Future<bool> Function()? requestLocation,
    required bool Function() current,
    String? intoAssetId,
    int? propertyId,
    String? ownerId,
  }) async {
    final dir = createCaptureDirectory(root);
    StreamSubscription<PoseMsg>? poses;
    try {
      final bearing = await CaptureSidecars(root, dir.path).readOnce(
        capture: capture,
        requestLocation: requestLocation,
        current: current,
      );
      if (!current()) throw StateError('Capture ended');
      poses = watchCameraPoses(capture, onPose, onLost);
      final k = await openGuidedCamera(
        capture,
        mode,
        dir.path,
        capability.device.platform,
        expectedRotation: capability.sensorOrientationDeg,
      );
      if (!current()) throw StateError('Capture ended');
      final record = GuidedSessionRecord(
        sessionId: const Uuid().v4(),
        sessionDir: dir.path,
        mode: mode,
        createdAt: DateTime.now().toUtc(),
        plan: GuidedPlan.forProfile(
          CameraProfile.fromIntrinsics(k, name: mode.wire),
        ),
        intoAssetId: intoAssetId,
        propertyId: propertyId,
        ownerId: ownerId,
      );
      await store.saveGuided(record);
      final run =
          GuidedRun._(
              capture: capture,
              store: store,
              aim: GuidedAim(
                hasPosition: mode.hasPosition,
                sensorOrientationDeg: k.sensorOrientationDeg,
              ),
              frames: GuidedFrames(
                sessionDir: dir.path,
                sessionId: record.sessionId,
                createdAt: record.createdAt,
                mode: mode,
                device: deviceFromMsg(capability.device),
              ),
              k: k,
              record: record,
            )
            .._poses = poses
            ..initialBearing = bearing;
      run.queue.addAll([for (final t in record.plan.targets) t.index]);
      return run;
    } on Object {
      await poses?.cancel();
      if (poses != null) await _stopQuietly(capture);
      try {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      } on FileSystemException {
        // The orphan sweep removes it later.
      }
      rethrow;
    }
  }

  /// Locks exposure, white balance and focus with 50 Hz antibanding, once
  /// per plugin session. Returns the result, or null when the lock failed (the
  /// capture goes on; frames then carry `locked: false`). A refused
  /// permission rethrows.
  Future<LockResultMsg?> lockOnce() async {
    _lockTried = true;
    try {
      return await capture.lock(antibanding50Hz: true);
    } on PanoCaptureException catch (e) {
      if (e.code == PanoCaptureException.permissionDenied) rethrow;
      debugPrint('guided capture: lock failed: $e');
      return null;
    }
  }

  /// Takes one shot of [target] with a preview, runs [evaluate] on the
  /// preview and the quality gate with hysteresis. A rejected shot deletes
  /// both files. An accepted shot replaces the target's old frame (its
  /// files are deleted), paints the coverage, sets the pivot anchor if
  /// unset, and writes `session.json` and the record. Errors rethrow after
  /// the files of a not-accepted shot are deleted.
  Future<ShotOutcome> shoot(int target, FrameQualityEvaluator evaluate) async {
    final seq = _record.nextFrameIndex;
    _record = _record.copyWith(nextFrameIndex: seq + 1);
    String? framePath, previewPath;
    try {
      final msg = await capture.capture(
        seq,
        previewLongSide: previewLongSideFor(k),
      );
      framePath = msg.filePath;
      previewPath = msg.previewPath;
      if (previewPath == null) throw StateError('frame $seq has no preview');
      final result = const FrameQualityGate().assess(
        await evaluate(previewPath),
        consecutiveRejects: _rejects,
      );
      if (!result.accepted) {
        deleteShotFiles(framePath, previewPath);
        _rejects++;
        if (!_closed) await store.saveGuided(_record);
        return ShotOutcome.rejected(result.rejectionReason!);
      }
      final frame = _frameOf(msg, seq, target, result.quality.lowQuality);
      framePath = previewPath = null; // owned by the session from here on
      _rejects = 0;
      await _keep(frame);
      return ShotOutcome.accepted(frame, rejection: result.rejectionReason);
    } on Object {
      deleteShotFiles(framePath, previewPath);
      rethrow;
    }
  }

  GuidedFrame _frameOf(FrameMsg msg, int seq, int target, bool lowQuality) {
    final t = plan.targets[target];
    aim.clockOriginS ??= msg.pose.timestampS;
    if (k.sensorOrientationDeg != msg.intrinsics.sensorOrientationDeg ||
        (k.sensorOrientationDeg != null &&
            msg.pose.frame != PoseFrameMsg.androidDevice)) {
      throw const FormatException(
        'Camera or orientation changed during capture',
      );
    }
    final raw = aim.aligned(
      logQuatOf(msg.pose, sensorOrientationDeg: k.sensorOrientationDeg),
    );
    final log = frameFromMsg(
      msg,
      index: seq,
      target: CaptureLogTarget(
        index: target,
        yawDeg: t.yawDeg,
        pitchDeg: t.pitchDeg,
      ),
      clockOriginS: aim.clockOriginS!,
    );
    return GuidedFrame(
      targetIndex: target,
      framePath: msg.filePath,
      previewPath: msg.previewPath!,
      k: intrinsicsFromMsg(msg.intrinsics),
      appPose: aim.appPoseOf(raw) ?? raw,
      lowQuality: lowQuality,
      // The log keeps one world: a resumed session's pose is aligned.
      log: aim.alignment?.frame(log) ?? log,
    );
  }

  Future<void> _keep(GuidedFrame frame) async {
    final replaced = frames.accept(frame);
    if (replaced != null) {
      frames.repaint(coverage);
    } else {
      coverage.paintFrame(frame.appPose, frame.k);
    }
    skipped.remove(frame.targetIndex);
    queue.remove(frame.targetIndex);
    aim.anchorIfUnset();
    if (!_closed && _record.frameByTarget.isEmpty) {
      // Before the log names the first frame, the record gets what a
      // resume needs (yaw origin, pivot anchor, quality flag), so a kill
      // between the two writes can still resume (checkGuidedResume).
      _record = _record.copyWith(
        yawOriginRawDeg: aim.yawOriginRawDeg,
        pivotAnchor: aim.pivot.anchor,
        lowQualityTargets: {
          ..._record.lowQualityTargets,
          if (frame.lowQuality) frame.targetIndex,
        },
      );
      await store.saveGuided(_record);
    }
    if (!_closed) {
      await frames.writeLog();
      initialBearing?.commit();
      initialBearing = null;
      await _saveRecord();
    }
    // Only after `session.json` and the record stop naming them: a failed
    // write keeps the old files that the saved log still points to.
    if (replaced != null) {
      deleteShotFiles(replaced.framePath, replaced.previewPath);
    }
  }

  /// Removes the current target from the queue. It counts as skipped
  /// unless it already has a frame (a skipped re-shoot keeps the old one).
  Future<void> skipCurrent() async {
    if (queue.isEmpty) return;
    final target = queue.removeAt(0);
    if (frames.forTarget(target) == null) skipped.add(target);
    await _saveRecord();
  }

  /// Ends shooting before the queue is empty: each open target with no
  /// frame counts as skipped, so the results offer it again and the asset
  /// counts it. The queue is empty after the synchronous part; the record
  /// save is best effort.
  Future<void> skipOpen() async {
    if (queue.isEmpty) return;
    for (final target in queue) {
      if (frames.forTarget(target) == null) skipped.add(target);
    }
    queue.clear();
    try {
      await _saveRecord();
    } on Object catch (e) {
      debugPrint('guided capture: record save failed: $e');
    }
  }

  /// A new target: the quality hysteresis starts again.
  void resetRejects() => _rejects = 0;

  /// The preview stitch of the kept frames into `<session>/stitch/`.
  Future<PreviewStitchResult> stitch(PreviewStitchRunner runner) => runner(
    frames.stitchInputs(),
    plan.targets,
    '$sessionDir/stitch',
    PreviewStitchOptions(yawOriginDeg: aim.yawOriginRawDeg ?? 0),
  );

  Future<void> _saveRecord() {
    _record = frames.record(
      _record,
      skippedTargets: {...skipped},
      nextFrameIndex: _record.nextFrameIndex,
      yawOriginRawDeg: aim.yawOriginRawDeg,
      pivotAnchor: aim.pivot.anchor,
    );
    return _closed ? Future.value() : store.saveGuided(_record);
  }

  /// Discard: stops the plugin. From now on the run writes neither
  /// `session.json` nor the record, so a shot in flight cannot bring a
  /// cleared record back.
  Future<void> close() {
    _closed = true;
    return stop();
  }

  /// Stops the pose stream and the plugin session (errors are logged).
  Future<void> stop() async {
    initialBearing = null;
    await _poses?.cancel();
    _poses = null;
    if (!_live) return;
    _live = false;
    await _stopQuietly(capture);
  }

  /// [stop] without waiting (`onDispose`).
  void dispose() => unawaited(stop());

  static Future<void> _stopQuietly(PanoCapture capture) async {
    try {
      await capture.stop();
    } on Object catch (e) {
      debugPrint('guided capture: stop failed: $e');
    }
  }
}
