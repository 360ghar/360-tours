import 'dart:math';
import 'dart:typed_data';

import '../guided_plan.dart';
import 'panorama_blending.dart';
import 'panorama_blending_k.dart';
import 'panorama_geometry.dart';

/// Largest per-frame overlap residual (mean |Δ luma|, 0…255) that is not
/// flagged.
///
/// Calibrated by `test/overlap_residual_test.dart` on a synthetic room: it
/// sits just above the largest frame residual when every frame has a
/// seeded 1–2° pose error (17.93; seeds 1–8, Precise and Quick), so normal
/// handheld error is not flagged. A single 4° frame is not always caught
/// (10.9–16.1 on horizon frames), and the residual grows with scene
/// contrast, so a high-contrast room can flag a good frame. Show
/// [WeakReason.residual] as advice to re-shoot. See the ExecPlan
/// (`ws1-m1-1-capture-ux.md`, Artifacts) and TD-024 in the tech-debt
/// tracker.
const double kResidualThreshold = 18;

/// A target is weak for `coverage` when the uncovered solid angle nearest to
/// it is at least this fraction of the sphere.
const double kHoleTargetFraction = 0.002;

/// Why a target needs a re-shoot. When more than one applies, the first in
/// this order wins.
enum WeakReason {
  /// The frame disagrees with its neighbours (pose error or motion).
  residual,

  /// The frame overlaps no other frame enough to be checked.
  isolated,

  /// A hole in the panorama is nearest to this target.
  coverage,
}

/// The overlap check result of one frame.
class FrameResidual {
  const FrameResidual({
    required this.targetIndex,
    required this.meanAbsDiff,
    required this.overlapPx,
    required this.pairCount,
    this.weak,
  });

  final int targetIndex;

  /// Overlap-weighted mean of the pair residuals, 0…255 (0 when isolated).
  final double meanAbsDiff;

  /// Residual-grid pixels shared with checked neighbours.
  final int overlapPx;

  /// Neighbours with at least `minOverlapPx` shared pixels.
  final int pairCount;
  final WeakReason? weak;
}

/// The overlap and coverage check of a preview stitch.
class ResidualReport {
  const ResidualReport({
    required this.frames,
    required this.coverageFraction,
    required this.coverageMask,
    required this.maskWidth,
    required this.maskHeight,
    required this.weakTargets,
    required this.weakReasons,
  });

  /// One entry per input frame, in input order.
  final List<FrameResidual> frames;

  /// Covered solid angle / 4π (cos-latitude weighted), 0…1.
  final double coverageFraction;

  /// 1 = covered, 0 = hole; row-major equirect of [maskWidth] ×
  /// [maskHeight] (row 0 is the top, column 0 is longitude −180°).
  final Uint8List coverageMask;
  final int maskWidth;
  final int maskHeight;

  /// Target indices to re-shoot, ascending. A target with no frame can be
  /// in this list (reason `coverage`).
  final List<int> weakTargets;

  /// The reason for each entry of [weakTargets].
  final Map<int, WeakReason> weakReasons;
}

/// One frame for [checkOverlaps].
class ResidualFrame {
  const ResidualFrame({required this.targetIndex, required this.frame});

  final int targetIndex;
  final BlendFrameK frame;
}

/// A frame's luma on the residual grid.
class _Rendered {
  _Rendered(this.luma, this.valid, this.rowStart, this.rowEnd);

  /// Residual-grid luma, −1 outside the valid area.
  final Float32List luma;

  /// Grid indices with valid luma, ascending.
  final Int32List valid;
  final int rowStart;
  final int rowEnd;
}

