import 'dart:math' as math;

/// Pose conventions for capture log v1 (`docs/capture-log-v1.md`).
///
/// **Log convention:** camera-to-world rotation with ARKit camera axes
/// (x right, y up, the camera looks along -z) and world y up. ARKit poses are
/// already in it. CoreMotion attitudes are converted here, in Dart, because
/// the axis maths is where bugs hide and Dart has unit tests (Swift in the
/// plugin has none).

/// Unit quaternion `{w, x, y, z}`.
class Quat {
  final double w;
  final double x;
  final double y;
  final double z;

  const Quat({
    required this.w,
    required this.x,
    required this.y,
    required this.z,
  });

  static const Quat identity = Quat(w: 1, x: 0, y: 0, z: 0);

  /// Rotation of [angleDeg] about [axis] (any non-zero length).
  factory Quat.axisAngle(List<double> axis, double angleDeg) {
    final n = math.sqrt(
      axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2],
    );
    final half = angleDeg * math.pi / 360;
    final s = math.sin(half) / n;
    return Quat(
      w: math.cos(half),
      x: axis[0] * s,
      y: axis[1] * s,
      z: axis[2] * s,
    );
  }

  /// Hamilton product: `this * other` applies [other] first.
  Quat operator *(Quat o) => Quat(
    w: w * o.w - x * o.x - y * o.y - z * o.z,
    x: w * o.x + x * o.w + y * o.z - z * o.y,
    y: w * o.y - x * o.z + y * o.w + z * o.x,
    z: w * o.z + x * o.y - y * o.x + z * o.w,
  );

  Quat get conjugate => Quat(w: w, x: -x, y: -y, z: -z);

  /// Unit-length copy. Native poses arrive as float32 (ARKit), so their
  /// norm is off by about 1e-7.
  Quat get normalized {
    final n = math.sqrt(w * w + x * x + y * y + z * z);
    return Quat(w: w / n, x: x / n, y: y / n, z: z / n);
  }

  /// Row-major 3x3 rotation matrix.
  List<double> toMatrix() => [
    1 - 2 * (y * y + z * z),
    2 * (x * y - w * z),
    2 * (x * z + w * y),
    2 * (x * y + w * z),
    1 - 2 * (x * x + z * z),
    2 * (y * z - w * x),
    2 * (x * z - w * y),
    2 * (y * z + w * x),
    1 - 2 * (x * x + y * y),
  ];

  /// Quaternion of a row-major rotation matrix, with `w >= 0`.
  factory Quat.fromMatrix(List<double> m) {
    final trace = m[0] + m[4] + m[8];
    double qw, qx, qy, qz;
    if (trace > 0) {
      final s = 2 * math.sqrt(1 + trace);
      qw = s / 4;
      qx = (m[7] - m[5]) / s;
      qy = (m[2] - m[6]) / s;
      qz = (m[3] - m[1]) / s;
    } else if (m[0] > m[4] && m[0] > m[8]) {
      final s = 2 * math.sqrt(1 + m[0] - m[4] - m[8]);
      qw = (m[7] - m[5]) / s;
      qx = s / 4;
      qy = (m[1] + m[3]) / s;
      qz = (m[2] + m[6]) / s;
    } else if (m[4] > m[8]) {
      final s = 2 * math.sqrt(1 + m[4] - m[0] - m[8]);
      qw = (m[2] - m[6]) / s;
      qx = (m[1] + m[3]) / s;
      qy = s / 4;
      qz = (m[5] + m[7]) / s;
    } else {
      final s = 2 * math.sqrt(1 + m[8] - m[0] - m[4]);
      qw = (m[3] - m[1]) / s;
      qx = (m[2] + m[6]) / s;
      qy = (m[5] + m[7]) / s;
      qz = s / 4;
    }
    final n = math.sqrt(qw * qw + qx * qx + qy * qy + qz * qz);
    final sign = qw < 0 ? -1.0 : 1.0;
    return Quat(
      w: sign * qw / n,
      x: sign * qx / n,
      y: sign * qy / n,
      z: sign * qz / n,
    );
  }

  @override
  String toString() => 'Quat(w: $w, x: $x, y: $y, z: $z)';
}

/// `CMAttitude.quaternion` maps device coordinates to the reference frame.
/// The M5 device gate checks this on a phone (turn right -> yaw rises, tilt up
/// -> pitch rises); if it fails, set this to false to use the conjugate.
const bool kCoreMotionQuatIsDeviceToReference = true;

/// Camera axes in the iOS device frame (columns): image x = device -y, image
/// y = device +x, camera z = device z. Row-major.
const List<double> _cameraInDevice = [0, 1, 0, -1, 0, 0, 0, 0, 1];

/// CoreMotion `.xArbitraryZVertical` world (z up) to log world (y up).
/// Row-major.
const List<double> _logFromCoreMotionWorld = [1, 0, 0, 0, 0, 1, 0, -1, 0];

/// ARKit `camera.transform` rotations are already in the log convention.
Quat logPoseFromArkit(Quat q) => q;

/// Log-convention pose of the back camera from a CoreMotion device attitude.
Quat logPoseFromCoreMotion(Quat deviceAttitude) {
  final q = kCoreMotionQuatIsDeviceToReference
      ? deviceAttitude
      : deviceAttitude.conjugate;
  return Quat.fromMatrix(
    _mul(_mul(_logFromCoreMotionWorld, q.toMatrix()), _cameraInDevice),
  );
}

/// Yaw (turn right is positive) and pitch (up is positive) of the optical
/// axis, degrees. Matches the backend's `yaw_pitch_from_rotation` after
/// `arkit_to_cv`.
({double yawDeg, double pitchDeg}) yawPitchFromLogPose(Quat q) {
  final m = q.toMatrix();
  // Forward f = -R[:, 2].
  final fx = -m[2], fy = -m[5], fz = -m[8];
  return (
    yawDeg: math.atan2(fx, -fz) * 180 / math.pi,
    pitchDeg: math.asin(fy.clamp(-1.0, 1.0)) * 180 / math.pi,
  );
}

List<double> _mul(List<double> a, List<double> b) => [
  for (var r = 0; r < 3; r++)
    for (var c = 0; c < 3; c++)
      a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c],
];
