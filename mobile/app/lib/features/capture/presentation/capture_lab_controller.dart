import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../data/capture_log_writer.dart';
import '../data/pano_capture_provider.dart';
import '../data/pano_frame_mapping.dart';
import '../domain/capture_log.dart';
import '../domain/capture_targets.dart';
import '../domain/pose_conversion.dart';
import 'capture_lab_state.dart';

export 'capture_lab_state.dart';

/// Capture lab (tours v2 WS1 M1.0): a dev tool that records pose-tagged
/// frames and exports a capture log v1 zip for the backend replay harness.
/// See `docs/exec-plans/active/ws1-m1-0-capture-spike.md`.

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
  String? _terminal;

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
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(error: _message(e));
    }
  }

  void selectMode(CaptureLabMode mode) {
    if (state.phase != CaptureLabPhase.idle) return;
    if (state.unavailableReason(mode) == null) {
      state = state.copyWith(mode: mode, error: null);
    }
  }

  void setTripodReference(bool value) {
    if (state.phase != CaptureLabPhase.idle) return;
    state = state.copyWith(tripodReference: value);
  }

  Future<void> start({Future<bool> Function()? requestAndroidCamera}) async {
    final mode = state.mode;
    if (state.phase != CaptureLabPhase.idle || mode == null) return;
    final reason = state.unavailableReason(mode);
    if (reason != null) {
      state = state.copyWith(error: reason);
      return;
    }
    state = state.copyWith(phase: CaptureLabPhase.starting, error: null);
    try {
      final android = state.capability?.device.platform == 'android';
      if (android && await requestAndroidCamera?.call() != true) {
        throw const PanoCaptureException(PanoCaptureException.permissionDenied);
      }
      if (!ref.mounted) return;
      final root = await ref.read(captureLabRootProvider)();
      _sessionId = const Uuid().v4();
      _createdAt = DateTime.now().toUtc();
      _sessionDir = await Directory('${root.path}/$_sessionId')
          .create(recursive: true);
      _frames.clear();
      _clockOriginS = null;
      _yawOriginDeg = null;
      _terminal = null;
      _live = _capture;
      _poses = _live!.poses.listen(_onPose, onError: _onPoseError);
      final arkit = mode == CaptureLabMode.arkitMain;
      final k = await _capture.start(
        SessionConfigMsg(
          poseSource: android
              ? PoseSourceMsg.gameRotationVector
              : arkit
              ? PoseSourceMsg.arkit
              : PoseSourceMsg.coremotion,
          lens: arkit ? LensMsg.wide : LensMsg.ultraWide,
          outputDir: _sessionDir!.path,
        ),
      );
      if (!ref.mounted) return;
      if (android &&
          k.sensorOrientationDeg != state.capability?.sensorOrientationDeg) {
        throw const PanoCaptureException(PanoCaptureException.unsupported);
      }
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
        lockResult: null,
        zipPath: null,
      );
    } on Object catch (e) {
      await _stopQuietly();
      if (!ref.mounted) return;
      state = state.copyWith(phase: CaptureLabPhase.idle, error: _message(e));
    } finally {
      await _finishIfLost();
    }
  }

  Future<void> lock() async {
    if (state.phase != CaptureLabPhase.running || state.locked) return;
    state = state.copyWith(phase: CaptureLabPhase.busy, error: null);
    try {
      final result = await _capture.lock();
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        locked: true,
        lockResult: result,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: CaptureLabPhase.running,
        error: _message(e),
      );
    } finally {
      await _finishIfLost();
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
      // Without any pose event, the first frame starts the clock.
      _clockOriginS ??= msg.pose.timestampS;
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
          clockOriginS: _clockOriginS!,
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
    } finally {
      await _finishIfLost();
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
    await _export();
  }

  /// Writes and shares again after a failed [finish] (no zip yet); the
  /// frames stay in the session folder.
  Future<void> retryExport() async {
    if (state.phase != CaptureLabPhase.done ||
        state.zipPath != null ||
        _sessionDir == null ||
        _frames.isEmpty) {
      return;
    }
    state = state.copyWith(phase: CaptureLabPhase.busy, error: null);
    await _export();
  }

  Future<void> _export() async {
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

  /// Opens the share sheet again for the saved zip (for example after a
  /// cancelled sheet or a failed AirDrop).
  Future<void> shareAgain() async {
    final zip = state.zipPath;
    if (state.phase != CaptureLabPhase.done || zip == null) return;
    try {
      await ref.read(captureLabShareProvider)(zip);
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(error: _message(e));
    }
  }

  /// Stops a running session without saving it, or clears a finished one.
  /// A session with no saved zip is discarded: its folder is deleted. A
  /// folder that cannot be deleted is reported in [CaptureLabState.error].
  Future<void> reset() async {
    await _stopQuietly();
    final dir = _sessionDir;
    String? error;
    if (dir != null && state.zipPath == null) {
      try {
        await dir.delete(recursive: true);
      } on PathNotFoundException {
        // already gone
      } on FileSystemException catch (e) {
        error = 'Cannot delete ${dir.path}: ${e.osError?.message ?? e}';
      }
    }
    _sessionDir = null;
    _frames.clear();
    if (!ref.mounted) return;
    state = CaptureLabState(
      capability: state.capability,
      mode: state.mode,
      tripodReference: state.tripodReference,
      error: error,
    );
  }

  void _onPose(PoseMsg pose) {
    if (!ref.mounted) return;
    _clockOriginS ??= pose.timestampS;
    final yp = yawPitchFromLogPose(
      logQuatOf(
        pose,
        sensorOrientationDeg: state.capability?.sensorOrientationDeg,
      ),
    );
    // Yaw is ill-conditioned near the poles: take the origin from the first
    // pose that is not close to straight up or down.
    if (_yawOriginDeg == null && yp.pitchDeg.abs() < _kYawOriginMaxPitchDeg) {
      _yawOriginDeg = yp.yawDeg;
    }
    final origin = _yawOriginDeg;
    state = state.copyWith(
      yawDeg: origin == null ? null : _wrap180(yp.yawDeg - origin),
      pitchDeg: yp.pitchDeg,
      trackingQuality: pose.trackingQuality,
    );
  }

  void _onPoseError(Object error) {
    if (!ref.mounted) return;
    if (error is PanoCaptureException &&
        error.code == PanoCaptureException.captureFailed) {
      _terminal = _message(error);
      if (state.phase == CaptureLabPhase.running) unawaited(_finishIfLost());
      return;
    }
    state = state.copyWith(error: _message(error));
  }

  // An in-flight shutter, lock or start reaches its finally block first.
  // The user can export the frames already written or start over.
  Future<void> _finishIfLost() async {
    if (!ref.mounted ||
        _terminal == null ||
        state.phase != CaptureLabPhase.running) {
      return;
    }
    state = state.copyWith(phase: CaptureLabPhase.done, error: _terminal);
    _terminal = null;
    await _stopQuietly();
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

/// Poses steeper than this do not set the yaw origin.
const double _kYawOriginMaxPitchDeg = 60;

/// Wraps an angle to (-180, 180].
double _wrap180(double deg) {
  var d = deg % 360;
  if (d > 180) d -= 360;
  if (d <= -180) d += 360;
  return d;
}
