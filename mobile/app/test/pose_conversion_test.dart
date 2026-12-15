import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';

/// Hand-checked cases from the WS1 M1.0 ExecPlan (M0b). Yaw/pitch must match
/// the backend's `yaw_pitch_from_rotation(arkit_to_cv(R))`.
const _x = [1.0, 0.0, 0.0];
const _y = [0.0, 1.0, 0.0];
const _z = [0.0, 0.0, 1.0];

void _expectYawPitch(
  Quat logPose,
  double yaw,
  double pitch, {
  double tol = 1e-6,
}) {
  final yp = yawPitchFromLogPose(logPose);
  expect(yp.yawDeg, closeTo(yaw, tol), reason: 'yaw of $logPose');
  expect(yp.pitchDeg, closeTo(pitch, tol), reason: 'pitch of $logPose');
}

void main() {
  group('ARKit', () {
    test('identity looks at the horizon', () {
      _expectYawPitch(logPoseFromArkit(Quat.identity), 0, 0);
    });

    test('-90 deg about world +y is a right turn', () {
      _expectYawPitch(logPoseFromArkit(Quat.axisAngle(_y, -90)), 90, 0);
    });

    test('+30 deg about camera +x looks up', () {
      _expectYawPitch(logPoseFromArkit(Quat.axisAngle(_x, 30)), 0, 30);
    });

    test('golden contract frame 1 is yaw 45, level', () {
      // The golden stores 7 decimals.
      _expectYawPitch(
        const Quat(w: 0.9238795, x: 0, y: -0.3826834, z: 0),
        45,
        0,
        tol: 1e-4,
      );
    });
  });

  group('CoreMotion (device-to-reference)', () {
    test('portrait upright, back camera at the horizon', () {
      _expectYawPitch(logPoseFromCoreMotion(Quat.axisAngle(_x, 90)), 0, 0);
    });

    test('tilted back 30 deg looks up 30 deg', () {
      _expectYawPitch(logPoseFromCoreMotion(Quat.axisAngle(_x, 120)), 0, 30);
    });

    test('turned right 90 deg about the vertical', () {
      final q = Quat.axisAngle(_z, -90) * Quat.axisAngle(_x, 90);
      _expectYawPitch(logPoseFromCoreMotion(q), 90, 0);
    });

    test('flat, screen up: the back camera looks straight down', () {
      expect(
        yawPitchFromLogPose(logPoseFromCoreMotion(Quat.identity)).pitchDeg,
        closeTo(-90, 1e-6),
      );
    });

    test('portrait upright: image x points down, a 90 deg roll', () {
      // The sensor grid is landscape; held in portrait, image x is vertical.
      final m = logPoseFromCoreMotion(Quat.axisAngle(_x, 90)).toMatrix();
      expect(m[3].abs(), closeTo(1, 1e-9)); // R[1][0]: world-y part of image x
    });
  });

  group('Quat', () {
    test('matrix round trip keeps w >= 0', () {
      for (final q in [
        Quat.axisAngle(const [1, 2, 3], 170),
        Quat.axisAngle(_y, -179),
        Quat.axisAngle(_z, 45),
      ]) {
        final back = Quat.fromMatrix(q.toMatrix());
        expect(back.w, greaterThanOrEqualTo(0));
        final m1 = q.toMatrix(), m2 = back.toMatrix();
        for (var i = 0; i < 9; i++) {
          expect(m2[i], closeTo(m1[i], 1e-12));
        }
      }
    });

    test('product applies the right operand first', () {
      final r = (Quat.axisAngle(_z, 90) * Quat.axisAngle(_x, 90)).toMatrix();
      // Rx(90) maps +y to +z; Rz(90) keeps +z.  Column 1 of R is R*(0,1,0).
      expect([r[1], r[4], r[7]].map((v) => v.abs() < 1e-12 ? 0.0 : v), [
        0,
        0,
        1,
      ]);
    });
  });
}
