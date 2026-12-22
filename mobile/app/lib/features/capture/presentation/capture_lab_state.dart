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
  final CaptureLabMode? mode;
  final bool tripodReference;
  final CaptureLabPhase phase;
  final List<CaptureTarget> targets;
  final int targetIndex;
  final int frameCount;
  final bool locked;

  /// What the last lock did (50 Hz snap, exposure values, note).
  final LockResultMsg? lockResult;

  /// Live aim, degrees. Yaw is relative to the first pose of the session.
  final double? yawDeg;
  final double? pitchDeg;
  final String? trackingQuality;
  final String? error;
  final String? zipPath;

  const CaptureLabState({
    this.capability,
    this.mode,
    this.tripodReference = false,
    this.phase = CaptureLabPhase.idle,
    this.targets = const [],
    this.targetIndex = 0,
    this.frameCount = 0,
    this.locked = false,
    this.lockResult,
    this.yawDeg,
    this.pitchDeg,
    this.trackingQuality,
    this.error,
    this.zipPath,
  });

  /// One line about the lock for the lab screen, or null before the lock.
  String? get lockSummary {
    final r = lockResult;
    if (r == null) return null;
    final d = r.exposureDurationS;
    final iso = r.iso;
    final values = [
      if (d != null) '${(d * 1000).toStringAsFixed(1)} ms',
      if (iso != null) 'ISO ${iso.round()}',
    ].join(', ');
    final snap = r.antibanding50Hz ? '50 Hz snap' : 'no 50 Hz snap';
    final note = r.note == null ? '' : ' (${r.note})';
    return '$snap${values.isEmpty ? '' : ': $values'}$note';
  }

  CaptureTarget? get currentTarget =>
      targetIndex < targets.length ? targets[targetIndex] : null;

  /// Null when [m] can run on this device, else the reason.
  String? unavailableReason(CaptureLabMode m) {
    final cap = capability;
    if (cap == null) return 'checking the device';
    final android = cap.device.platform == 'android';
    final ok = switch (m) {
      CaptureLabMode.arkitMain => !android && cap.arkitHighRes,
      CaptureLabMode.motionUltrawide =>
        cap.ultraWideAvailable &&
            cap.motionAvailable &&
            (!android ||
                ((cap.minZoomRatio ?? 0) > 0 &&
                    (cap.minZoomRatio ?? 1) < 1 &&
                    (cap.sensorOrientationDeg == 90 ||
                        cap.sensorOrientationDeg == 270))),
    };
    if (ok) return null;
    // The native reason joins the reasons of every mode ("; "): keep only
    // the ones of [m] (the ARKit reasons belong to mode A).
    final arkit = m == CaptureLabMode.arkitMain;
    final own = [
      for (final r in (cap.reason ?? '').split('; '))
        if (r.isNotEmpty && r.startsWith('ARKit') == arkit) r,
    ];
    return own.isEmpty ? 'not available on this device' : own.join('; ');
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
    Object? lockResult = _keep,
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
    lockResult: identical(lockResult, _keep)
        ? this.lockResult
        : lockResult as LockResultMsg?,
    yawDeg: identical(yawDeg, _keep) ? this.yawDeg : yawDeg as double?,
    pitchDeg: identical(pitchDeg, _keep) ? this.pitchDeg : pitchDeg as double?,
    trackingQuality: identical(trackingQuality, _keep)
        ? this.trackingQuality
        : trackingQuality as String?,
    error: identical(error, _keep) ? this.error : error as String?,
    zipPath: identical(zipPath, _keep) ? this.zipPath : zipPath as String?,
  );
}
