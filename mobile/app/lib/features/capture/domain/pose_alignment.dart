import 'capture_log.dart';
import 'pose_conversion.dart';
import 'pose_math.dart';

/// Maps the poses of a resumed plugin session into the world of the first
/// session (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "resume").
///
/// A new ARKit or CoreMotion session has a new yaw origin, and ARKit a new
/// position origin. At "Continue" the phone looks at the spot of a stored
/// frame, so the new yaw origin is `o2 = rawYaw(now) − appYaw(stored)`. New
/// poses go into the first world:
///
///     q = rotateYaw(q_raw, o1 − o2)
///     p = rotateYawVec(p_raw − a2, o1 − o2) + a1
///
/// `a1` is the capture point in the first world (the stored pivot anchor),
/// `a2` the capture point in the new world (the window mean at "Continue").
/// Because `appYaw(stored) = rawYaw(stored) − o1`, the turn
/// `o1 − o2 = rawYaw(stored) − rawYaw(now)` needs no yaw origin at all.
class PoseAlignment {
  const PoseAlignment({
    required this.deltaYawDeg,
    this.anchorNew,
    this.anchorStored,
  });

  /// The alignment from a stored frame orientation [stored] (first world,
  /// raw yaw) and a live orientation [live] (new world) that look at the
  /// same spot.
  factory PoseAlignment.reanchor({
    required Quat stored,
    required Quat live,
    List<double>? anchorStored,
    List<double>? anchorNew,
  }) => PoseAlignment(
    deltaYawDeg:
        yawPitchFromLogPose(stored).yawDeg - yawPitchFromLogPose(live).yawDeg,
    anchorStored: anchorStored,
    anchorNew: anchorNew,
  );

  /// `o1 − o2`, degrees.
  final double deltaYawDeg;

  /// `a2`: the capture point in the new session, metres.
  final List<double>? anchorNew;

  /// `a1`: the capture point in the first session, metres.
  final List<double>? anchorStored;

  /// A raw orientation of the new session (log convention) in the first
  /// world.
  Quat orientation(Quat raw) => rotateYaw(raw, deltaYawDeg);

  /// A raw position of the new session in the first world. Without both
  /// anchors only the turn applies.
  List<double> position(List<double> raw) {
    final a1 = anchorStored, a2 = anchorNew;
    if (a1 == null || a2 == null) return rotateYawVec(raw, deltaYawDeg);
    final d = rotateYawVec([
      raw[0] - a2[0],
      raw[1] - a2[1],
      raw[2] - a2[2],
    ], deltaYawDeg);
    return [d[0] + a1[0], d[1] + a1[1], d[2] + a1[2]];
  }

  /// [f] with its pose in the first world. All other fields stay.
  CaptureLogFrame frame(CaptureLogFrame f) {
    final p = f.pose.position;
    final moved = p == null ? null : position([p.x, p.y, p.z]);
    return CaptureLogFrame(
      index: f.index,
      file: f.file,
      target: f.target,
      timestampS: f.timestampS,
      width: f.width,
      height: f.height,
      intrinsics: f.intrinsics,
      pose: CaptureLogPose(
        orientation: orientation(f.pose.orientation),
        position: moved == null
            ? null
            : CaptureLogPosition(x: moved[0], y: moved[1], z: moved[2]),
        trackingQuality: f.pose.trackingQuality,
        trackingBackend: f.pose.trackingBackend,
      ),
      exposure: f.exposure,
      whiteBalance: f.whiteBalance,
    );
  }
}
