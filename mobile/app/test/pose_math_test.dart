import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

import 'support/seeded.dart';

Matcher _vec(List<double> expected, [double tol = 1e-9]) =>
    predicate<List<double>>(
      (v) => List.generate(
        3,
        (i) => (v[i] - expected[i]).abs() <= tol,
      ).every((ok) => ok),
      'vector close to $expected',
    );

void main() {
  group('logDirection and forwardOf', () {
    test('yaw 0, pitch 0 looks along −z; turn right is +x; up is +y', () {
      expect(logDirection(0, 0), _vec([0, 0, -1]));
      expect(logDirection(90, 0), _vec([1, 0, 0]));
      expect(logDirection(0, 90), _vec([0, 1, 0]));
      expect(logDirection(0, -90), _vec([0, -1, 0]));
    });

    test('identity looks along −z; forwardOf matches yawPitchFromLogPose', () {
      expect(forwardOf(Quat.identity), _vec([0, 0, -1]));
      final q = Quat.axisAngle(const [0.3, -1, 0.2], 37);
      final yp = yawPitchFromLogPose(q);
      expect(forwardOf(q), _vec(logDirection(yp.yawDeg, yp.pitchDeg)));
    });
  });

  group('angles', () {
    test('angleBetweenDeg is exact for small and large angles', () {
      expect(angleBetweenDeg(logDirection(0, 0), logDirection(0, 0)), 0);
      expect(
        angleBetweenDeg(logDirection(0, 0), logDirection(0.001, 0)),
        closeTo(0.001, 1e-9),
      );
      expect(
        angleBetweenDeg(logDirection(0, 0), logDirection(180, 0)),
        closeTo(180, 1e-9),
      );
    });

    test('quatAngleRad treats q and −q alike', () {
      final a = Quat.axisAngle(const [0, 1, 0], 10);
      final b = Quat.axisAngle(const [0, 1, 0], 10.5);
      expect(quatAngleRad(a, b), closeTo(0.5 * math.pi / 180, 1e-12));
      final negB = Quat(w: -b.w, x: -b.x, y: -b.y, z: -b.z);
      expect(quatAngleRad(a, negB), closeTo(0.5 * math.pi / 180, 1e-12));
    });
  });

  group('rotateYaw', () {
    test('adds yaw and keeps pitch, also for a pitched and rolled pose', () {
      final q = portraitHoldQuat(20, 35, rollDeg: 7);
      final before = yawPitchFromLogPose(q);
      final turned = yawPitchFromLogPose(rotateYaw(q, 50));
      expect(turned.yawDeg, closeTo(before.yawDeg + 50, 1e-9));
      expect(turned.pitchDeg, closeTo(before.pitchDeg, 1e-9));
      // Roll about the optical axis does not change.
      expect(
        quatAngleRad(rotateYaw(q, 50), portraitHoldQuat(70, 35, rollDeg: 7)),
        closeTo(0, 1e-9),
      );
    });

    test('rotateYawVec turns a vector like rotateYaw turns a pose', () {
      expect(
        rotateYawVec(logDirection(10, 20), 30),
        _vec(logDirection(40, 20)),
      );
      expect(rotateYawVec(const [0, 1, 0], 30), _vec([0, 1, 0]));
    });
  });

  group('portraitHoldQuat', () {
    test('equals the CoreMotion conversion of an upright portrait phone', () {
      // Device x right, y up, z out of the screen; tilt it upright.
      final upright = Quat.axisAngle(const [1, 0, 0], 90);
      final fromCoreMotion = logPoseFromCoreMotion(upright);
      expect(
        quatAngleRad(fromCoreMotion, portraitHoldQuat(0, 0)),
        closeTo(0, 1e-9),
      );
    });

    test('camera +x is world down and camera +y is world right', () {
      final q = portraitHoldQuat(0, 0);
      expect(rotateVec(q, const [1, 0, 0]), _vec([0, -1, 0]));
      expect(rotateVec(q, const [0, 1, 0]), _vec([1, 0, 0]));
      expect(forwardOf(q), _vec([0, 0, -1]));
    });

    test('aims at the requested yaw and pitch', () {
      final yp = yawPitchFromLogPose(portraitHoldQuat(-120, 40));
      expect(yp.yawDeg, closeTo(-120, 1e-9));
      expect(yp.pitchDeg, closeTo(40, 1e-9));
    });
  });

  test('aim error at the nadir uses the angle, not yaw/pitch deltas', () {
    // At the nadir yaw is undefined: two poses 2° apart can differ by any
    // yaw. The angle between optical axes stays 2°.
    final nadir = logDirection(0, -90);
    final q = portraitHoldQuat(137, -88);
    expect(angleBetweenDeg(forwardOf(q), nadir), closeTo(2, 1e-9));
  });

  test('normalizeVec', () {
    expect(normalizeVec(const [3, 0, 4]), _vec([0.6, 0, 0.8]));
    expect(normalizeVec(const [0, 0, 0]), isNull);
  });

  test('a yaw turn moves any direction in yaw alone and keeps its length', () {
    forSeeds(1000, (random) {
      final yaw = random.between(-720, 720);
      final pitch = random.between(-90, 90);
      final turn = random.between(-720, 720);
      final turned = rotateYawVec(logDirection(yaw, pitch), turn);
      expect(turned, _vec(logDirection(yaw + turn, pitch)));
      final pose = portraitHoldQuat(
        yaw,
        pitch,
        rollDeg: random.between(-180, 180),
      );
      expect(
        forwardOf(rotateYaw(pose, turn)),
        _vec(logDirection(yaw + turn, pitch)),
      );
      final there = angleBetweenDeg(logDirection(yaw, pitch), turned);
      expect(there, inInclusiveRange(0, 180));
      expect(
        there,
        closeTo(angleBetweenDeg(turned, logDirection(yaw, pitch)), 1e-9),
      );
    });
  });
}
