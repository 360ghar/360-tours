import 'package:pano_capture/pano_capture.dart';

import '../domain/capture_targets.dart';

/// State of the Capture lab (tours v2 WS1 M1.0); see
/// `capture_lab_controller.dart`.

enum CaptureLabMode {
  arkitMain('A · ARKit + main lens'),
  motionUltrawide('B · Ultra-wide + gyro');

  const CaptureLabMode(this.label);
  final String label;
}

enum CaptureLabPhase { idle, starting, running, busy, done }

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
