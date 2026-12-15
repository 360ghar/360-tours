import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../data/capture_log_writer.dart';
import '../data/pano_frame_mapping.dart';
import '../domain/capture_log.dart';
import '../domain/capture_targets.dart';
import '../domain/pose_conversion.dart';

/// Capture lab (tours v2 WS1 M1.0): a dev tool that records pose-tagged
/// frames and exports a capture log v1 zip for the backend replay harness.
/// See `docs/exec-plans/active/ws1-m1-0-capture-spike.md`.

enum CaptureLabMode {
  arkitMain('A · ARKit + main lens'),
  motionUltrawide('B · Ultra-wide + gyro');

  const CaptureLabMode(this.label);
  final String label;
}

enum CaptureLabPhase { idle, starting, running, busy, done }

/// Plugin facade; tests override it with a fake host API and pose stream.
final panoCaptureProvider = Provider<PanoCapture>((ref) => PanoCapture());

/// Folder that holds one subfolder per lab session.
final captureLabRootProvider = Provider<Future<Directory> Function()>(
  (ref) => () async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/capture_lab').create(recursive: true);
  },
);

/// Opens the share sheet for a session zip (AirDrop to the Mac in M1.0).
final captureLabShareProvider = Provider<Future<void> Function(String)>(
  (ref) => (zipPath) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(zipPath)], subject: 'Capture session'),
    );
  },
);

final captureLabControllerProvider =
    NotifierProvider.autoDispose<CaptureLabController, CaptureLabState>(
      CaptureLabController.new,
    );

const Object _keep = Object();

class CaptureLabState {
  final CapabilityMsg? capability;
  final CaptureLabMode mode;
  final bool tripodReference;
  final CaptureLabPhase phase;
  final List<CaptureTarget> targets;
  final int targetIndex;
  final int frameCount;
  final bool locked;

  /// Live aim, degrees. Yaw is relative to the first pose of the session.
  final double? yawDeg;
  final double? pitchDeg;
  final String? trackingQuality;
  final String? error;
  final String? zipPath;

  const CaptureLabState({
    this.capability,
    this.mode = CaptureLabMode.arkitMain,
    this.tripodReference = false,
    this.phase = CaptureLabPhase.idle,
    this.targets = const [],
    this.targetIndex = 0,
    this.frameCount = 0,
    this.locked = false,
    this.yawDeg,
    this.pitchDeg,
    this.trackingQuality,
    this.error,
    this.zipPath,
  });

  CaptureTarget? get currentTarget =>
      targetIndex < targets.length ? targets[targetIndex] : null;

  /// Null when [m] can run on this device, else the reason.
  String? unavailableReason(CaptureLabMode m) {
    final cap = capability;
    if (cap == null) return 'checking the device';
    final ok = switch (m) {
      CaptureLabMode.arkitMain => cap.arkitHighRes,
      CaptureLabMode.motionUltrawide =>
        cap.ultraWideAvailable && cap.motionAvailable,
    };
    return ok ? null : (cap.reason ?? 'not available on this device');
  }

  CaptureLabState copyWith({
    CapabilityMsg? capability,
    CaptureLabMode? mode,
    bool? tripodReference,
    CaptureLabPhase? phase,
    List<CaptureTarget>? targets,
    int? targetIndex,
    int? frameCount,
    bool? locked,
    Object? yawDeg = _keep,
    Object? pitchDeg = _keep,
    Object? trackingQuality = _keep,
    Object? error = _keep,
    Object? zipPath = _keep,
  }) => CaptureLabState(
    capability: capability ?? this.capability,
    mode: mode ?? this.mode,
    tripodReference: tripodReference ?? this.tripodReference,
    phase: phase ?? this.phase,
    targets: targets ?? this.targets,
    targetIndex: targetIndex ?? this.targetIndex,
    frameCount: frameCount ?? this.frameCount,
    locked: locked ?? this.locked,
    yawDeg: identical(yawDeg, _keep) ? this.yawDeg : yawDeg as double?,
    pitchDeg: identical(pitchDeg, _keep) ? this.pitchDeg : pitchDeg as double?,
    trackingQuality: identical(trackingQuality, _keep)
        ? this.trackingQuality
        : trackingQuality as String?,
    error: identical(error, _keep) ? this.error : error as String?,
    zipPath: identical(zipPath, _keep) ? this.zipPath : zipPath as String?,
  );
}