/// Checks how well the frames agree where they overlap, and where the
/// sphere has holes.
///
/// Each frame's luma is box-filtered to about twice the grid density, then
/// sampled onto a [residualWidth] × [residualWidth]/2 equirect. A grid
/// pixel is valid for a frame where [frameWeight] > 0.05 (the stable part
/// of the frame), and covered where [frameWeight] · fd > 0.001 (fd: the
/// cosine between the pixel ray and the frame axis; the blend weight of
/// `accumulateFrameK`, so the pixels the blend paints). For each pair
/// with at least [minOverlapPx] valid shared pixels, frame j is scaled so
/// that its overlap mean equals frame i's, and the pair residual is the
/// mean |Δ| (0…255). A frame's residual is the
/// overlap-weighted mean of its pairs; above [threshold] it is weak
/// (`residual`). A frame with no such pair is `isolated`. Each hole pixel
/// adds its solid angle to the nearest target in [targets] (app yaw, the
/// same world as the frame bases); a target with at least
/// [kHoleTargetFraction] of the sphere is weak (`coverage`).
ResidualReport checkOverlaps({
  required List<ResidualFrame> frames,
  required List<GuidedTarget> targets,
  int residualWidth = 512,
  double threshold = kResidualThreshold,
  int minOverlapPx = 150,
}) {
  final gw = residualWidth, gh = residualWidth ~/ 2;
  final trig = equirectTrigTables(gw, gh);
  final covered = Uint8List(gw * gh);
  final rendered = [
    for (final f in frames) _render(f.frame, gw, gh, trig, covered),
  ];

  final n = frames.length;
  final weighted = List<double>.filled(n, 0);
  final overlap = List<int>.filled(n, 0);
  final pairs = List<int>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final a = rendered[i], b = rendered[j];
      if (a.rowEnd <= b.rowStart || b.rowEnd <= a.rowStart) continue;
      final r = _pairResidual(a, b, minOverlapPx);
      if (r == null) continue;
      final (count, residual) = r;
      weighted[i] += count * residual;
      weighted[j] += count * residual;
      overlap[i] += count;
      overlap[j] += count;
      pairs[i]++;
      pairs[j]++;
    }
  }

  final reasons = <int, WeakReason>{};
  void flag(int target, WeakReason reason) {
    final old = reasons[target];
    if (old == null || reason.index < old.index) reasons[target] = reason;
  }

  final frameReasons = List<WeakReason?>.filled(n, null);
  for (var i = 0; i < n; i++) {
    final mean = overlap[i] == 0 ? 0.0 : weighted[i] / overlap[i];
    if (pairs[i] == 0) {
      frameReasons[i] = WeakReason.isolated;
    } else if (mean > threshold) {
      frameReasons[i] = WeakReason.residual;
    }
    final reason = frameReasons[i];
    if (reason != null) flag(frames[i].targetIndex, reason);
  }

  final (fraction, holes) = _holes(covered, gw, gh, trig, targets);
  for (var t = 0; t < holes.length; t++) {
    if (holes[t] >= kHoleTargetFraction) {
      flag(targets[t].index, WeakReason.coverage);
    }
  }

  final weakTargets = reasons.keys.toList()..sort();
  return ResidualReport(
    frames: [
      for (var i = 0; i < n; i++)
        FrameResidual(
          targetIndex: frames[i].targetIndex,
          meanAbsDiff: overlap[i] == 0 ? 0 : weighted[i] / overlap[i],
          overlapPx: overlap[i],
          pairCount: pairs[i],
          weak: frameReasons[i] ?? reasons[frames[i].targetIndex],
        ),
    ],
    coverageFraction: fraction,
    coverageMask: covered,
    maskWidth: gw,
    maskHeight: gh,
    weakTargets: weakTargets,
    weakReasons: {for (final t in weakTargets) t: reasons[t]!},
  );
}

/// Renders [f]'s luma onto the grid and marks [covered].
_Rendered _render(
  BlendFrameK f,
  int gw,
  int gh,
  ({
    Float64List sinLon,
    Float64List cosLon,
    Float64List sinLat,
    Float64List cosLat,
  })
  trig,
  Uint8List covered,
) {
  final k = f.k;
  // Box filter to about 2 source pixels per grid pixel, so the sample does
  // not alias fine texture. Box centre of small pixel i is f·i + (f − 1)/2.
  final targetPxPerRad = gw / (2 * pi) * 2;
  final factor = max(1, ((k.fx + k.fy) / 2 / targetPxPerRad).floor());
  final sw = f.width ~/ factor, sh = f.height ~/ factor;
  final small = Float32List(sw * sh);
  final rgb = f.rgb;
  final norm = 1 / (factor * factor);
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < sw; x++) {
      var sum = 0.0;
      for (var dy = 0; dy < factor; dy++) {
        var o = ((y * factor + dy) * f.width + x * factor) * 3;
        for (var dx = 0; dx < factor; dx++) {
          sum += 0.299 * rgb[o] + 0.587 * rgb[o + 1] + 0.114 * rgb[o + 2];
          o += 3;
        }
      }
      small[y * sw + x] = sum * norm;
    }
  }
  final half = (factor - 1) / 2;

  final luma = Float32List(gw * gh)..fillRange(0, gw * gh, -1);
  final valid = <int>[];
  final (rowStart, rowEnd, latMinDeg, latMaxDeg) = frameRowRange(
    f.basis,
    k,
    gh,
  );
  final runs = frameColumnRuns(
    f.basis,
    k,
    gw,
    latMinDeg: latMinDeg,
    latMaxDeg: latMaxDeg,
  );
  final right = f.basis.right, up = f.basis.up, fwd = f.basis.forward;
  final maxX = f.width - 1.0, maxY = f.height - 1.0;
  for (var y = rowStart; y < rowEnd; y++) {
    final cosLatY = trig.cosLat[y];
    final dz = trig.sinLat[y];
    for (final (xStart, xEnd) in runs) {
      for (var x = xStart; x < xEnd; x++) {
        final dx = trig.sinLon[x] * cosLatY;
        final dy = trig.cosLon[x] * cosLatY;
        final fd = dx * fwd.x + dy * fwd.y + dz * fwd.z;
        if (fd <= 0.05) continue;
        final u = (dx * right.x + dy * right.y + dz * right.z) / fd;
        final v = (dx * up.x + dy * up.y + dz * up.z) / fd;
        final px = k.cx + k.fx * u;
        final py = k.cy - k.fy * v;
        if (px < 0 || py < 0 || px > maxX || py > maxY) continue;
        final weight = frameWeight(
          px / maxX * 2 - 1,
          py / maxY * 2 - 1,
          lowQuality: false,
        );
        final i = y * gw + x;
        // The stitch blends with frameWeight · fd (accumulateFrameK).
        if (weight * fd > 0.001) covered[i] = 1;
        if (weight <= 0.05) continue;
        final value = _bilinear(
          small,
          sw,
          sh,
          (px - half) / factor,
          (py - half) / factor,
        );
        luma[i] = value;
        valid.add(i);
      }
    }
  }
  valid.sort();
  return _Rendered(luma, Int32List.fromList(valid), rowStart, rowEnd);
}

