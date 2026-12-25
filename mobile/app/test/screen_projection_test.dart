import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/screen_projection.dart';

import 'support/seeded.dart';

/// K with the principal point at the image centre.
const _k = CameraIntrinsics(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016,
  cy: 1512,
  width: 4032,
  height: 3024,
);

const _phone = Size(390, 844);

void main() {
  final target = logDirection(0, 0);
  final p = PreviewProjector(k: _k, viewSize: _phone);

  test('sensor 270 rotates the portrait projection and the edge arrows', () {
    final other = PreviewProjector(
      k: _k,
      viewSize: _phone,
      sensorOrientationDeg: 270,
    );
    final pose = portraitHoldQuat(0, 0);
    final turned = portraitHoldQuat(0, 0, rollDeg: 180);
    for (final dir in [logDirection(9, 12), logDirection(-7, -2)]) {
      final normal = p.project(dir, pose)!;
      final reversed = other.project(dir, pose)!;
      expect(reversed.dx, closeTo(_phone.width - normal.dx, 1e-6));
      expect(reversed.dy, closeTo(_phone.height - normal.dy, 1e-6));
      expect((other.project(dir, turned)! - normal).distance, lessThan(1e-6));
      final arrow = p.screenDirection(dir, pose)!;
      expect(
        (other.screenDirection(dir, pose)! + arrow).distance,
        lessThan(1e-6),
      );
      expect(
        (other.screenDirection(dir, turned)! - arrow).distance,
        lessThan(1e-6),
      );
    }
  });

  test('on target: the dot is at the view centre', () {
    final dot = p.project(target, portraitHoldQuat(0, 0))!;
    expect(dot.dx, closeTo(195, 1e-6));
    expect(dot.dy, closeTo(422, 1e-6));
    expect(p.isOnScreen(dot), isTrue);
  });

  test('turn right 5°: the dot moves left of the centre', () {
    final dot = p.project(target, portraitHoldQuat(5, 0))!;
    expect(dot.dx, lessThan(195 - 10));
    expect(dot.dy, closeTo(422, 1e-6));
  });

  test('tilt up 5°: the dot moves below the centre', () {
    final dot = p.project(target, portraitHoldQuat(0, 5))!;
    expect(dot.dy, greaterThan(422 + 10));
    expect(dot.dx, closeTo(195, 1e-6));
  });

  test('roll keeps the centre on the optical axis', () {
    final dot = p.project(target, portraitHoldQuat(0, 0, rollDeg: 25))!;
    expect(dot.dx, closeTo(195, 1e-6));
    expect(dot.dy, closeTo(422, 1e-6));
  });

  test('pinhole offset: 5° right is f·tan(5°) image pixels, scaled', () {
    final dot = p.project(logDirection(5, 0), portraitHoldQuat(0, 0))!;
    // Aspect fill on 390×844: scale = max(390/3024, 844/4032).
    const scale = 844 / 4032;
    expect(dot.dx - 195, closeTo(2843.5 * 0.0874886635 * scale, 1e-3));
  });

  test('a direction behind the camera gives null', () {
    expect(p.project(logDirection(180, 0), portraitHoldQuat(0, 0)), isNull);
    expect(p.project(logDirection(90, 0), portraitHoldQuat(0, 0)), isNull);
  });

  test('aspect fill on a tall phone crops the left and right sides', () {
    // Image 3024 wide × 4032 tall in portrait; height fills 844 px.
    const scale = 844 / 4032;
    final cropped = (3024 * scale - 390) / 2;
    // A direction at the image's left edge (portrait x = 0).
    final edge = _directionAtPortrait(0, 2016);
    final dot = p.project(edge, portraitHoldQuat(0, 0))!;
    expect(dot.dx, closeTo(-cropped, 1e-6));
    expect(p.isOnScreen(dot), isFalse);
    // The top edge is at y = 0 (no vertical crop).
    final top = p.project(
      _directionAtPortrait(1512, 0),
      portraitHoldQuat(0, 0),
    )!;
    expect(top.dy, closeTo(0, 1e-6));
  });

  test('aspect fill on a wide view crops the top and bottom', () {
    final wide = PreviewProjector(k: _k, viewSize: const Size(1920, 1440));
    const scale = 1920 / 3024;
    final cropped = (4032 * scale - 1440) / 2;
    final top = wide.project(
      _directionAtPortrait(1512, 0),
      portraitHoldQuat(0, 0),
    )!;
    expect(top.dy, closeTo(-cropped, 1e-6));
    final left = wide.project(
      _directionAtPortrait(0, 2016),
      portraitHoldQuat(0, 0),
    )!;
    expect(left.dx, closeTo(0, 1e-6));
    final centre = wide.project(target, portraitHoldQuat(0, 0))!;
    expect(centre, _near(const Offset(960, 720)));
  });

  test('screenDirection points toward targets, also behind the camera', () {
    final right = p.screenDirection(
      logDirection(100, 0),
      portraitHoldQuat(0, 0),
    )!;
    expect(right.dx, closeTo(1, 1e-9));
    final up = p.screenDirection(logDirection(0, 60), portraitHoldQuat(0, 0))!;
    expect(up.dy, closeTo(-1, 1e-9));
    final behindLeft = p.screenDirection(
      logDirection(-150, 0),
      portraitHoldQuat(0, 0),
    )!;
    expect(behindLeft.dx, closeTo(-1, 1e-9));
    expect(p.screenDirection(target, portraitHoldQuat(0, 0)), isNull);
    // Review F30: straight behind still gets an arrow (turn right).
    expect(
      p.screenDirection(logDirection(180, 0), portraitHoldQuat(0, 0)),
      const Offset(1, 0),
    );
  });

  test('any pose: the edge arrow and the dot point the same way', () {
    forSeeds(2000, (random) {
      final view = PreviewProjector(
        k: _k,
        viewSize: _phone,
        sensorOrientationDeg: random.pick([90, 270]),
      );
      final pose = portraitHoldQuat(
        random.between(-180, 180),
        random.between(-90, 90),
        rollDeg: random.between(-180, 180),
      );
      final direction = logDirection(
        random.between(-180, 180),
        random.between(-90, 90),
      );
      final arrow = view.screenDirection(direction, pose)!;
      expect(arrow.distance, closeTo(1, 1e-9));
      final dot = view.project(direction, pose);
      final ahead = angleBetweenDeg(forwardOf(pose), direction) < 90 - 1e-4;
      if (ahead) expect(dot, isNotNull);
      if (dot == null) return;
      final fromCentre = dot - _phone.center(Offset.zero);
      expect(
        (fromCentre / fromCentre.distance - arrow).distance,
        closeTo(0, 1e-6),
      );
    });
  });
}

/// World direction (pose `portraitHoldQuat(0, 0)`) of portrait image pixel
/// (`x`, `y`): portrait x = height − v, portrait y = u.
List<double> _directionAtPortrait(double x, double y) {
  final u = y;
  final v = _k.height - x;
  final cx = (u - _k.cx) / _k.fx;
  final cy = -(v - _k.cy) / _k.fy;
  // Camera (cx, cy, −1) to world for the portrait hold: camera +x = world
  // down, camera +y = world right, camera −z = world −z.
  return normalizeVec([cy, -cx, -1])!;
}

Matcher _near(Offset o) =>
    predicate<Offset>((v) => (v - o).distance < 1e-6, 'offset near $o');