class CaptureLabController extends Notifier<CaptureLabState> {
  StreamSubscription<PoseMsg>? _poses;
  Directory? _sessionDir;
  String? _sessionId;
  DateTime? _createdAt;
  double? _clockOriginS;
  double? _yawOriginDeg;
  final List<CaptureLogFrame> _frames = [];

  /// The facade of a started, not yet stopped session. Kept in a field
  /// because `onDispose` may not read `ref` or `state`.
  PanoCapture? _live;

  PanoCapture get _capture => ref.read(panoCaptureProvider);

  @override
  CaptureLabState build() {
    ref.onDispose(_teardown);
    return const CaptureLabState();
  }

  Future<void> loadCapability() async {
    try {
      final cap = await _capture.capability();
      if (!ref.mounted) return;
      state = state.copyWith(capability: cap);
      // Default to a mode this device can run.
      if (state.unavailableReason(state.mode) != null) {
        final runnable = CaptureLabMode.values
            .where((m) => state.unavailableReason(m) == null)
            .firstOrNull;
        if (runnable != null) state = state.copyWith(mode: runnable);
      }
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(error: _message(e));
    }
  }

  void selectMode(CaptureLabMode mode) {
    if (state.phase != CaptureLabPhase.idle) return;
    state = state.copyWith(mode: mode, error: null);
  }

  void setTripodReference(bool value) {
    if (state.phase != CaptureLabPhase.idle) return;
    state = state.copyWith(tripodReference: value);
  }

