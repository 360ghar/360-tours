import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/aim_tracker.dart';
import 'package:tours360/features/capture/domain/auto_shutter.dart';
import 'package:tours360/features/capture/domain/pivot_monitor.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

import 'support/pose_replay.dart';

ShutterInputs _ok({
  double? aim = 1,
  double? rate = 0.01,
  PivotState pivot = PivotState.ok,
  String tracking = 'good',
  bool busy = false,
  bool stepBack = false,
}) => ShutterInputs(
  aimErrorDeg: aim,
  rateRadS: rate,
  pivot: pivot,
  tracking: tracking,
  busy: busy,
  stepBackPending: stepBack,
);

void main() {
  group('block', () {
    final s = AutoShutter();

    test('nothing blocks a still, aimed phone', () {
      expect(s.block(_ok()), ShutterBlock.none);
      expect(s.block(_ok(pivot: PivotState.unknown)), ShutterBlock.none);
      expect(s.block(_ok(pivot: PivotState.warn)), ShutterBlock.none);
      expect(s.block(_ok(tracking: 'limited')), ShutterBlock.none);
    });

    test('limits: aim 3.0° passes, rate 0.1 rad/s does not', () {
      expect(s.block(_ok(aim: 3.0)), ShutterBlock.none);
      expect(s.block(_ok(aim: 3.01)), ShutterBlock.aim);
      expect(s.block(_ok(rate: 0.0999)), ShutterBlock.none);
      expect(s.block(_ok(rate: 0.1)), ShutterBlock.moving);
    });

    test('unknown aim or rate blocks', () {
      expect(s.block(_ok(aim: null)), ShutterBlock.aim);
      expect(s.block(_ok(rate: null)), ShutterBlock.moving);
    });

    test('tracking unavailable or unknown text blocks', () {
      expect(s.block(_ok(tracking: 'unavailable')), ShutterBlock.tracking);
      expect(s.block(_ok(tracking: 'odd')), ShutterBlock.tracking);
    });

    test('order: busy, step-back, tracking, pivot, aim, moving', () {
      final all = _ok(
        aim: 10,
        rate: 1,
        pivot: PivotState.block,
        tracking: 'unavailable',
        busy: true,
        stepBack: true,
      );
      expect(s.block(all), ShutterBlock.busy);
      expect(
        s.block(
          _ok(
            aim: 10,
            rate: 1,
            pivot: PivotState.block,
            tracking: 'unavailable',
            stepBack: true,
          ),
        ),
        ShutterBlock.stepBack,
      );
      expect(
        s.block(
          _ok(
            aim: 10,
            rate: 1,
            pivot: PivotState.block,
            tracking: 'unavailable',
          ),
        ),
        ShutterBlock.tracking,
      );
      expect(
        s.block(_ok(aim: 10, rate: 1, pivot: PivotState.block)),
        ShutterBlock.pivot,
      );
      expect(s.block(_ok(aim: 10, rate: 1)), ShutterBlock.aim);
    });
  });

  group('shouldFire', () {
    test('fires on the second clear update, once, until rearm', () {
      final s = AutoShutter();
      expect(s.shouldFire(_ok()), isFalse);
      expect(s.shouldFire(_ok()), isTrue);
      expect(s.fired, isTrue);
      expect(s.shouldFire(_ok()), isFalse);
      expect(s.shouldFire(_ok()), isFalse);
      s.rearm();
      expect(s.shouldFire(_ok()), isFalse);
      expect(s.shouldFire(_ok()), isTrue);
    });

    test('a blocked update resets the run', () {
      final s = AutoShutter();
      expect(s.shouldFire(_ok()), isFalse);
      expect(s.shouldFire(_ok(rate: 0.2)), isFalse);
      expect(s.shouldFire(_ok()), isFalse);
      expect(s.shouldFire(_ok()), isTrue);
    });

    test('pivot block, busy and step-back never fire', () {
      for (final blocked in [
        _ok(pivot: PivotState.block),
        _ok(busy: true),
        _ok(stepBack: true),
      ]) {
        final s = AutoShutter();
        for (var i = 0; i < 5; i++) {
          expect(s.shouldFire(blocked), isFalse);
        }
      }
    });
  });

  test('replay: one fire per hold, none while settling or turning', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final targets = planFor(replay.intrinsics).targets.take(6).toList();
    final holds = replay.segmentsNamed('hold');
    final aim = AimTracker();
    final pivot = PivotMonitor();
    final shutter = AutoShutter();
    double? yawOrigin;
    var current = 0;
    final fires = <({int target, double t})>[];

    for (final s in replay.samples) {
      final raw = s.logQuat;
      if (yawOrigin == null) {
        final yp = yawPitchFromLogPose(raw);
        if (yp.pitchDeg.abs() < 60) yawOrigin = yp.yawDeg;
      }
      if (yawOrigin == null) continue;
      final app = rotateYaw(raw, -yawOrigin);
      aim.add(s.t, app);
      pivot.add(s.t, s.p!, trackingGood: s.tracking == 'good');
      if (current >= targets.length) continue;
      final inputs = ShutterInputs(
        aimErrorDeg: aim.aimErrorDeg(targets[current].direction),
        rateRadS: aim.angularRateRadS,
        pivot: pivot.state(),
        tracking: s.tracking,
      );
      if (shutter.shouldFire(inputs)) {
        fires.add((target: current, t: s.t));
        if (pivot.anchor == null) pivot.anchorNow();
        current++;
        shutter.rearm();
      }
    }

    expect(yawOrigin, closeTo(kReplayYawOffsetDeg, 1e-3));
    expect([for (final f in fires) f.target], [0, 1, 2, 3, 4, 5]);
    for (final f in fires) {
      final hold = holds.firstWhere((h) => h.target == f.target);
      expect(hold.contains(f.t), isTrue, reason: 'fire at ${f.t}');
    }
  });

  test('replay: the 5 cm pivot plateau blocks an aimed, still phone', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final drift = replay.segmentsNamed('drift').last;
    final pivot = PivotMonitor()..anchor = [0, 0, 0];
    final shutter = AutoShutter();
    var checked = 0;
    for (final s in replay.samples) {
      pivot.add(s.t, s.p!, trackingGood: true);
      // Once the 1.5 s window holds only plateau samples.
      if (s.t < drift.t0 + 1.5 || s.t > drift.t1) continue;
      final inputs = ShutterInputs(
        aimErrorDeg: 0.5,
        rateRadS: 0.01,
        pivot: pivot.state(),
        tracking: s.tracking,
      );
      expect(shutter.block(inputs), ShutterBlock.pivot);
      expect(shutter.shouldFire(inputs), isFalse);
      checked++;
    }
    expect(checked, greaterThan(2));
  });
}
