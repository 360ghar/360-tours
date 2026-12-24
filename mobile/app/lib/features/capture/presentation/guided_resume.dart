import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pano_capture/pano_capture.dart';

import '../../../core/storage/capture_paths.dart';
import '../../../core/storage/local_store.dart';
import '../data/capture_references.dart';
import '../data/capture_session_store.dart';
import '../data/pano_frame_mapping.dart';
import '../domain/aim_tracker.dart';
import '../domain/camera_intrinsics.dart';
import '../domain/capture_log.dart';
import '../domain/capture_mode.dart';
import '../domain/guided_session.dart';
import '../domain/pivot_monitor.dart';
import '../domain/pose_alignment.dart';
import '../domain/pose_conversion.dart';
import '../domain/pose_math.dart';
import 'guided_frames.dart';

/// Guided session recovery (ExecPlan `ws1-m1-1-capture-ux.md`, C2): the
/// check at launch, the resume offer, the frames rebuilt from
/// `session.json`, the re-anchor pose window and the guarded folder delete.

/// The re-anchor needs the phone slower than this, rad/s (the auto-shutter
/// rate limit).
const double kReanchorMaxRateRadS = 0.1;

/// A stored guided session that can resume: its record and its
/// `session.json`, checked at launch (every frame and preview exists).
@immutable
class GuidedResumeOffer {
  const GuidedResumeOffer({required this.record, required this.log});

  final GuidedSessionRecord record;

  /// The frames to restore, in capture order.
  final CaptureLog log;

  /// The stored mode. A resume never uses another mode.
  CaptureMode get mode => record.mode;
  int get frameCount => log.frames.length;
  int get total => record.plan.length;

  /// The file number of the next shot. A kill between the `session.json`
  /// write and the record save leaves a frame the record does not count,
  /// so this is never a number that is on disk.
  int get nextFrameIndex =>
      log.frames.map((f) => f.index + 1).fold(record.nextFrameIndex, math.max);
}

/// What the launch check found. [unavailable]: a record existed but cannot
/// resume, and the user is told. [checkGuidedResume] clears that record.
/// When the check itself fails (a storage error), the record stays: the
/// check runs again at the next launch, and a new capture replaces it.
@immutable
class GuidedResumeCheck {
  const GuidedResumeCheck({this.offer, this.unavailable = false});

  static const none = GuidedResumeCheck();

  final GuidedResumeOffer? offer;
  final bool unavailable;
}

/// The launch check of the guided record, in this order (Decision Log
/// "kill window" and "resume"):
///
/// 1. the record cannot be read → clear it, [GuidedResumeCheck.unavailable];
/// 2. no record → nothing;
/// 3. a saved asset or room owns the folder (a kill between the save and
///    the clear) → clear the record, say nothing;
/// 4. no accepted frame in the record and no frame that can resume in
///    `session.json` → delete the folder (an unowned direct child of
///    [capturesRoot]) and clear the record, say nothing. A kill between the
///    first `session.json` write and the record save leaves the frame only
///    in the log; then the log decides (step 5). A `session.json` that
///    cannot be read throws, so the record and the folder stay;
/// 5. the folder, `session.json` and every frame and preview exist → offer;
/// 6. else → clear the record (the files stay for the sweep), unavailable.
Future<GuidedResumeCheck> checkGuidedResume({
  required CaptureSessionStore sessions,
  required LocalStore store,
  required Directory capturesRoot,
}) async {
  final GuidedSessionRecord? record;
  try {
    record = await sessions.loadGuided();
  } on FormatException catch (e) {
    debugPrint('guided resume: $e');
    await sessions.clearGuided();
    return const GuidedResumeCheck(unavailable: true);
  }
  if (record == null) return GuidedResumeCheck.none;
  final referenced = await referencedCapturePaths(store)
    ..addAll(await sessions.otherSessionPaths(guided: true));
  if (isFolderOwned(record.sessionDir, referenced)) {
    await sessions.clearGuided();
    return GuidedResumeCheck.none;
  }
  if (isIntakePath(record.sessionDir) ||
      !isDirectChildOf(record.sessionDir, capturesRoot) ||
      !isSafeCapturePath(record.sessionDir, capturesRoot)) {
    await sessions.clearGuided();
    return const GuidedResumeCheck(unavailable: true);
  }
  final log = _resumableLog(record);
  if (record.frameByTarget.isEmpty && (log == null || log.frames.isEmpty)) {
    deleteUnownedSessionFolder(record.sessionDir, capturesRoot, referenced);
    await sessions.clearGuided();
    return GuidedResumeCheck.none;
  }
  if (log == null) {
    await sessions.clearGuided();
    return const GuidedResumeCheck(unavailable: true);
  }
  return GuidedResumeCheck(
    offer: GuidedResumeOffer(record: record, log: log),
  );
}

