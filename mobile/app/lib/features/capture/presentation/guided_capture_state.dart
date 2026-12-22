import 'package:pano_capture/pano_capture.dart';

import '../domain/auto_shutter.dart';
import '../domain/camera_intrinsics.dart';
import '../domain/capture_mode.dart';
import '../domain/coverage_grid.dart';
import '../domain/frame_quality.dart';
import '../domain/guided_plan.dart';
import '../domain/pivot_monitor.dart';
import '../domain/pose_conversion.dart';
import '../domain/stitching/overlap_residual.dart';
import '../domain/stitching/preview_stitcher.dart';
import 'guided_frames.dart';
import 'guided_resume.dart';

/// State of the guided capture (ExecPlan `ws1-m1-1-capture-ux.md`, C1).
///
/// It holds enums and numbers only, never user text: the screen maps
/// [GuidedPhase], [GuidedPrompt], [GuidedError], [FrameRejectionReason]
/// and [ShutterBlock] to ARB keys.

/// Where the guided capture is.
enum GuidedPhase {
  /// No session (before [start], or after a save).
  idle,

  /// The plugin session starts.
  starting,

  /// The user aims at the current target; the auto-shutter is armed.
  aiming,

  /// A shot is in flight (lock, capture, quality gate, `session.json`).
  shooting,

  /// The preview stitch runs. The plugin session keeps running.
  checking,

  /// The stitch is done: coverage map and re-shoot offer. The plugin
  /// session keeps running, so a re-shoot uses the same world frame.
  results,

  /// The plugin is stopped; the review sheet asks for a name.
  naming,

  /// The asset (or room) is saved and the upload is queued.
  saving,

  /// Resume: point at the spot of the stored frame of
  /// [GuidedCaptureState.reanchorTarget], then `confirmReanchor` aligns the
  /// new plugin session (C2).
  reanchor,

  /// The app went to the background in a camera phase: the plugin is
  /// stopped, the record stays (C2).
  suspended,

  /// See [GuidedCaptureState.error].
  error,
}

/// What the user must do now. [GuidedCaptureState.prompt] is the live
/// prompt of the latest pose; [GuidedCaptureState.notice] is the result of
/// the last action and stays until the next accepted frame or target.
enum GuidedPrompt {
  /// Turn to the current target (aim error above the limit).
  findTarget,

  /// On target, but the phone turns too fast.
  holdStill,

  /// Precise: the phone is more than 4 cm from the capture point. Shots
  /// stop until it moves back.
  moveBack,

  /// Precise: the phone is 2–4 cm from the capture point. Shots still run.
  pivotDrift,

  /// Tracking is not available. Shots stop.
  trackingLost,

  /// Tracking is limited. Shots still run.
  trackingLimited,

  /// Step back before the floor shot; [confirmStepBack] closes it.
  stepBack,

  /// The last shot failed the quality gate
  /// ([GuidedCaptureState.lastRejection]); the same target is shot again.
  frameRejected,

  /// The plugin could not take the last shot; the same target is shot
  /// again.
  captureFailed,

  /// Every target is done or skipped, but there are fewer than
  /// [kMinGuidedFrames] frames: the skipped targets are open again.
  needMoreShots,
}

/// Why the guided capture stopped.
enum GuidedError {
  /// A stored session cannot be resumed (C2).
  resumeUnavailable,

  /// The mode cannot run on this phone (or the capability is unknown).
  modeUnavailable,

  /// The user refused camera or motion access.
  permissionDenied,

  /// The plugin session failed to start or stopped.
  cameraFailed,

  /// The preview stitch threw; the files stay, and `retryCheck` runs it
  /// again.
  stitchFailed,

  /// The asset or room could not be saved; the record and files stay.
  saveFailed,
}

/// The smallest number of frames that can finish a capture.
const int kMinGuidedFrames = 4;

const Object _unset = Object();

class GuidedCaptureState {
  const GuidedCaptureState({
    this.phase = GuidedPhase.idle,
    this.mode,
    this.error,
    this.sessionDir,
    this.plan,
    this.intrinsics,
    this.targetIndex,
    this.frames = const [],
    this.skippedTargets = const {},
    this.cameraPose,
    this.trackingQuality,
    this.aimErrorDeg,
    this.shutterBlock = ShutterBlock.aim,
    this.pivotState = PivotState.unknown,
    this.pivotBackDirection,
    this.prompt,
    this.notice,
    this.lastRejection,
    this.stepBackPending = false,
    this.lockResult,
    this.lockFailed = false,
    this.coverage,
    this.coverageVersion = 0,
    this.reshooting = false,
    this.stitch,
    this.reshootTargets = const [],
    this.savedAssetId,
    this.resumeChecked = false,
    this.resumeOffer,
    this.reanchorTarget,
  });

  final GuidedPhase phase;
  final CaptureMode? mode;
  final GuidedError? error;

  /// Absolute session folder (`<docs>/captures/<epochMs>`).
  final String? sessionDir;
  final GuidedPlan? plan;

  /// K of the stored frames (`startSession`), sensor-native grid.
  final CameraIntrinsics? intrinsics;

  /// The plan target to shoot now; null when no target is open.
  final int? targetIndex;

  /// Accepted frames, in capture order (one per target).
  final List<GuidedFrame> frames;
  final Set<int> skippedTargets;

  /// Camera-to-world pose of the latest pose update, log convention, app
  /// yaw (target 0 at yaw 0). Null before the yaw origin is known.
  final Quat? cameraPose;

