import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/aim_tracker.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

import 'support/pose_replay.dart';

void main() {
  test('rate is null until 3 poses are in the window', () {
    final a = AimTracker();
    expect(a.angularRateRadS, isNull);
    expect(a.aimErrorDeg(logDirection(0, 0)), isNull);
    a.add(0, portraitHoldQuat(0, 0));
    a.add(1 / 30, portraitHoldQuat(0, 0));
    expect(a.angularRateRadS, isNull);
    a.add(2 / 30, portraitHoldQuat(0, 0));
    expect(a.angularRateRadS, closeTo(0, 1e-12));
  });

  test('a non-finite or zero sample makes aim and rate unknown '
      '(review F48)', () {
    for (final (t, q) in [
      (double.nan, portraitHoldQuat(0, 0)),
      (1.0, const Quat(w: double.nan, x: 0, y: 0, z: 0)),
      (1.0, const Quat(w: 0, x: 0, y: 0, z: 0)),
    ]) {
      final a = AimTracker();
      for (var i = 0; i < 3; i++) {
        a.add(i / 30, portraitHoldQuat(0, 0));
      }
      a.add(t, q);
      expect(a.angularRateRadS, isNull, reason: '$t $q');
      expect(a.aimErrorDeg(logDirection(0, 0)), isNull, reason: '$t $q');
    }
  });

  test('a steady turn gives its rate in rad/s', () {
    final a = AimTracker();
    const rateDegS = 10.0;
    for (var i = 0; i <= 30; i++) {
      final t = i / 30;
      a.add(t, portraitHoldQuat(rateDegS * t, 20));
    }
    expect(a.angularRateRadS, closeTo(rateDegS * math.pi / 180, 1e-9));
  });

  test('only the last 0.2 s count', () {
    final a = AimTracker();
    // Fast turn, then 0.3 s still.
    for (var i = 0; i < 15; i++) {
      a.add(i / 30, portraitHoldQuat(i * 4.0, 0));
    }
    expect(a.angularRateRadS, greaterThan(1));
    for (var i = 15; i < 24; i++) {
      a.add(i / 30, portraitHoldQuat(14 * 4.0, 0));
    }
    expect(a.angularRateRadS, closeTo(0, 1e-12));
  });

  test('a pose that is not later than the last one starts a new window', () {
    final a = AimTracker();
    for (var i = 0; i < 5; i++) {
      a.add(i / 30, portraitHoldQuat(i * 1.0, 0));
    }
    a.add(0.05, portraitHoldQuat(0, 0));
    expect(a.angularRateRadS, isNull);
    a.add(0.05, portraitHoldQuat(0, 0));
    expect(a.angularRateRadS, isNull);
  });

  test('aim error is the angle to the target, also at the nadir', () {
    final a = AimTracker()..add(0, portraitHoldQuat(40, -87));
    expect(a.aimErrorDeg(logDirection(0, -90)), closeTo(3, 1e-9));
    a.add(0.1, portraitHoldQuat(12, 0));
    expect(a.aimErrorDeg(logDirection(10, 0)), closeTo(2, 1e-9));
  });

  test('replay: still in the holds, fast in the middle of the turns', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final a = AimTracker();
    for (final s in replay.samples) {
      a.add(s.t, s.logQuat);
      final rate = a.angularRateRadS;
      for (final h in replay.segmentsNamed('hold')) {
        if (s.t >= h.t0 + 0.25 && s.t <= h.t1) {
          expect(rate, lessThan(0.1), reason: 'hold at t=${s.t}');
        }
      }
      for (final turn in replay.segmentsNamed('turn')) {
        final mid = (turn.t0 + turn.t1) / 2;
        if ((s.t - mid).abs() < 0.05) {
          expect(rate, greaterThan(0.5), reason: 'turn at t=${s.t}');
        }
      }
    }
  });
}
