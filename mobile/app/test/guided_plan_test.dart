import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';

import 'support/pose_replay.dart';

Map<String, dynamic> _viaJson(GuidedPlan plan) =>
    jsonDecode(jsonEncode(plan.toJson())) as Map<String, dynamic>;

void main() {
  for (final (name, k) in [('main', kMainLensK), ('ultra-wide', kUltraWideK)]) {
    test('$name: planner targets in order, then the nadir last, once', () {
      final profile = CameraProfile.fromIntrinsics(k, name: name);
      final planned = const CaptureTargetPlanner().createPlan(profile).targets;
      final plan = GuidedPlan.forProfile(profile);

      expect(plan.length, planned.length + 1);
      for (var i = 0; i < planned.length; i++) {
        expect(plan.targets[i].index, i);
        expect(plan.targets[i].yawDeg, planned[i].yaw);
        expect(plan.targets[i].pitchDeg, planned[i].pitch);
        expect(plan.targets[i].isNadir, isFalse);
      }
      expect(plan.targets.where((t) => t.isNadir), hasLength(1));
      expect(
        plan.targets.where((t) => t.pitchDeg == kNadirPitchDeg),
        hasLength(1),
      );
      expect(plan.nadir, same(plan.targets.last));
      expect(plan.nadir.isNadir, isTrue);
      expect(plan.nadir.yawDeg, 0);
      expect(plan.nadir.pitchDeg, -90);
      expect(plan.nadir.index, plan.length - 1);
    });
  }

  test('main lens: the first 6 targets are the horizon ring, 36° apart', () {
    final plan = planFor(kMainLensK);
    expect(
      [for (final t in plan.targets.take(6)) t.yawDeg],
      [0, 36, 72, 108, 144, 180],
    );
    expect(plan.targets.take(6).every((t) => t.pitchDeg == 0), isTrue);
  });

  test('JSON round trip keeps the profile and every target', () {
    final plan = planFor(kUltraWideK);
    final back = GuidedPlan.fromJson(_viaJson(plan));
    expect(back.profile.hFovDeg, plan.profile.hFovDeg);
    expect(back.profile.vFovDeg, plan.profile.vFovDeg);
    expect(back.profile.name, plan.profile.name);
    expect(back.length, plan.length);
    for (var i = 0; i < plan.length; i++) {
      expect(back.targets[i].yawDeg, plan.targets[i].yawDeg);
      expect(back.targets[i].pitchDeg, plan.targets[i].pitchDeg);
      expect(back.targets[i].isNadir, plan.targets[i].isNadir);
    }
  });

  test('fromJson throws FormatException for a nadir off (0, -90) '
      '(review F16)', () {
    final good = _viaJson(planFor(kMainLensK));
    final targets = (good['targets'] as List).cast<Map<String, dynamic>>();
    for (final moved in [
      {'yawDeg': 0.0, 'pitchDeg': 0.0},
      {'yawDeg': 36.0, 'pitchDeg': -90.0},
    ]) {
      expect(
        () => GuidedPlan.fromJson({
          ...good,
          'targets': [
            ...targets.take(targets.length - 1),
            {...targets.last, ...moved},
          ],
        }),
        throwsFormatException,
        reason: '$moved',
      );
    }
  });

  test('fromJson throws FormatException for a broken plan', () {
    final good = _viaJson(planFor(kMainLensK));
    final targets = (good['targets'] as List).cast<Map<String, dynamic>>();

    expect(
      () => GuidedPlan.fromJson({...good, 'targets': <Object>[]}),
      throwsFormatException,
    );
    expect(
      () => GuidedPlan.fromJson({
        ...good,
        'profile': {...good['profile'] as Map, 'hFovDeg': 180},
      }),
      throwsFormatException,
    );
    // The nadir is not last.
    expect(
      () => GuidedPlan.fromJson({
        ...good,
        'targets': [targets.last, ...targets.take(targets.length - 1)],
      }),
      throwsFormatException,
    );
    // A target with a wrong type.
    expect(
      () => GuidedPlan.fromJson({
        ...good,
        'targets': [
          {...targets.first, 'yawDeg': 'x'},
          ...targets.skip(1),
        ],
      }),
      throwsFormatException,
    );
  });
}
