import 'package:pano_capture/pano_capture.dart';

import '../data/pano_frame_mapping.dart';
import '../domain/aim_tracker.dart';
import '../domain/auto_shutter.dart';
import '../domain/guided_plan.dart';
import '../domain/pivot_monitor.dart';
import '../domain/pose_alignment.dart';
import '../domain/pose_conversion.dart';
import '../domain/pose_math.dart';
import 'guided_capture_state.dart';

/// Poses steeper than this do not set the yaw origin (yaw is
/// ill-conditioned near the poles).
const double kYawOriginMaxPitchDeg = 60;

/// What one pose update gives the controller.
class AimReading {
  const AimReading({
    required this.appPose,
    required this.tracking,
    required this.aimErrorDeg,
    required this.pivot,
    required this.pivotBack,
    required this.block,
    required this.prompt,
    required this.fire,
  });

  /// Camera-to-world, app yaw; null before the yaw origin.
  final Quat? appPose;
  final String tracking;
  final double? aimErrorDeg;
  final PivotState pivot;
  final List<double>? pivotBack;
  final ShutterBlock block;
  final GuidedPrompt? prompt;

  /// The auto-shutter fires on this update.
  final bool fire;
}

/// The pose pipeline of a guided capture: clock and yaw origin, aim
/// tracker, pivot monitor (Precise) and auto-shutter.
///
/// Two yaw frames exist. The plugin pose and `session.json` keep the raw
/// yaw. Targets, the aim error, the coverage grid and the asset's frame
/// orientations use the app yaw: raw yaw − [yawOriginRawDeg]. Only
/// [appPoseOf] converts.
///
/// After a resume (C2) the plugin runs a new session with its own world.
/// [alignment] then maps each new pose into the first session's world
/// ([aligned]) before anything else reads it, so [yawOriginRawDeg], the
/// pivot anchor and `session.json` stay in that one world.
class GuidedAim {
  GuidedAim({required this.hasPosition, this.sensorOrientationDeg});
  final int? sensorOrientationDeg;

  /// The pose source reports a position (Precise): the pivot check runs.
  final bool hasPosition;

  final AimTracker tracker = AimTracker();
  final PivotMonitor pivot = PivotMonitor();
  final AutoShutter shutter = AutoShutter();

  /// Raw yaw of app yaw 0: the yaw of the first pose with |pitch| <
  /// [kYawOriginMaxPitchDeg].
  double? yawOriginRawDeg;

  /// Platform time of the first pose (or frame): frame times count from it.
  double? clockOriginS;

  /// Maps the poses of a resumed plugin session into the first world; null
  /// in the first session.
  PoseAlignment? alignment;

  ShutterInputs? _last;

  /// A raw log orientation of the plugin session in the first world.
  Quat aligned(Quat raw) => alignment?.orientation(raw) ?? raw;

  /// A new plugin session of the same run: the tracker, the pivot window
  /// and the shutter start again. With [alignment] the yaw origin and the
  /// pivot anchor stay and [clockOriginS] makes frame times continue.
  /// Without it (no frame yet) the next level pose sets a new yaw origin.
  void newSession({PoseAlignment? alignment, double? clockOriginS}) {
    this.alignment = alignment;
    this.clockOriginS = clockOriginS;
    if (alignment == null) {
      // No frame yet: nothing ties the new session to the first world.
      yawOriginRawDeg = null;
      pivot.anchor = null;
    }
    tracker.reset();
    pivot.clearWindow();
    shutter.rearm();
    _last = null;
  }

  /// [raw] (log convention, raw yaw) turned to app yaw; null before the
  /// yaw origin.
  Quat? appPoseOf(Quat raw) {
    final origin = yawOriginRawDeg;
    return origin == null ? null : rotateYaw(raw, -origin);
  }