  Future<void> start() async {
    if (state.phase != CaptureLabPhase.idle) return;
    final reason = state.unavailableReason(state.mode);
    if (reason != null) {
      state = state.copyWith(error: reason);
      return;
    }
    state = state.copyWith(phase: CaptureLabPhase.starting, error: null);
    try {
      final root = await ref.read(captureLabRootProvider)();
      _sessionId = const Uuid().v4();
      _createdAt = DateTime.now().toUtc();
      _sessionDir = await Directory(
        '${root.path}/$_sessionId',
      ).create(recursive: true);
      _frames.clear();
      _clockOriginS = null;
      _yawOriginDeg = null;
      _live = _capture;
      _poses = _live!.poses.listen(_onPose, onError: _onPoseError);
      final arkit = state.mode == CaptureLabMode.arkitMain;
      final k = await _capture.start(
        SessionConfigMsg(
          poseSource: arkit ? PoseSourceMsg.arkit : PoseSourceMsg.coremotion,
          lens: arkit ? LensMsg.wide : LensMsg.ultraWide,
          outputDir: _sessionDir!.path,
        ),
      );
      if (!ref.mounted) return;
      final plan = CaptureTargetPlanner().createPlan(
        labCameraProfile(k, arkit ? 'lab-a' : 'lab-b'),
      );
      final targets = [...plan.targets];
      if (!targets.any((t) => t.pitch <= -89)) {
        targets.add(const CaptureTarget(0, -90)); // nadir, shot last
      }
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        targets: targets,
        targetIndex: 0,
        frameCount: 0,
        locked: false,
        zipPath: null,
      );
    } on Object catch (e) {
      await _stopQuietly();
      if (!ref.mounted) return;
      state = state.copyWith(phase: CaptureLabPhase.idle, error: _message(e));
    }
  }

  Future<void> lock() async {
    if (state.phase != CaptureLabPhase.running || state.locked) return;
    state = state.copyWith(phase: CaptureLabPhase.busy, error: null);
    try {
      await _capture.lock();
      if (!ref.mounted) return;
      state = state.copyWith(phase: CaptureLabPhase.running, locked: true);
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        error: _message(e),
      );
    }
  }

  Future<void> capture() async {
    if (state.phase != CaptureLabPhase.running) return;
    final targetIndex = state.targetIndex;
    final target = state.currentTarget;
    state = state.copyWith(phase: CaptureLabPhase.busy, error: null);
    try {
      final index = _frames.length;
      final msg = await _capture.capture(index);
      if (!ref.mounted) return;
      _frames.add(
        frameFromMsg(
          msg,
          index: index,
          target: target == null
              ? null
              : CaptureLogTarget(
                  index: targetIndex,
                  yawDeg: target.yaw,
                  pitchDeg: target.pitch,
                ),
          clockOriginS: _clockOriginS ?? msg.pose.timestampS,
        ),
      );
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        frameCount: _frames.length,
        targetIndex: target == null ? targetIndex : targetIndex + 1,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        error: _message(e),
      );
    }
  }

  void skip() {
    if (state.phase != CaptureLabPhase.running || state.currentTarget == null) {
      return;
    }
    state = state.copyWith(targetIndex: state.targetIndex + 1);
  }

  /// Stops the session, writes `session.json`, zips the session and opens
  /// the share sheet.
  Future<void> finish() async {
    if (state.phase != CaptureLabPhase.running || _frames.isEmpty) return;
    state = state.copyWith(phase: CaptureLabPhase.busy, error: null);
    await _stopQuietly();
    try {
      final cap = state.capability!;
      final log = CaptureLog(
        sessionId: _sessionId!,
        createdAt: _createdAt!,
        mode: state.tripodReference
            ? CaptureLogMode.tripodReference
            : state.mode == CaptureLabMode.arkitMain
            ? CaptureLogMode.arkitMain
            : CaptureLogMode.motionUltrawide,
        device: deviceFromMsg(cap.device),
        frames: List.of(_frames),
      );
      await writeSessionJson(log, _sessionDir!);
      final zip = await zipSession(_sessionDir!);
      if (!ref.mounted) return;
      state = state.copyWith(phase: CaptureLabPhase.done, zipPath: zip.path);
      await ref.read(captureLabShareProvider)(zip.path);
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: CaptureLabPhase.done, error: _message(e));
    }
  }

  /// Stops a running session without saving it, or clears a finished one.
  Future<void> reset() async {
    await _stopQuietly();
    if (!ref.mounted) return;
    state = CaptureLabState(
      capability: state.capability,
      mode: state.mode,
      tripodReference: state.tripodReference,
    );
  }

  void _onPose(PoseMsg pose) {
    if (!ref.mounted) return;
    _clockOriginS ??= pose.timestampS;
    final yp = yawPitchFromLogPose(logQuatOf(pose));
    _yawOriginDeg ??= yp.yawDeg;
    state = state.copyWith(
      yawDeg: _wrap180(yp.yawDeg - _yawOriginDeg!),
      pitchDeg: yp.pitchDeg,
      trackingQuality: pose.trackingQuality,
    );
  }

  void _onPoseError(Object error) {
    if (!ref.mounted) return;
    state = state.copyWith(error: _message(error));
  }

  Future<void> _stopQuietly() async {
    await _poses?.cancel();
    _poses = null;
    final live = _live;
    _live = null;
    if (live == null) return;
    try {
      await live.stop();
    } on Object {
      // Stopping an already stopped session is harmless.
    }
  }

  void _teardown() {
    unawaited(_poses?.cancel());
    _poses = null;
    final live = _live;
    _live = null;
    if (live != null) unawaited(live.stop().catchError((Object _) {}));
  }

  static String _message(Object e) =>
      e is PanoCaptureException ? (e.message ?? e.code) : e.toString();
}

/// Wraps an angle to (-180, 180].
double _wrap180(double deg) {
  var d = deg % 360;
  if (d > 180) d -= 360;
  if (d <= -180) d += 360;
  return d;
}
