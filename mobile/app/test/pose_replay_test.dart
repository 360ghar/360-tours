import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

import 'support/pose_replay.dart';

const _update = bool.fromEnvironment('UPDATE_FIXTURES');

void main() {
  test('the committed fixture is the generator output (≤ 50 KB)', () {
    final text = precisePanV1().encode();
    final file = File(kPrecisePanFixturePath);
    if (_update) file.writeAsStringSync(text);
    expect(file.readAsStringSync(), text);
    expect(file.lengthSync(), lessThanOrEqualTo(50 * 1024));
  });

  test('decode then encode gives the same text', () {
    final text = File(kPrecisePanFixturePath).readAsStringSync();
    expect(PoseReplay.decode(text).encode(), text);
  });

  test('precise fixture: 6 holds of 0.6 s, a 3 cm and a 5 cm drift', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    expect(replay.mode, CaptureMode.precise);
    expect(replay.intrinsics.fx, 2843.5);
    final holds = replay.segmentsNamed('hold');
    expect([for (final h in holds) h.target], [0, 1, 2, 3, 4, 5]);
    for (final h in holds) {
      expect(h.t1 - h.t0, closeTo(0.6 - 1 / 30, 1e-3));
    }
    final drifts = replay.segmentsNamed('drift');
    expect([for (final d in drifts) d.offsetM], [0.03, 0.05]);
    for (final d in drifts) {
      expect(d.t1 - d.t0, greaterThan(1.5));
    }
    expect(
      replay.samples.every(
        (s) =>
            s.frame == PoseFrameMsg.arkitCamera &&
            s.p != null &&
            s.tracking == 'good',
      ),
      isTrue,
    );
    // Times rise strictly.
    for (var i = 1; i < replay.samples.length; i++) {
      expect(replay.samples[i].t, greaterThan(replay.samples[i - 1].t));
    }
  });

  test('holds aim at their plan target (app yaw = raw − 17°)', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final targets = planFor(replay.intrinsics).targets;
    for (final h in replay.segmentsNamed('hold')) {
      final target = targets[h.target!];
      for (final s in replay.samples.where((s) => h.contains(s.t))) {
        final app = rotateYaw(s.logQuat, -kReplayYawOffsetDeg);
        expect(
          angleBetweenDeg(forwardOf(app), target.direction),
          lessThan(0.1),
        );
      }
    }
  });

  test('quick pan: CoreMotion attitudes that convert back to the plan', () {
    final replay = generatePan(
      mode: CaptureMode.quick,
      intrinsics: kUltraWideK,
    );
    expect(replay.segmentsNamed('drift'), isEmpty);
    expect(
      replay.samples.every(
        (s) => s.frame == PoseFrameMsg.coremotionDevice && s.p == null,
      ),
      isTrue,
    );
    final targets = planFor(kUltraWideK).targets;
    final hold = replay.segmentsNamed('hold')[2];
    final s = replay.samples.firstWhere((s) => hold.contains(s.t));
    final yp = yawPitchFromLogPose(s.logQuat);
    expect(yp.yawDeg, closeTo(targets[2].yawDeg + kReplayYawOffsetDeg, 0.1));
    expect(yp.pitchDeg, closeTo(0, 0.1));
  });

  test('deviceAttitudeForLogPose inverts logPoseFromCoreMotion', () {
    final log = portraitHoldQuat(33, -41, rollDeg: 5);
    final back = logPoseFromCoreMotion(deviceAttitudeForLogPose(log));
    expect(quatAngleRad(back, log), closeTo(0, 1e-9));
  });

  test('toPoseMsgs keeps the raw values', () {
    final replay = PoseReplay.load(kPrecisePanFixturePath);
    final msg = replay.toPoseMsgs()[10];
    final s = replay.samples[10];
    expect(msg.qw, s.q.w);
    expect(msg.px, s.p![0]);
    expect(msg.timestampS, s.t);
    expect(msg.frame, PoseFrameMsg.arkitCamera);
  });
}
