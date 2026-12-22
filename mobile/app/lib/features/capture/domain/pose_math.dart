import 'dart:math' as math;

import 'pose_conversion.dart';

/// Vector and pose maths in the capture log world (y up; yaw 0, pitch 0
/// looks along −z; turn right is +yaw; see `pose_conversion.dart`).
/// Vectors are `List<double>` of length 3.

const double _degToRad = math.pi / 180;
const double _radToDeg = 180 / math.pi;

/// Unit direction for [yawDeg] (turn right is positive) and [pitchDeg] (up
/// is positive): `(cos p · sin y, sin p, −cos p · cos y)`.
List<double> logDirection(double yawDeg, double pitchDeg) {
  final y = yawDeg * _degToRad;
  final p = pitchDeg * _degToRad;
  return [math.cos(p) * math.sin(y), math.sin(p), -math.cos(p) * math.cos(y)];
}

/// [v] rotated by [q].
List<double> rotateVec(Quat q, List<double> v) {
  final m = q.toMatrix();
  return [
    m[0] * v[0] + m[1] * v[1] + m[2] * v[2],
    m[3] * v[0] + m[4] * v[1] + m[5] * v[2],
    m[6] * v[0] + m[7] * v[1] + m[8] * v[2],
  ];
}

/// [v] rotated by the inverse of [q] (world to camera for a camera-to-world
/// [q]).
List<double> rotateVecInverse(Quat q, List<double> v) =>
    rotateVec(q.conjugate, v);

/// World direction of the optical axis of a camera-to-world pose [q]: the
/// camera looks along its −z axis.
List<double> forwardOf(Quat q) {
  final m = q.toMatrix();
  return [-m[2], -m[5], -m[8]];
}

double _norm(List<double> v) =>
    math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);

/// Angle between [a] and [b] in degrees (0…180). Uses `atan2(|a×b|, a·b)`,
/// which stays accurate for small angles. Zero vectors give 0.
double angleBetweenDeg(List<double> a, List<double> b) {
  final cx = a[1] * b[2] - a[2] * b[1];
  final cy = a[2] * b[0] - a[0] * b[2];
  final cz = a[0] * b[1] - a[1] * b[0];
  final cross = math.sqrt(cx * cx + cy * cy + cz * cz);
  final dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  return math.atan2(cross, dot) * _radToDeg;
}

/// Rotation angle between two orientations, radians (0…π). Equal to
/// `2·acos(|a·b|)`, computed as `2·atan2(|v|, |w|)` of `a · b⁻¹` so that
/// small angles keep their precision. `q` and `−q` give 0.
double quatAngleRad(Quat a, Quat b) {
  final d = a * b.conjugate;
  final v = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
  return 2 * math.atan2(v, d.w.abs());
}

/// The yaw rotation that adds [deltaYawDeg] to every yaw (about world +y by
/// `−deltaYawDeg`, because turning right is +yaw).
Quat yawRotation(double deltaYawDeg) =>
    Quat.axisAngle(const [0, 1, 0], -deltaYawDeg);

/// [q] turned about world +y so that its yaw grows by [deltaYawDeg]; pitch
/// and roll do not change. The rotation multiplies from the left (a world
/// rotation).
Quat rotateYaw(Quat q, double deltaYawDeg) =>
    (yawRotation(deltaYawDeg) * q).normalized;

/// [v] turned about world +y by the same rotation as [rotateYaw].
List<double> rotateYawVec(List<double> v, double deltaYawDeg) =>
    rotateVec(yawRotation(deltaYawDeg), v);

/// Camera-to-world pose of the back camera held upright in portrait, aimed
/// at [yawDeg] / [pitchDeg], with an extra [rollDeg] about the optical axis.
///
/// Log poses use the sensor-native (landscape) camera axes, so a portrait
/// hold has camera +x = screen down and camera +y = screen right
/// (`_cameraInDevice` in `pose_conversion.dart`): a −90° roll about the
/// optical axis. [Quat.identity] is a landscape hold.
Quat portraitHoldQuat(double yawDeg, double pitchDeg, {double rollDeg = 0}) =>
    (yawRotation(yawDeg) *
            Quat.axisAngle(const [1, 0, 0], pitchDeg) *
            Quat.axisAngle(const [0, 0, 1], -90 + rollDeg))
        .normalized;

/// Unit copy of [v]; null for a zero vector.
List<double>? normalizeVec(List<double> v) {
  final n = _norm(v);
  if (n == 0) return null;
  return [v[0] / n, v[1] / n, v[2] / n];
}
