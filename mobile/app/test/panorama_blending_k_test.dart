import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_blending.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_blending_k.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_geometry.dart';

import 'support/pose_replay.dart';
import 'support/synthetic_capture.dart';

Uint8List _pattern(int w, int h) {
  final rgb = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * 3;
      rgb[o] = (x * 7 + y * 3) % 256;
      rgb[o + 1] = (x * 2 + y * 11) % 256;
      rgb[o + 2] = ((x ~/ 4 + y ~/ 4) % 2) * 200 + 20;
    }
  }
  return rgb;
}

/// The same per-pixel rule as [accumulateFrameK], over every canvas pixel
/// (no row or column culling).
BlendAccumulator _bruteForce(BlendFrameK f, int w, int h) {
  final acc = BlendAccumulator(w, h);
  final k = f.k;
  final maxX = f.width - 1.0, maxY = f.height - 1.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final d = equirectToWorld(x.toDouble(), y.toDouble(), w, h);
      final fd = d.dot(f.basis.forward);
      if (fd <= 0.05) continue;
      final px = k.cx + k.fx * d.dot(f.basis.right) / fd;
      final py = k.cy - k.fy * d.dot(f.basis.up) / fd;
      if (px < 0 || py < 0 || px > maxX || py > maxY) continue;
      final weight =
          frameWeight(px / maxX * 2 - 1, py / maxY * 2 - 1, lowQuality: false) *
          fd;
      if (weight <= 0.001) continue;
      acc.sumW[y * w + x] += weight;
    }
  }
  return acc;
}

BlendAccumulator _culled(BlendFrameK f, int w, int h) {
  final acc = BlendAccumulator(w, h);
  final t = equirectTrigTables(w, h);
  accumulateFrameK(
    acc,
    f,
    sinLon: t.sinLon,
    cosLon: t.cosLon,
    sinLat: t.sinLat,
    cosLat: t.cosLat,
  );
  return acc;
}

