import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/coverage_grid.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

import 'support/pose_replay.dart';

CoverageGrid _paintPlan(CameraIntrinsics k, {bool skipNadir = false}) {
  final grid = CoverageGrid();
  for (final t in planFor(k).targets) {
    if (skipNadir && t.isNadir) continue;
    grid.paintFrame(portraitHoldQuat(t.yawDeg, t.pitchDeg), k);
  }
  return grid;
}

void main() {
  test('5° cells: 36 rows × 72 columns, empty at first', () {
    final grid = CoverageGrid();
    expect(grid.rows, 36);
    expect(grid.cols, 72);
    expect(grid.fraction, 0);
    expect(grid.version, 0);
  });

  for (final (name, k) in [('main', kMainLensK), ('ultra-wide', kUltraWideK)]) {
    test('$name: full plan + nadir covers at least 99 %', () {
      final grid = _paintPlan(k);
      expect(grid.fraction, greaterThanOrEqualTo(0.99));
    });
  }

  test('the pole rings already reach the poles; the horizon ring does not', () {
    // The planner snaps the pole rings so that the frame edge touches the
    // pole, so the plan without the nadir shot also covers the sphere.
    expect(_paintPlan(kMainLensK, skipNadir: true).fraction, greaterThan(0.99));
    final horizon = CoverageGrid();
    for (final t in planFor(kMainLensK).targets.where((t) => t.pitchDeg == 0)) {
      horizon.paintFrame(portraitHoldQuat(t.yawDeg, t.pitchDeg), kMainLensK);
    }
    expect(horizon.isCovered(0, 0), isFalse);
    expect(horizon.isCovered(35, 0), isFalse);
    expect(horizon.fraction, lessThan(0.9));
  });

  test('one horizon frame: fraction equals its solid angle', () {
    final grid = CoverageGrid()..paintFrame(portraitHoldQuat(0, 0), kMainLensK);
    // Portrait main lens, about 56° × 70.7°: about 0.087 of the sphere
    // (4·asin(sin(a/2)·sin(b/2)) / 4π).
    expect(grid.fraction, closeTo(0.087, 0.01));
    // The cell at the horizon, longitude +2.5°, is covered; the opposite
    // side is not.
    expect(grid.isCovered(17, 36), isTrue);
    expect(grid.isCovered(17, 0), isFalse);
    expect(grid.version, 1);
  });

  test('cells near the poles weigh less (cos-latitude)', () {
    final pole = CoverageGrid()
      ..paintFrame(portraitHoldQuat(0, -90), kMainLensK);
    final horizon = CoverageGrid()
      ..paintFrame(portraitHoldQuat(0, 0), kMainLensK);
    // The same frame covers the same solid angle wherever it points.
    expect(pole.fraction, closeTo(horizon.fraction, 0.01));
  });

  test('painting the same frame twice changes nothing; clear resets', () {
    final grid = CoverageGrid()
      ..paintFrame(portraitHoldQuat(36, 0), kMainLensK);
    final f = grid.fraction;
    grid.paintFrame(portraitHoldQuat(36, 0), kMainLensK);
    expect(grid.fraction, f);
    expect(grid.version, 1);
    grid.clear();
    expect(grid.fraction, 0);
    expect(grid.version, 2);
  });
}