/// `session.json` of [r] when the session can resume: it decodes, belongs
/// to [r] (id and mode), names each frame by its own index (no repeat, none
/// negative), every frame answers one plan target, every frame and preview file exists, and every
/// target the record counts has a frame. Null otherwise. A read error of
/// `session.json` throws: the launch check then keeps the record
/// ([GuidedResumeCheck]) and deletes nothing.
CaptureLog? _resumableLog(GuidedSessionRecord r) {
  if (r.yawOriginRawDeg == null) return null;
  final json = File('${r.sessionDir}/session.json');
  final root = Directory(r.sessionDir);
  if (!isSafeCapturePath(json.path, root) || !json.existsSync()) return null;
  final bytes = json.readAsBytesSync();
  final CaptureLog log;
  try {
    log = decodeCaptureLog(utf8.decode(bytes));
  } on Object catch (e) {
    debugPrint('guided resume: session.json does not decode: $e');
    return null;
  }
  if (log.sessionId != r.sessionId || log.mode != r.mode.logMode) return null;
  final targets = <int>{};
  final indices = <int>{};
  for (final f in log.frames) {
    final t = f.target?.index;
    if (t == null || t < 0 || t >= r.plan.length || !targets.add(t)) {
      return null;
    }
    // One file per frame: a negative or repeated index is a corrupt log.
    if (f.index < 0 || !indices.add(f.index)) return null;
    // A mode with positions (Precise) needs each stored position: the
    // re-anchor maps the new session onto them.
    if (r.mode.hasPosition && f.pose.position == null) return null;
    if (f.file != CaptureLogFrame.fileForIndex(f.index)) return null;
    if (!isSafeCapturePath('${r.sessionDir}/${f.file}', root) ||
        !isSafeCapturePath(previewPathOf(r.sessionDir, f.index), root) ||
        !File('${r.sessionDir}/${f.file}').existsSync() ||
        !File(previewPathOf(r.sessionDir, f.index)).existsSync()) {
      return null;
    }
  }
  if (!r.frameByTarget.keys.every(targets.contains)) return null;
  return log;
}

/// `<sessionDir>/preview/%04d.jpg`, the preview the plugin writes next to
/// frame [index].
String previewPathOf(String sessionDir, int index) =>
    '$sessionDir/preview/${index.toString().padLeft(4, '0')}.jpg';

/// The accepted frames of [offer], in capture order. The log keeps the raw
/// yaw; the app pose removes the stored yaw origin.
List<GuidedFrame> restoreGuidedFrames(GuidedResumeOffer offer) {
  final r = offer.record;
  final origin = r.yawOriginRawDeg ?? 0;
  return [
    for (final f in offer.log.frames)
      GuidedFrame(
        targetIndex: f.target!.index,
        framePath: '${r.sessionDir}/${f.file}',
        previewPath: previewPathOf(r.sessionDir, f.index),
        k: CameraIntrinsics(
          fx: f.intrinsics.fx,
          fy: f.intrinsics.fy,
          cx: f.intrinsics.cx,
          cy: f.intrinsics.cy,
          width: f.width,
          height: f.height,
        ),
        appPose: rotateYaw(f.pose.orientation, -origin),
        lowQuality: r.lowQualityTargets.contains(f.target!.index),
        log: f,
      ),
  ];
}

/// Deletes the session folder [dir] only when it is a direct child of
/// [root], no saved record owns it ([referenced]), and no collection file
/// waits for restore. Returns true when the folder is gone.
bool deleteUnownedSessionFolder(
  String dir,
  Directory root,
  Set<String> referenced,
) {
  if (isIntakePath(dir) ||
      !isDirectChildOf(dir, root) ||
      !isSafeCapturePath(dir, root) ||
      isFolderOwned(dir, referenced)) {
    return false;
  }
  if (hasSetAsideCollections(root.parent)) return false;
  try {
    final d = Directory(dir);
    if (d.existsSync()) d.deleteSync(recursive: true);
    return true;
  } on FileSystemException catch (e) {
    debugPrint('guided resume: cannot delete $dir: $e');
    return false;
  }
}

/// Discard of a guided session: deletes its folder when that is allowed
/// ([deleteUnownedSessionFolder], ownership read again now), then clears
/// the record.
Future<void> discardGuidedSession(
  GuidedSessionRecord record, {
  required CaptureSessionStore sessions,
  required LocalStore store,
  required Directory capturesRoot,
}) async {
  final referenced = await referencedCapturePaths(store)
    ..addAll(await sessions.otherSessionPaths(guided: true));
  deleteUnownedSessionFolder(record.sessionDir, capturesRoot, referenced);
  await sessions.clearGuided();
}

/// The poses of a new plugin session before "Continue": the rate, the
/// window of positions and the latest pose, all in the new session's own
/// world.
class GuidedReanchor {
  GuidedReanchor({this.sensorOrientationDeg});
  final int? sensorOrientationDeg;
  final AimTracker _rate = AimTracker();
  final PivotMonitor _window = PivotMonitor();
  Quat? _latest;
  double? _latestT;
  String _tracking = 'unavailable';

  /// Platform time of the latest pose.
  double? get latestT => _latestT;

  /// The phone turns slower than [kReanchorMaxRateRadS].
  bool get still {
    final rate = _rate.angularRateRadS;
    return rate != null && rate < kReanchorMaxRateRadS;
  }

  void add(PoseMsg pose) {
    final q = logQuatOf(pose, sensorOrientationDeg: sensorOrientationDeg);
    _latest = q;
    _latestT = pose.timestampS;
    _tracking = pose.trackingQuality;
    _rate.add(pose.timestampS, q);
    final px = pose.px, py = pose.py, pz = pose.pz;
    if (px != null && py != null && pz != null) {
      _window.add(pose.timestampS, [
        px,
        py,
        pz,
      ], trackingGood: pose.trackingQuality == 'good');
    }
  }

  /// The alignment of the new session to the stored frame orientation
  /// [stored] (first world, raw yaw). [anchorStored] is `a1` (first world);
  /// without it only the turn applies. Null while the phone moves, without
  /// tracking, or (with [hasPosition]) before the position window holds
  /// enough good samples for `a2`.
  PoseAlignment? solve({
    required Quat stored,
    required bool hasPosition,
    List<double>? anchorStored,
  }) {
    final live = _latest;
    if (live == null || !still || _tracking == 'unavailable') return null;
    List<double>? anchorNew;
    if (hasPosition) {
      anchorNew = _window.windowMean;
      if (anchorNew == null) return null;
    }
    return PoseAlignment.reanchor(
      stored: stored,
      live: live,
      anchorStored: hasPosition ? anchorStored : null,
      anchorNew: anchorNew,
    );
  }
}
