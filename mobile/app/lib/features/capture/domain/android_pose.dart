import 'pose_conversion.dart';

/// Device to game-rotation world (z up) becomes camera to log world (y up).
/// Camera pixels stay in the native landscape grid. A 270-degree sensor
/// reverses both portrait axes compared with a 90-degree sensor.
Quat logQuatFromAndroid(Quat deviceToWorld, int sensorOrientationDeg) {
  if (sensorOrientationDeg != 90 && sensorOrientationDeg != 270) {
    throw const FormatException('Unknown Android sensor orientation');
  }
  return (Quat.axisAngle(const [1, 0, 0], -90) *
          deviceToWorld *
          Quat.axisAngle(const [0, 0, 1], -sensorOrientationDeg.toDouble()))
      .normalized;
}
