import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/capture_log_writer.dart';
import '../domain/camera_intrinsics.dart';
import '../domain/capture_log.dart';
import '../domain/capture_mode.dart';
import '../domain/coverage_grid.dart';
import '../domain/guided_session.dart';
import '../domain/pose_conversion.dart';
import '../domain/stitching/preview_stitcher.dart';

/// One accepted frame of a guided capture.
@immutable
class GuidedFrame {
  const GuidedFrame({
    required this.targetIndex,
    required this.framePath,
    required this.previewPath,
    required this.k,
    required this.appPose,
    required this.lowQuality,
    required this.log,
  });

  /// The plan target this frame answers.
  final int targetIndex;

  /// Full-resolution JPEG (`frames/%04d.jpg`, sensor-native), absolute.
  final String framePath;

  /// Preview JPEG (`preview/%04d.jpg`), absolute. Dart reads only this.
  final String previewPath;

  /// K of the full-resolution frame.
  final CameraIntrinsics k;

  /// Camera-to-world, log convention, app yaw (target 0 at yaw 0).
  final Quat appPose;

  /// Accepted through the quality hysteresis.
  final bool lowQuality;

  /// The `session.json` entry. Its orientation has the raw yaw.
  final CaptureLogFrame log;

  /// The file sequence number (`frames/%04d.jpg`).
  int get frameIndex => log.index;

  /// App yaw and pitch (roll 0); informational only.
  ({double yawDeg, double pitchDeg}) get appYawPitch =>
      yawPitchFromLogPose(appPose);
}

/// The accepted frames of one guided session and its capture log.
///
/// `session.json` (capture log v1) lists the frames in capture order. A
/// re-shoot replaces the frame of its target: the old entry goes, the new
/// one is appended with a new index, so indices can have gaps (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Decision Log "`session.json`").
class GuidedFrames {
  GuidedFrames({
    required this.sessionDir,
    required this.sessionId,
    required this.createdAt,
    required this.mode,
    required this.device,
  });

  final String sessionDir;
  final String sessionId;
  final DateTime createdAt;
  final CaptureMode mode;
  final CaptureLogDevice device;

  final List<GuidedFrame> _frames = [];

  /// Capture order.
  List<GuidedFrame> get frames => List.unmodifiable(_frames);

  GuidedFrame? forTarget(int targetIndex) =>
      _frames.where((f) => f.targetIndex == targetIndex).firstOrNull;

  /// Plan (target) order: the order of the asset's frame lists.
  List<GuidedFrame> inTargetOrder() =>
      List.of(_frames)..sort((a, b) => a.targetIndex.compareTo(b.targetIndex));

  /// Adds [frame]. Returns the frame of the same target that it replaces
  /// (the caller deletes its files), or null.
  GuidedFrame? accept(GuidedFrame frame) {
    final old = forTarget(frame.targetIndex);
    if (old != null) _frames.remove(old);
    _frames.add(frame);
    return old;
  }

  CaptureLog toLog() => CaptureLog(
    sessionId: sessionId,
    createdAt: createdAt,
    mode: mode.logMode,
    device: device,
    frames: [for (final f in _frames) f.log],
  );

  /// Writes `<sessionDir>/session.json`.
  Future<void> writeLog() => writeSessionJson(toLog(), Directory(sessionDir));

  /// Clears [grid] and paints every kept frame again (after a re-shoot).
  void repaint(CoverageGrid grid) {
    grid.clear();
    for (final f in _frames) {
      grid.paintFrame(f.appPose, f.k);
    }
  }

  /// Preview stitch inputs, in capture order. The orientation keeps the raw
  /// yaw; the stitch removes the yaw origin itself.
  List<PreviewFrameInput> stitchInputs() => [
    for (final f in _frames)
      PreviewFrameInput(
        targetIndex: f.targetIndex,
        imagePath: f.previewPath,
        k: f.k,
        orientation: f.log.pose.orientation,
        lowQuality: f.lowQuality,
      ),
  ];

  /// The progress record after a change: frame per target, low-quality
  /// and skipped targets, the next file number, the yaw origin and the
  /// pivot anchor.
  GuidedSessionRecord record(
    GuidedSessionRecord base, {
    required Set<int> skippedTargets,
    required int nextFrameIndex,
    double? yawOriginRawDeg,
    List<double>? pivotAnchor,
  }) => base.copyWith(
    frameByTarget: {for (final f in _frames) f.targetIndex: f.frameIndex},
    lowQualityTargets: {
      for (final f in _frames)
        if (f.lowQuality) f.targetIndex,
    },
    skippedTargets: skippedTargets,
    nextFrameIndex: nextFrameIndex,
    yawOriginRawDeg: yawOriginRawDeg,
    pivotAnchor: pivotAnchor,
  );
}

/// Best-effort delete of the files of one shot.
void deleteShotFiles(String? framePath, String? previewPath) {
  for (final path in [framePath, previewPath]) {
    if (path == null) continue;
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException catch (e) {
      debugPrint('guided capture: cannot delete $path: $e');
    }
  }
}