void main() {
  group('conservativeProfileOf', () {
    test('a centred K gives the sensor-grid field of view', () {
      final p = conservativeProfileOf(kMainLensK);
      expect(p.hFovDeg, closeTo(2 * atan(2016.25 / 2843.5) * 180 / pi, 1e-9));
      expect(p.vFovDeg, closeTo(2 * atan(1512.25 / 2843.5) * 180 / pi, 1e-9));
      // Sensor grid: wider across x than y (not the portrait profile).
      expect(p.hFovDeg, greaterThan(p.vFovDeg));
    });

    test('an off-centre principal point uses the larger side', () {
      const k = CameraIntrinsics(
        fx: 100,
        fy: 100,
        cx: 10,
        cy: 70,
        width: 64,
        height: 80,
      );
      final p = conservativeProfileOf(k);
      expect(p.hFovDeg, closeTo(2 * atan(54 / 100) * 180 / pi, 1e-9));
      expect(p.vFovDeg, closeTo(2 * atan(70 / 100) * 180 / pi, 1e-9));
    });
  });

  group('culling keeps every painted pixel', () {
    const w = 256, h = 128;
    const kSmall = CameraIntrinsics(
      fx: 56.4,
      fy: 56.4,
      cx: 39.5,
      cy: 29.5,
      width: 80,
      height: 60,
    );
    const kOffCentre = CameraIntrinsics(
      fx: 50,
      fy: 50,
      cx: 18,
      cy: 44,
      width: 80,
      height: 60,
    );
    final kWide = kUltraWideK.scaledTo(80, 60);
    final cases = <String, (CameraIntrinsics, Quat)>{
      'across the ±180° seam': (kSmall, portraitHoldQuat(178, 0)),
      'pole ring up': (kSmall, portraitHoldQuat(40, 55)),
      'pole ring down': (kSmall, portraitHoldQuat(-100, -55)),
      'nadir': (kSmall, portraitHoldQuat(0, -90)),
      'rolled portrait': (kSmall, portraitHoldQuat(30, 20, rollDeg: 25)),
      'landscape hold': (kSmall, rotateYaw(Quat.identity, -60)),
      'off-centre K': (kOffCentre, portraitHoldQuat(-170, 15)),
      'ultra-wide at 45°': (kWide, portraitHoldQuat(120, 45)),
      'ultra-wide horizon': (kWide, portraitHoldQuat(-179, 0)),
    };
    for (final MapEntry(key: name, value: (k, q)) in cases.entries) {
      test(name, () {
        final f = BlendFrameK(
          rgb: _pattern(k.width, k.height),
          width: k.width,
          height: k.height,
          k: k,
          basis: basisFromLogQuat(q),
        );
        final brute = _bruteForce(f, w, h);
        final culled = _culled(f, w, h);
        var painted = 0;
        for (var i = 0; i < w * h; i++) {
          if (brute.sumW[i] > 0) painted++;
          expect(
            culled.sumW[i],
            closeTo(brute.sumW[i], 1e-4),
            reason: 'pixel ${i % w},${i ~/ w}',
          );
        }
        expect(painted, greaterThan(100));
      });
    }
  });

  test('matches the legacy blend for a K equal to a legacy profile', () {
    // Legacy rule: px = (u/tanH + 1)/2 · (w−1), so fx = (w−1)/2/tanH and
    // cx = (w−1)/2.
    const fw = 60, fh = 80;
    const profile = CameraProfile(hFovDeg: 50, vFovDeg: 62);
    final (tanH, tanV) = fovTangents(profile);
    final k = CameraIntrinsics(
      fx: (fw - 1) / 2 / tanH,
      fy: (fh - 1) / 2 / tanV,
      cx: (fw - 1) / 2,
      cy: (fh - 1) / 2,
      width: fw,
      height: fh,
    );
    final basis = cameraBasis(yawDeg: 25, pitchDeg: 30, rollDeg: 10);
    final rgb = _pattern(fw, fh);
    const w = 360, h = 180;
    final t = equirectTrigTables(w, h);
    final legacy = BlendAccumulator(w, h);
    accumulateFrame(
      legacy,
      BlendFrame(rgb: rgb, width: fw, height: fh, basis: basis, gain: 1.1),
      profile,
      sinLon: t.sinLon,
      cosLon: t.cosLon,
      sinLat: t.sinLat,
      cosLat: t.cosLat,
    );
    final withK = BlendAccumulator(w, h);
    accumulateFrameK(
      withK,
      BlendFrameK(
        rgb: rgb,
        width: fw,
        height: fh,
        k: k,
        basis: basis,
        gain: 1.1,
      ),
      sinLon: t.sinLon,
      cosLon: t.cosLon,
      sinLat: t.sinLat,
      cosLat: t.cosLat,
    );
    final a = finalizeBlend(legacy);
    final b = finalizeBlendRgb(withK);
    var painted = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        expect(withK.sumW[i], closeTo(legacy.sumW[i], 1e-5));
        if (legacy.sumW[i] <= 0) continue;
        painted++;
        final p = a.getPixel(x, y);
        // The legacy sample rounds each channel; the K path does not.
        expect(b[i * 3], closeTo(p.r, 1));
        expect(b[i * 3 + 1], closeTo(p.g, 1));
        expect(b[i * 3 + 2], closeTo(p.b, 1));
      }
    }
    expect(painted, greaterThan(1000));
  });

  test('finalizeBlendRgb equals finalizeBlend', () {
    final acc = BlendAccumulator(16, 8);
    final rng = Random(3);
    for (var i = 0; i < 16 * 8; i++) {
      if (i % 5 == 0) continue; // uncovered stays black
      final wSum = 0.2 + rng.nextDouble();
      acc.sumW[i] = wSum;
      acc.sumR[i] = rng.nextDouble() * 255 * wSum;
      acc.sumG[i] = rng.nextDouble() * 255 * wSum;
      acc.sumB[i] = rng.nextDouble() * 255 * wSum;
    }
    final a = finalizeBlend(acc);
    final b = finalizeBlendRgb(acc);
    final ref = a.getBytes(order: img.ChannelOrder.rgb);
    expect(b, ref);
  });

  test('a rendered frame blends back onto the scene it came from', () {
    final scene = SyntheticScene.procedural(width: 512, seed: 11);
    final k = kMainLensK.scaledTo(160, 120);
    final q = portraitHoldQuat(35, 15, rollDeg: 4);
    final f = BlendFrameK(
      rgb: scene.render(k, q),
      width: k.width,
      height: k.height,
      k: k,
      basis: basisFromLogQuat(q),
    );
    final acc = _culled(f, scene.width, scene.height);
    final out = finalizeBlendRgb(acc);
    var n = 0;
    var diff = 0.0;
    for (var i = 0; i < scene.width * scene.height; i++) {
      // Only the stable middle of the frame (high weight).
      if (acc.sumW[i] < 0.3) continue;
      n++;
      for (var c = 0; c < 3; c++) {
        diff += (out[i * 3 + c] - scene.rgb[i * 3 + c]).abs();
      }
    }
    expect(n, greaterThan(1000));
    // Two bilinear resamples blur sharp edges a little; a wrong
    // convention gives a mean error of tens of levels.
    expect(diff / (n * 3), lessThan(12));
  });
}
