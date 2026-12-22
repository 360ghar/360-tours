import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/stitching/overlap_residual.dart';

import 'support/pose_replay.dart';
import 'support/synthetic_capture.dart';

/// Calibration of [kResidualThreshold] (ExecPlan `ws1-m1-1-capture-ux.md`,
/// S1 and the Decision Log entry "kResidualThreshold must not flag normal
/// handheld pose error").
///
/// Measured values (residualWidth 512; 1024 gives the same values within
/// 0.1 on these frames and moves them by at most 0.4 at preview sizes,
/// with no gap either):
/// true poses max 0.53 (Precise) / 0.71 (Quick); every frame off a seeded
/// 1–2° (seeds 1–8) max 17.93 (Precise seed 6) / 16.85 (Quick seed 4); one
/// frame off 4°: Precise frame 0 11.08, frame 3 16.05; Quick frame 0 15.09,
/// frame 3 14.92. The jitter case and the 4° frame do not separate, so the
/// threshold is just above the jitter maximum and the flagged case below
/// uses the smallest flagged offset (Precise frame 3: 5°, 18.32). The
/// PERF test prints the same cases at the real preview sizes.
void main() {
  late SyntheticScene scene;
  late GuidedPlan precise;
  late GuidedPlan quick;
  late CameraIntrinsics kPrecise;
  late CameraIntrinsics kQuick;
  late List<SyntheticFrame> preciseTruth;
  late List<SyntheticFrame> quickTruth;

  setUpAll(() {
    scene = SyntheticScene.procedural(width: 1024, seed: 7);
    precise = planFor(kMainLensK);
    quick = planFor(kUltraWideK);
    kPrecise = kMainLensK.scaledTo(320, 240);
    kQuick = kUltraWideK.scaledTo(320, 240);
    preciseTruth = syntheticCapture(scene, precise, kPrecise);
    quickTruth = syntheticCapture(scene, quick, kQuick);
  });

  ResidualReport check(List<SyntheticFrame> frames, GuidedPlan plan) =>
      checkOverlaps(
        frames: [for (final f in frames) f.toResidualFrame()],
        targets: plan.targets,
      );

  SyntheticFrame relog(SyntheticFrame f, Quat Function(Quat) err) =>
      SyntheticFrame(
        target: f.target,
        truePose: f.truePose,
        loggedPose: err(f.truePose),
        k: f.k,
        rgb: f.rgb,
      );

  double maxResidual(ResidualReport r) =>
      r.frames.map((f) => f.meanAbsDiff).reduce(math.max);

  test('true poses: no weak target, full coverage', () {
    for (final (plan, truth) in [
      (precise, preciseTruth),
      (quick, quickTruth),
    ]) {
      final r = check(truth, plan);
      expect(r.weakTargets, isEmpty);
      expect(r.coverageFraction, greaterThan(0.999));
      expect(maxResidual(r), lessThan(1));
      expect(r.frames.every((f) => f.pairCount > 0), isTrue);
      expect(r.maskWidth, 512);
      expect(r.maskHeight, 256);
      expect(r.coverageMask.length, 512 * 256);
    }
  });

  test('every frame off a seeded 1–2° (handheld error): no residual '
      'target', () {
    var worst = 0.0;
    for (final (plan, truth) in [
      (precise, preciseTruth),
      (quick, quickTruth),
    ]) {
      for (var seed = 1; seed <= 8; seed++) {
        final rng = math.Random(seed);
        final r = check([
          for (final f in truth)
            relog(f, (q) => randomAxisError(q, 1 + rng.nextDouble(), rng)),
        ], plan);
        worst = math.max(worst, maxResidual(r));
        expect(
          r.weakReasons.values,
          isNot(contains(WeakReason.residual)),
          reason: 'seed $seed, ${plan.length} targets',
        );
      }
    }
    // The threshold sits just above the measured maximum (17.93).
    expect(worst, lessThan(kResidualThreshold));
    expect(worst, greaterThan(kResidualThreshold - 1));
  });

  test('Precise frame 3 off 5° is the only residual target', () {
    final rng = math.Random(102);
    final r = check([
      for (final f in preciseTruth)
        f.target.index == 3 ? relog(f, (q) => aimError(q, 5, rng)) : f,
    ], precise);
    expect(r.weakReasons, {3: WeakReason.residual});
    expect(
      r.frames.firstWhere((f) => f.targetIndex == 3).weak,
      WeakReason.residual,
    );
  });

  test('a pole-ring frame off 4° is a residual target', () {
    final pole = precise.targets.lastWhere((t) => t.pitchDeg > 30).index;
    final rng = math.Random(99 + pole);
    final r = check([
      for (final f in preciseTruth)
        f.target.index == pole ? relog(f, (q) => aimError(q, 4, rng)) : f,
    ], precise);
    expect(r.weakReasons, {pole: WeakReason.residual});
  });

  test('Precise horizon frame missing: its target is a coverage target', () {
    final frames = [
      for (final f in preciseTruth)
        if (f.target.index != 2) f,
    ];
    final r = check(frames, precise);
    expect(r.weakReasons, {2: WeakReason.coverage});
    expect(r.coverageFraction, lessThan(0.995));
    // The target has no frame, so no FrameResidual names it.
    expect(r.frames.any((f) => f.targetIndex == 2), isFalse);
  });

  test('Quick horizon frame missing leaves no hole (wide overlap)', () {
    // A skipped Quick target can go unreported here; the controller tracks
    // skipped targets itself.
    final r = check([
      for (final f in quickTruth)
        if (f.target.index != 2) f,
    ], quick);
    expect(r.weakTargets, isEmpty);
  });

  test('a lone frame is isolated; isolated wins over coverage', () {
    final r = check([preciseTruth.first], precise);
    expect(r.frames.single.weak, WeakReason.isolated);
    expect(r.frames.single.pairCount, 0);
    expect(r.weakReasons[0], WeakReason.isolated);
    // The rest of the sphere is a hole: other targets are coverage targets.
    expect(r.weakReasons[1], WeakReason.coverage);
    expect(r.coverageFraction, lessThan(0.15));
  });

  test('no frames: every target with a hole share is a coverage target', () {
    final r = checkOverlaps(frames: const [], targets: precise.targets);
    expect(r.frames, isEmpty);
    expect(r.coverageFraction, 0);
    expect(r.weakReasons.values.toSet(), {WeakReason.coverage});
  });
}