  /// Plugin tracking text of the latest pose (`good`, `limited`, …).
  final String? trackingQuality;

  /// Angle between the optical axis and the current target, degrees.
  final double? aimErrorDeg;

  /// Why the auto-shutter does not fire now.
  final ShutterBlock shutterBlock;

  /// Precise only; always [PivotState.unknown] in Quick mode.
  final PivotState pivotState;

  /// Precise: unit world direction back to the capture point.
  final List<double>? pivotBackDirection;
  final GuidedPrompt? prompt;
  final GuidedPrompt? notice;
  final FrameRejectionReason? lastRejection;
  final bool stepBackPending;

  /// The lock before the first shot; null before it (or when it failed).
  final LockResultMsg? lockResult;

  /// The lock threw; frames carry `locked: false`.
  final bool lockFailed;

  /// Cells covered by the accepted frames (app yaw). The same object
  /// changes in place; [coverageVersion] grows on each change.
  final CoverageGrid? coverage;
  final int coverageVersion;

  /// True while the queued weak targets are shot again.
  final bool reshooting;

  /// The last preview stitch (paths, scores and the residual report).
  final PreviewStitchResult? stitch;

  /// Targets the results offer to shoot again, ascending: the weak targets
  /// of the report and the skipped targets (the report cannot see a
  /// skipped nadir or a skipped Quick horizon target).
  final List<int> reshootTargets;

  /// The id of the asset the save wrote to (new tour or room parent).
  final String? savedAssetId;

  /// The launch check of the stored guided record is done (C2): show
  /// [resumeOffer] or [GuidedError.resumeUnavailable] first.
  final bool resumeChecked;

  /// A stored session that can resume (`resume`) or go (`discard`). While
  /// it is set, `start` does nothing.
  final GuidedResumeOffer? resumeOffer;

  /// In [GuidedPhase.reanchor]: the target whose stored frame (preview in
  /// [frames]) the user points at again.
  final int? reanchorTarget;

  int get total => plan?.length ?? 0;
  int get frameCount => frames.length;
  Set<int> get capturedTargets => {for (final f in frames) f.targetIndex};
  Set<int> get lowQualityTargets => {
    for (final f in frames)
      if (f.lowQuality) f.targetIndex,
  };

  GuidedTarget? get currentTarget {
    final i = targetIndex;
    final p = plan;
    return i == null || p == null ? null : p.targets[i];
  }

  ResidualReport? get report => stitch?.report;
  bool get canFinish =>
      phase == GuidedPhase.aiming && frames.length >= kMinGuidedFrames;

  GuidedCaptureState copyWith({
    GuidedPhase? phase,
    Object? mode = _unset,
    Object? error = _unset,
    Object? sessionDir = _unset,
    Object? plan = _unset,
    Object? intrinsics = _unset,
    Object? targetIndex = _unset,
    List<GuidedFrame>? frames,
    Set<int>? skippedTargets,
    Object? cameraPose = _unset,
    Object? trackingQuality = _unset,
    Object? aimErrorDeg = _unset,
    ShutterBlock? shutterBlock,
    PivotState? pivotState,
    Object? pivotBackDirection = _unset,
    Object? prompt = _unset,
    Object? notice = _unset,
    Object? lastRejection = _unset,
    bool? stepBackPending,
    Object? lockResult = _unset,
    bool? lockFailed,
    Object? coverage = _unset,
    int? coverageVersion,
    bool? reshooting,
    Object? stitch = _unset,
    List<int>? reshootTargets,
    Object? savedAssetId = _unset,
    bool? resumeChecked,
    Object? resumeOffer = _unset,
    Object? reanchorTarget = _unset,
  }) {
    T? pick<T>(Object? value, T? current) =>
        identical(value, _unset) ? current : value as T?;
    return GuidedCaptureState(
      phase: phase ?? this.phase,
      mode: pick(mode, this.mode),
      error: pick(error, this.error),
      sessionDir: pick(sessionDir, this.sessionDir),
      plan: pick(plan, this.plan),
      intrinsics: pick(intrinsics, this.intrinsics),
      targetIndex: pick(targetIndex, this.targetIndex),
      frames: frames ?? this.frames,
      skippedTargets: skippedTargets ?? this.skippedTargets,
      cameraPose: pick(cameraPose, this.cameraPose),
      trackingQuality: pick(trackingQuality, this.trackingQuality),
      aimErrorDeg: pick(aimErrorDeg, this.aimErrorDeg),
      shutterBlock: shutterBlock ?? this.shutterBlock,
      pivotState: pivotState ?? this.pivotState,
      pivotBackDirection: pick(pivotBackDirection, this.pivotBackDirection),
      prompt: pick(prompt, this.prompt),
      notice: pick(notice, this.notice),
      lastRejection: pick(lastRejection, this.lastRejection),
      stepBackPending: stepBackPending ?? this.stepBackPending,
      lockResult: pick(lockResult, this.lockResult),
      lockFailed: lockFailed ?? this.lockFailed,
      coverage: pick(coverage, this.coverage),
      coverageVersion: coverageVersion ?? this.coverageVersion,
      reshooting: reshooting ?? this.reshooting,
      stitch: pick(stitch, this.stitch),
      reshootTargets: reshootTargets ?? this.reshootTargets,
      savedAssetId: pick(savedAssetId, this.savedAssetId),
      resumeChecked: resumeChecked ?? this.resumeChecked,
      resumeOffer: pick(resumeOffer, this.resumeOffer),
      reanchorTarget: pick(reanchorTarget, this.reanchorTarget),
    );
  }
}
