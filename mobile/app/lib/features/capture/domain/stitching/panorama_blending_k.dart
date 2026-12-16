import 'dart:math';
import 'dart:typed_data';

import '../camera_intrinsics.dart';
import '../capture_targets.dart';
import 'panorama_blending.dart';
import 'panorama_geometry.dart';

/// One decoded frame for the per-frame-intrinsics blend (the guided
/// preview stitch).
///
/// [rgb] is interleaved RGB, row-major, [width] × [height], in the
/// sensor-native grid. [k] must describe this grid (use
/// [CameraIntrinsics.scaledTo] for a resized image). [basis] comes from
/// [basisFromLogQuat].
class BlendFrameK {
  const BlendFrameK({
    required this.rgb,
    required this.width,
    required this.height,
    required this.k,
    required this.basis,
    this.gain = 1,
    this.lowQuality = false,
  });

  final Uint8List rgb;
  final int width;
  final int height;
  final CameraIntrinsics k;
  final CameraBasis basis;
  final double gain;
  final bool lowQuality;
}

/// A symmetric profile that contains every pixel of [k]'s image.
///
/// Each half-angle uses the larger side of the principal point (`cx` or
/// `width − cx`, `cy` or `height − cy`), so an off-centre principal point
/// never cuts the frame. The axes are the sensor grid: [CameraProfile.hFovDeg]
/// is along image x (the basis right axis), [CameraProfile.vFovDeg] along
/// image y (the basis up axis). This is not the portrait hold profile of
/// [CameraProfile.fromIntrinsics].
CameraProfile conservativeProfileOf(CameraIntrinsics k) {
  final halfW = max(k.cx, k.width - k.cx);
  final halfH = max(k.cy, k.height - k.cy);
  return CameraProfile(
    hFovDeg: 2 * atan(halfW / k.fx) * 180 / pi,
    vFovDeg: 2 * atan(halfH / k.fy) * 180 / pi,
    name: 'conservative-k',
  );
}

/// Equirect rows `[start, end)` that a frame can paint, from the
/// roll-aware [frameLatitudeBand] of [conservativeProfileOf].
(int start, int end, double latMinDeg, double latMaxDeg) frameRowRange(
  CameraBasis basis,
  CameraIntrinsics k,
  int height,
) {
  final (latMinDeg, latMaxDeg) = frameLatitudeBand(
    basis,
    conservativeProfileOf(k),
  );
  final latMin = latMinDeg * pi / 180;
  final latMax = latMaxDeg * pi / 180;
  final start = max(0, ((pi / 2 - latMax) / pi * height).floor());
  final end = min(height, ((pi / 2 - latMin) / pi * height).ceil());
  return (start, end, latMinDeg, latMaxDeg);
}

/// Equirect column runs `[start, end)` (each inside `0…width`) that a frame
/// can paint. All columns when the latitude band reaches a pole.
///
/// Otherwise the frame does not contain a pole, so its longitude range is
/// set by its border. Each border edge is a great-circle arc of less than
/// 180°, so its longitude is monotonic and the extremes are at the corners;
/// the border is sampled densely anyway, and the window grows by 1° and
/// two columns.
List<(int, int)> frameColumnRuns(
  CameraBasis basis,
  CameraIntrinsics k,
  int width, {
  required double latMinDeg,
  required double latMaxDeg,
}) {
  final all = [(0, width)];
  if (latMaxDeg >= 90 || latMinDeg <= -90) return all;
  final fwd = basis.forward, right = basis.right, up = basis.up;
  final centreLon = atan2(fwd.x, fwd.y);
  var lo = 0.0, hi = 0.0;
  void sample(double px, double py) {
    final u = (px - k.cx) / k.fx;
    final v = (k.cy - py) / k.fy;
    final dx = fwd.x + u * right.x + v * up.x;
    final dy = fwd.y + u * right.y + v * up.y;
    var d = atan2(dx, dy) - centreLon;
    if (d > pi) d -= 2 * pi;
    if (d < -pi) d += 2 * pi;
    if (d < lo) lo = d;
    if (d > hi) hi = d;
  }

  const n = 16;
  final maxX = k.width - 1.0, maxY = k.height - 1.0;
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    sample(t * maxX, 0);
    sample(t * maxX, maxY);
    sample(0, t * maxY);
    sample(maxX, t * maxY);
  }
  // Near ±180° the wrap is ambiguous: paint every column.
  if (hi - lo > 300 * pi / 180 || hi > 170 * pi / 180 || lo < -170 * pi / 180) {
    return all;
  }
  const margin = pi / 180;
  final start = ((centreLon + lo - margin + pi) / (2 * pi) * width).floor() - 2;
  final end = ((centreLon + hi + margin + pi) / (2 * pi) * width).ceil() + 2;
  if (end - start >= width) return all;
  final s = start % width;
  final e = s + (end - start);
  if (e <= width) return [(s, e)];
  return [(s, width), (0, e - width)];
}

/// Per-column longitude and per-row latitude trig tables of a
/// [width] × [height] equirect (pixel x ↔ longitude `x / width · 2π − π`,
/// row y ↔ latitude `π/2 − y / height · π`, as [equirectToWorld]).
({
  Float64List sinLon,
  Float64List cosLon,
  Float64List sinLat,
  Float64List cosLat,
})
equirectTrigTables(int width, int height) {
  final sinLon = Float64List(width), cosLon = Float64List(width);
  for (var x = 0; x < width; x++) {
    final lon = (x / width) * 2 * pi - pi;
    sinLon[x] = sin(lon);
    cosLon[x] = cos(lon);
  }
  final sinLat = Float64List(height), cosLat = Float64List(height);
  for (var y = 0; y < height; y++) {
    final lat = pi / 2 - (y / height) * pi;
    sinLat[y] = sin(lat);
    cosLat[y] = cos(lat);
  }
  return (sinLon: sinLon, cosLon: cosLon, sinLat: sinLat, cosLat: cosLat);
}

