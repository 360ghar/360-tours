import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/overlap_residual.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_blending_k.dart';
import 'package:tours360/features/capture/domain/stitching/panorama_geometry.dart';

/// Synthetic guided captures for the preview stitch tests: a seeded
/// procedural room as an equirect, and a pinhole renderer that uses K and
/// a log quaternion (camera-to-world, log convention).
///
/// The equirect uses the stitcher world: column x is longitude
/// `x / width · 2π − π`, row y is latitude `π/2 − y / height · π`, world
/// x east, y north, z up. The renderer maps a log direction to it with
/// `(x, y, z) → (x, −z, y)` on its own (it does not call
/// `basisFromLogQuat`); `log_basis_test` checks that rule by hand.
class SyntheticScene {
  SyntheticScene._(this.rgb, this.width, this.height);

  final Uint8List rgb;
  final int width;
  final int height;

  /// A room-like texture with sharp-edged shapes from about 1° to 25°
  /// (furniture, frames, windows) on a smooth wall, floor and ceiling
  /// gradient. Shapes are spherical caps, so the texture has no seam at
  /// ±180° and no stretch at the poles.
  factory SyntheticScene.procedural({int width = 1024, int seed = 7}) {
    final height = width ~/ 2;
    final rng = math.Random(seed);
    final caps = <_Cap>[
      for (var i = 0; i < 40; i++) _Cap.random(rng, 8, 25),
      for (var i = 0; i < 140; i++) _Cap.random(rng, 2.5, 7),
      for (var i = 0; i < 320; i++) _Cap.random(rng, 1, 2.5),
    ];
    final rgb = Uint8List(width * height * 3);
    for (var y = 0; y < height; y++) {
      final lat = math.pi / 2 - y / height * math.pi;
      final latDeg = lat * 180 / math.pi;
      final rowCaps = [
        for (final c in caps)
          if ((latDeg - c.latDeg).abs() <= c.radiusDeg + 0.5) c,
      ];
      final cosLat = math.cos(lat), sinLat = math.sin(lat);
      for (var x = 0; x < width; x++) {
        final lon = x / width * 2 * math.pi - math.pi;
        final dx = math.sin(lon) * cosLat;
        final dy = math.cos(lon) * cosLat;
        final dz = sinLat;
        // Wall, floor and ceiling: a smooth gradient.
        var r = 150 + 50 * dz + 12 * math.sin(3 * lon);
        var g = 140 + 45 * dz + 10 * math.cos(2 * lon);
        var b = 125 + 60 * dz;
        for (final c in rowCaps) {
          if (dx * c.x + dy * c.y + dz * c.z >= c.cosRadius) {
            r = c.r;
            g = c.g;
            b = c.b;
          }
        }
        final o = (y * width + x) * 3;
        rgb[o] = r.round().clamp(0, 255);
        rgb[o + 1] = g.round().clamp(0, 255);
        rgb[o + 2] = b.round().clamp(0, 255);
      }
    }
    return SyntheticScene._(rgb, width, height);
  }

  /// Pinhole render of the scene for camera-to-world log pose [q] and [k]
  /// (pixel-index convention: pixel `(px, py)` looks along
  /// `((px − cx)/fx, (cy − py)/fy, −1)` in camera axes).
  Uint8List render(CameraIntrinsics k, Quat q) {
    final m = q.toMatrix();
    final out = Uint8List(k.width * k.height * 3);
    for (var py = 0; py < k.height; py++) {
      final cy = (k.cy - py) / k.fy;
      for (var px = 0; px < k.width; px++) {
        final cx = (px - k.cx) / k.fx;
        // Log world direction R · (cx, cy, −1).
        final lx = m[0] * cx + m[1] * cy - m[2];
        final ly = m[3] * cx + m[4] * cy - m[5];
        final lz = m[6] * cx + m[7] * cy - m[8];
        // Stitcher world (x, −z, y).
        final sx = lx, sy = -lz, sz = ly;
        final lon = math.atan2(sx, sy);
        final lat = math.atan2(sz, math.sqrt(sx * sx + sy * sy));
        final ex = (lon + math.pi) / (2 * math.pi) * width;
        final ey = (math.pi / 2 - lat) / math.pi * height;
        _sample(ex, ey, out, (py * k.width + px) * 3);
      }
    }
    return out;
  }