  /// Feeds one plugin pose. [target] is the current target (null: none
  /// open). With [armed] false (no aiming phase) the shutter never fires.
  AimReading update(
    PoseMsg pose, {
    required GuidedTarget? target,
    required bool busy,
    required bool stepBackPending,
    required bool armed,
  }) {
    final t = pose.timestampS;
    clockOriginS ??= t;
    final raw = aligned(
      logQuatOf(pose, sensorOrientationDeg: sensorOrientationDeg),
    );
    if (yawOriginRawDeg == null) {
      final yp = yawPitchFromLogPose(raw);
      if (yp.pitchDeg.abs() < kYawOriginMaxPitchDeg) {
        yawOriginRawDeg = yp.yawDeg;
      }
    }
    final app = appPoseOf(raw);
    if (app != null) tracker.add(t, app);
    final px = pose.px, py = pose.py, pz = pose.pz;
    if (hasPosition && px != null && py != null && pz != null) {
      final p = [px, py, pz];
      pivot.add(
        t,
        alignment?.position(p) ?? p,
        trackingGood: pose.trackingQuality == 'good',
      );
    }
    final horizontal = target?.isNadir ?? false;
    final pivotState = hasPosition
        ? pivot.state(horizontalOnly: horizontal)
        : PivotState.unknown;
    final inputs = ShutterInputs(
      aimErrorDeg: app == null || target == null
          ? null
          : tracker.aimErrorDeg(target.direction),
      rateRadS: tracker.angularRateRadS,
      pivot: pivotState,
      tracking: pose.trackingQuality,
      busy: busy,
      stepBackPending: stepBackPending,
    );
    _last = inputs;
    final block = shutter.block(inputs);
    final fire = armed && target != null && shutter.shouldFire(inputs);
    return AimReading(
      appPose: app,
      tracking: pose.trackingQuality,
      aimErrorDeg: inputs.aimErrorDeg,
      pivot: pivotState,
      pivotBack: hasPosition
          ? pivot.backDirection(horizontalOnly: horizontal)
          : null,
      block: block,
      prompt: promptFor(block, pivotState, pose.trackingQuality),
      fire: fire,
    );
  }

  /// Why the manual shutter cannot fire now: busy, step-back, tracking or
  /// pivot (it ignores aim and motion). [ShutterBlock.aim] before the yaw
  /// origin, because a frame needs a target in app yaw.
  ShutterBlock manualBlock({required bool busy, required bool stepBack}) {
    final last = _last;
    if (yawOriginRawDeg == null || last == null) return ShutterBlock.aim;
    final block = shutter.block(
      ShutterInputs(
        aimErrorDeg: 0,
        rateRadS: 0,
        pivot: last.pivot,
        tracking: last.tracking,
        busy: busy,
        stepBackPending: stepBack,
      ),
    );
    return block;
  }

  /// Sets the pivot anchor at the first accepted frame (Precise). Returns
  /// the anchor, or null while the window has too few samples.
  List<double>? anchorIfUnset() {
    if (!hasPosition) return null;
    if (pivot.anchor == null) pivot.anchorNow();
    return pivot.anchor;
  }

  /// A new target or a shot: the shutter waits for a new hold.
  void rearm() => shutter.rearm();
}

/// The live prompt for a shutter block.
GuidedPrompt? promptFor(ShutterBlock block, PivotState pivot, String tracking) {
  switch (block) {
    case ShutterBlock.busy:
      return null;
    case ShutterBlock.stepBack:
      return GuidedPrompt.stepBack;
    case ShutterBlock.tracking:
      return GuidedPrompt.trackingLost;
    case ShutterBlock.pivot:
      return GuidedPrompt.moveBack;
    case ShutterBlock.aim:
      return GuidedPrompt.findTarget;
    case ShutterBlock.moving:
      return GuidedPrompt.holdStill;
    case ShutterBlock.none:
      if (pivot == PivotState.warn) return GuidedPrompt.pivotDrift;
      if (tracking == 'limited') return GuidedPrompt.trackingLimited;
      return null;
  }
}
