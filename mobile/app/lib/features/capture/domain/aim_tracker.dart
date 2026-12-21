import 'pose_conversion.dart';
import 'pose_math.dart';

/// Aim error and angular rate from successive camera poses (log convention,
/// app yaw).
///
/// Rate: `ω_i = angle(q_i, q_{i−1}) / Δt` ([quatAngleRad]), averaged over
/// the last [windowS] seconds as total angle / total time. The window needs
/// at least [minSamples] poses, else the rate is null (unknown, which the
/// auto-shutter treats as "moving"). A pose whose time is not after the
/// previous one starts a new window (no division by zero, no NaN).
class AimTracker {
  AimTracker({this.windowS = 0.2, this.minSamples = 3});

  final double windowS;
  final int minSamples;

  final List<({double t, Quat q})> _samples = [];

  /// The latest pose, or null before the first [add].
  Quat? get latest => _samples.isEmpty ? null : _samples.last.q;

  /// A sample with a non-finite time or a non-finite or zero quaternion
  /// clears the window: the aim and the rate are then unknown, which blocks
  /// the auto-shutter (a NaN would pass its comparisons).
  void add(double tS, Quat q) {
    final normSq = q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z;
    if (!tS.isFinite || !normSq.isFinite || normSq == 0) {
      _samples.clear();
      return;
    }
    if (_samples.isNotEmpty && tS <= _samples.last.t) _samples.clear();
    _samples.add((t: tS, q: q));
    final from = tS - windowS - 1e-9;
    while (_samples.length > 1 && _samples.first.t < from) {
      _samples.removeAt(0);
    }
  }

  /// Mean angular rate over the window, rad/s; null with fewer than
  /// [minSamples] poses in the window.
  double? get angularRateRadS {
    if (_samples.length < minSamples) return null;
    var angle = 0.0;
    for (var i = 1; i < _samples.length; i++) {
      angle += quatAngleRad(_samples[i].q, _samples[i - 1].q);
    }
    final dt = _samples.last.t - _samples.first.t;
    if (dt <= 0) return null;
    return angle / dt;
  }

  /// Angle between the latest optical axis and [targetDir], degrees; null
  /// before the first pose. Works at the nadir, where yaw is undefined.
  double? aimErrorDeg(List<double> targetDir) {
    final q = latest;
    if (q == null) return null;
    return angleBetweenDeg(forwardOf(q), targetDir);
  }

  void reset() => _samples.clear();
}
