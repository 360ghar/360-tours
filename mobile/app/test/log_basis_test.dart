import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_blending.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_blending_k.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_geometry.dart';

/// Convention anchors for `basisFromLogQuat`: hand-checked values only. The
/// synthetic renderer shares the log → stitcher rule, so it cannot catch a
/// sign error there; these cases can.
void main() {
  void expectVec(Vec3 v, double x, double y, double z) {
    expect(v.x, closeTo(x, 1e-9), reason: 'x of $v');
    expect(v.y, closeTo(y, 1e-9), reason: 'y of $v');
    expect(v.z, closeTo(z, 1e-9), reason: 'z of $v');
  }

  double lonDeg(Vec3 d) => atan2(d.x, d.y) * 180 / pi;
  double latDeg(Vec3 d) => asin(d.normalized().z) * 180 / pi;

  test('identity looks north with right east and up up', () {
    final b = basisFromLogQuat(Quat.identity);
    expectVec(b.forward, 0, 1, 0);
    expectVec(b.right, 1, 0, 0);
    expectVec(b.up, 0, 0, 1);
  });

  test('a −90° turn about log +y looks east (longitude +90°)', () {
    final b = basisFromLogQuat(Quat.axisAngle(const [0, 1, 0], -90));
    expectVec(b.forward, 1, 0, 0);
    expect(lonDeg(b.forward), closeTo(90, 1e-9));
    // Equirect column of longitude +90 on a 360-wide canvas.
    final (x, y) = worldToEquirect(b.forward, 360, 180);
    expect(x, closeTo(270, 1e-6));
    expect(y, closeTo(90, 1e-6));
  });

  test('+30° about log +x looks up 30° (latitude +30°)', () {
    final b = basisFromLogQuat(Quat.axisAngle(const [1, 0, 0], 30));
    expect(latDeg(b.forward), closeTo(30, 1e-9));
    expect(lonDeg(b.forward), closeTo(0, 1e-9));
  });

  test('right × up = −forward (same handedness as cameraBasis)', () {
    final b = basisFromLogQuat(portraitHoldQuat(37, 12, rollDeg: 8));
    final c = b.right.cross(b.up);
    expectVec(c, -b.forward.x, -b.forward.y, -b.forward.z);
  });

  test('portrait hold: forward at the app yaw and pitch, sensor +y east', () {
    final b = basisFromLogQuat(portraitHoldQuat(40, 10));
    expect(lonDeg(b.forward), closeTo(40, 1e-9));
    expect(latDeg(b.forward), closeTo(10, 1e-9));
    // Upright portrait hold at yaw 0: camera +y (sensor top) is the
    // screen's right side = east; camera +x (sensor right) is screen down.
    final level = basisFromLogQuat(portraitHoldQuat(0, 0));
    expectVec(level.up, 1, 0, 0);
    expectVec(level.right, 0, 0, -1);
  });

  test('asymmetric marker at the sensor top lands east of the frame '
      'centre', () {
    // Landscape sensor grid 64×48, marker in rows 6…10 near the top, in the
    // middle columns. Held in portrait at yaw 0, pitch 0.
    const k = CameraIntrinsics(
      fx: 50,
      fy: 50,
      cx: 31.5,
      cy: 23.5,
      width: 64,
      height: 48,
    );
    final rgb = Uint8List(64 * 48 * 3)..fillRange(0, 64 * 48 * 3, 40);
    for (var y = 6; y <= 10; y++) {
      for (var x = 28; x <= 35; x++) {
        final o = (y * 64 + x) * 3;
        rgb[o] = 250;
        rgb[o + 1] = 250;
        rgb[o + 2] = 250;
      }
    }
    final frame = BlendFrameK(
      rgb: rgb,
      width: 64,
      height: 48,
      k: k,
      basis: basisFromLogQuat(portraitHoldQuat(0, 0)),
    );
    const w = 720, h = 360;
    final acc = BlendAccumulator(w, h);
    final t = equirectTrigTables(w, h);
    accumulateFrameK(
      acc,
      frame,
      sinLon: t.sinLon,
      cosLon: t.cosLon,
      sinLat: t.sinLat,
      cosLat: t.cosLat,
    );
    final out = finalizeBlendRgb(acc);
    var n = 0;
    var sumLon = 0.0, sumLat = 0.0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (out[(y * w + x) * 3] < 200) continue;
        n++;
        sumLon += x / w * 360 - 180;
        sumLat += 90 - y / h * 180;
      }
    }
    expect(n, greaterThan(10));
    // v = (23.5 − 8) / 50 = 0.31 → atan ≈ 17° east of the centre.
    expect(sumLon / n, inInclusiveRange(12, 22));
    expect((sumLat / n).abs(), lessThan(4));
  });
}