/// Adds one frame to [acc] with the frame's own intrinsics.
///
/// For each equirect pixel in the frame's row range and column runs: the
/// tangent coordinates `u = d·right / d·fwd`, `v = d·up / d·fwd` give the
/// source pixel `px = cx + fx·u`, `py = cy − fy·v` (pixel-index
/// convention of capture log K). Pixels outside `[0, w−1] × [0, h−1]` are
/// skipped. The weight is [frameWeight] at `sx, sy` (the source pixel
/// normalised to −1…1 over the image) times `d·fwd`, the same falloff as
/// [accumulateFrame]. The bilinear sample is inlined (no record per pixel).
void accumulateFrameK(
  BlendAccumulator acc,
  BlendFrameK f, {
  required List<double> sinLon,
  required List<double> cosLon,
  required List<double> sinLat,
  required List<double> cosLat,
}) {
  final w = acc.width;
  final k = f.k;
  final (yStart, yEnd, latMinDeg, latMaxDeg) = frameRowRange(
    f.basis,
    k,
    acc.height,
  );
  if (yStart >= yEnd) return;
  final runs = frameColumnRuns(
    f.basis,
    k,
    w,
    latMinDeg: latMinDeg,
    latMaxDeg: latMaxDeg,
  );

  final rx = f.basis.right.x, ry = f.basis.right.y, rz = f.basis.right.z;
  final ux = f.basis.up.x, uy = f.basis.up.y, uz = f.basis.up.z;
  final fx0 = f.basis.forward.x,
      fy0 = f.basis.forward.y,
      fz0 = f.basis.forward.z;
  final kfx = k.fx, kfy = k.fy, kcx = k.cx, kcy = k.cy;
  final fw = f.width, fh = f.height;
  final maxX = fw - 1.0, maxY = fh - 1.0;
  final sxScale = 2 / maxX, syScale = 2 / maxY;
  final rgb = f.rgb;
  final gain = f.gain;
  final lowQuality = f.lowQuality;
  final sumR = acc.sumR, sumG = acc.sumG, sumB = acc.sumB, sumW = acc.sumW;

  for (var y = yStart; y < yEnd; y++) {
    final cosLatY = cosLat[y];
    final dz = sinLat[y];
    final rowBase = y * w;
    for (final (xStart, xEnd) in runs) {
      for (var x = xStart; x < xEnd; x++) {
        final dx = sinLon[x] * cosLatY;
        final dy = cosLon[x] * cosLatY;
        final fd = dx * fx0 + dy * fy0 + dz * fz0;
        if (fd <= 0.05) continue; // behind or grazing the camera
        final inv = 1 / fd;
        final px = kcx + kfx * (dx * rx + dy * ry + dz * rz) * inv;
        final py = kcy - kfy * (dx * ux + dy * uy + dz * uz) * inv;
        if (px < 0 || py < 0 || px > maxX || py > maxY) continue;
        final weight =
            frameWeight(
              px * sxScale - 1,
              py * syScale - 1,
              lowQuality: lowQuality,
            ) *
            fd;
        if (weight <= 0.001) continue;

        final x0 = px.floor(), y0 = py.floor();
        final x1 = x0 < fw - 1 ? x0 + 1 : x0;
        final y1 = y0 < fh - 1 ? y0 + 1 : y0;
        final tx = px - x0, ty = py - y0;
        final i00 = (y0 * fw + x0) * 3, i10 = (y0 * fw + x1) * 3;
        final i01 = (y1 * fw + x0) * 3, i11 = (y1 * fw + x1) * 3;
        final w00 = (1 - tx) * (1 - ty), w10 = tx * (1 - ty);
        final w01 = (1 - tx) * ty, w11 = tx * ty;
        final r =
            rgb[i00] * w00 + rgb[i10] * w10 + rgb[i01] * w01 + rgb[i11] * w11;
        final g =
            rgb[i00 + 1] * w00 +
            rgb[i10 + 1] * w10 +
            rgb[i01 + 1] * w01 +
            rgb[i11 + 1] * w11;
        final b =
            rgb[i00 + 2] * w00 +
            rgb[i10 + 2] * w10 +
            rgb[i01 + 2] * w01 +
            rgb[i11 + 2] * w11;
        final i = rowBase + x;
        sumR[i] += min(255.0, r * gain) * weight;
        sumG[i] += min(255.0, g * gain) * weight;
        sumB[i] += min(255.0, b * gain) * weight;
        sumW[i] += weight;
      }
    }
  }
}

/// [acc] as interleaved RGB bytes. Uncovered pixels stay black (no
/// invented pixels), the same rule as [finalizeBlend], without one
/// `setPixelRgb` call per pixel.
Uint8List finalizeBlendRgb(BlendAccumulator acc) {
  final n = acc.width * acc.height;
  final out = Uint8List(n * 3);
  final sumR = acc.sumR, sumG = acc.sumG, sumB = acc.sumB, sumW = acc.sumW;
  for (var i = 0; i < n; i++) {
    final wSum = sumW[i];
    if (wSum <= 0) continue;
    final o = i * 3;
    out[o] = (sumR[i] / wSum).round().clamp(0, 255);
    out[o + 1] = (sumG[i] / wSum).round().clamp(0, 255);
    out[o + 2] = (sumB[i] / wSum).round().clamp(0, 255);
  }
  return out;
}