  void _sample(double ex, double ey, Uint8List out, int o) {
    final y = ey.clamp(0.0, height - 1.0);
    final x0 = ex.floor();
    final y0 = y.floor();
    final tx = ex - x0, ty = y - y0;
    final xa = x0 % width, xb = (x0 + 1) % width;
    final yb = math.min(y0 + 1, height - 1);
    for (var c = 0; c < 3; c++) {
      final top =
          rgb[(y0 * width + xa) * 3 + c] * (1 - tx) +
          rgb[(y0 * width + xb) * 3 + c] * tx;
      final bottom =
          rgb[(yb * width + xa) * 3 + c] * (1 - tx) +
          rgb[(yb * width + xb) * 3 + c] * tx;
      out[o + c] = (top * (1 - ty) + bottom * ty).round().clamp(0, 255);
    }
  }
}

class _Cap {
  _Cap(this.x, this.y, this.z, this.radiusDeg, this.r, this.g, this.b)
    : cosRadius = math.cos(radiusDeg * math.pi / 180),
      latDeg = math.asin(z) * 180 / math.pi;

  factory _Cap.random(math.Random rng, double minDeg, double maxDeg) {
    // Uniform direction on the sphere.
    final z = rng.nextDouble() * 2 - 1;
    final lon = rng.nextDouble() * 2 * math.pi;
    final s = math.sqrt(1 - z * z);
    double channel() => 30 + rng.nextDouble() * 200;
    return _Cap(
      s * math.sin(lon),
      s * math.cos(lon),
      z,
      minDeg + rng.nextDouble() * (maxDeg - minDeg),
      channel(),
      channel(),
      channel(),
    );
  }

  final double x, y, z;
  final double radiusDeg;
  final double cosRadius;
  final double latDeg;
  final double r, g, b;
}

/// One rendered frame: the scene seen from [truePose], logged as
/// [loggedPose] (the pose error is `loggedPose` against `truePose`).
class SyntheticFrame {
  const SyntheticFrame({
    required this.target,
    required this.truePose,
    required this.loggedPose,
    required this.k,
    required this.rgb,
  });

  final GuidedTarget target;
  final Quat truePose;
  final Quat loggedPose;
  final CameraIntrinsics k;
  final Uint8List rgb;

  BlendFrameK toBlendFrame() => BlendFrameK(
    rgb: rgb,
    width: k.width,
    height: k.height,
    k: k,
    basis: basisFromLogQuat(loggedPose),
  );

  ResidualFrame toResidualFrame() =>
      ResidualFrame(targetIndex: target.index, frame: toBlendFrame());
}

/// Renders one frame per target of [plan] (a portrait hold at the target,
/// [portraitHoldQuat]) with [k]. [logged] gives the logged pose of each
/// frame (default: the true pose). [skip] leaves targets out.
List<SyntheticFrame> syntheticCapture(
  SyntheticScene scene,
  GuidedPlan plan,
  CameraIntrinsics k, {
  Quat Function(GuidedTarget target, Quat truePose)? logged,
  Set<int> skip = const {},
}) => [
  for (final t in plan.targets)
    if (!skip.contains(t.index))
      () {
        final truth = portraitHoldQuat(t.yawDeg, t.pitchDeg);
        return SyntheticFrame(
          target: t,
          truePose: truth,
          loggedPose: logged == null ? truth : logged(t, truth),
          k: k,
          rgb: scene.render(k, truth),
        );
      }(),
];

/// [q] turned by [angleDeg] about a random axis in camera axes (handheld
/// error and re-anchor residual).
Quat randomAxisError(Quat q, double angleDeg, math.Random rng) {
  final z = rng.nextDouble() * 2 - 1;
  final lon = rng.nextDouble() * 2 * math.pi;
  final s = math.sqrt(1 - z * z);
  return (q *
          Quat.axisAngle([s * math.cos(lon), s * math.sin(lon), z], angleDeg))
      .normalized;
}

/// [q] turned by [angleDeg] about a random axis at a right angle to the
/// optical axis: the camera aims [angleDeg] away from where the log says.
Quat aimError(Quat q, double angleDeg, math.Random rng) {
  final a = rng.nextDouble() * 2 * math.pi;
  return (q * Quat.axisAngle([math.cos(a), math.sin(a), 0], angleDeg))
      .normalized;
}