double _bilinear(Float32List img, int w, int h, double x, double y) {
  final cx = x.clamp(0.0, w - 1.0), cy = y.clamp(0.0, h - 1.0);
  final x0 = cx.floor(), y0 = cy.floor();
  final x1 = x0 < w - 1 ? x0 + 1 : x0, y1 = y0 < h - 1 ? y0 + 1 : y0;
  final tx = cx - x0, ty = cy - y0;
  final top = img[y0 * w + x0] * (1 - tx) + img[y0 * w + x1] * tx;
  final bottom = img[y1 * w + x0] * (1 - tx) + img[y1 * w + x1] * tx;
  return top * (1 - ty) + bottom * ty;
}

/// `(shared pixels, mean |Δ|)` of a pair, or null below [minOverlapPx].
(int, double)? _pairResidual(_Rendered a, _Rendered b, int minOverlapPx) {
  final (p, q) = a.valid.length <= b.valid.length ? (a, b) : (b, a);
  var count = 0;
  var sumA = 0.0, sumB = 0.0;
  for (final i in p.valid) {
    final lq = q.luma[i];
    if (lq < 0) continue;
    count++;
    sumA += a.luma[i];
    sumB += b.luma[i];
  }
  if (count < minOverlapPx) return null;
  // Scale b so that its overlap mean equals a's (exposure differences are
  // not pose errors).
  final scale = sumB > 1e-6 ? sumA / sumB : 1.0;
  var sumAbs = 0.0;
  for (final i in p.valid) {
    final lq = q.luma[i];
    if (lq < 0) continue;
    sumAbs += (a.luma[i] - scale * b.luma[i]).abs();
  }
  return (count, sumAbs / count);
}

/// Covered fraction and, per target, the hole solid angle nearest to it
/// (fraction of the sphere).
(double, List<double>) _holes(
  Uint8List covered,
  int gw,
  int gh,
  ({
    Float64List sinLon,
    Float64List cosLon,
    Float64List sinLat,
    Float64List cosLat,
  })
  trig,
  List<GuidedTarget> targets,
) {
  final dirs = [
    for (final t in targets)
      () {
        final d = t.direction; // log world
        return Vec3(d[0], -d[2], d[1]);
      }(),
  ];
  final holes = List<double>.filled(targets.length, 0);
  var total = 0.0, coveredArea = 0.0;
  for (var y = 0; y < gh; y++) {
    // Row centre latitude, so the weights sum to the sphere.
    final lat = pi / 2 - (y + 0.5) / gh * pi;
    final area = cos(lat);
    for (var x = 0; x < gw; x++) {
      total += area;
      if (covered[y * gw + x] == 1) {
        coveredArea += area;
        continue;
      }
      if (dirs.isEmpty) continue;
      final dx = trig.sinLon[x] * trig.cosLat[y];
      final dy = trig.cosLon[x] * trig.cosLat[y];
      final dz = trig.sinLat[y];
      var best = 0;
      var bestDot = -2.0;
      for (var t = 0; t < dirs.length; t++) {
        final dot = dx * dirs[t].x + dy * dirs[t].y + dz * dirs[t].z;
        if (dot > bestDot) {
          bestDot = dot;
          best = t;
        }
      }
      holes[best] += area;
    }
  }
  return (
    total == 0 ? 0.0 : coveredArea / total,
    [for (final h in holes) total == 0 ? 0.0 : h / total],
  );
}
