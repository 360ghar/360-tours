import 'dart:math' as math;

import 'capture_log.dart';

/// Pinhole intrinsics (K) in pixels of one image grid.
///
/// Guided capture reads K from `startSession` and from each frame. K always
/// refers to the sensor-native (landscape) grid of the stored frame, not to
/// the portrait screen.
class CameraIntrinsics {
  const CameraIntrinsics({
    required this.fx,
    required this.fy,
    required this.cx,
    required this.cy,
    required this.width,
    required this.height,
    this.sensorOrientationDeg,
  });

  /// K of a capture log frame (its `intrinsics` and `resolution`).
  factory CameraIntrinsics.ofLogFrame(CaptureLogFrame f) => CameraIntrinsics(
    fx: f.intrinsics.fx,
    fy: f.intrinsics.fy,
    cx: f.intrinsics.cx,
    cy: f.intrinsics.cy,
    width: f.width,
    height: f.height,
  );

  final double fx;
  final double fy;
  final double cx;
  final double cy;
  final int width;
  final int height;

  /// Android sensor rotation for the live preview. Outside the v1 log.
  final int? sensorOrientationDeg;

  /// The longer image side in pixels.
  int get longSide => math.max(width, height);

  /// The shorter image side in pixels.
  int get shortSide => math.min(width, height);

  /// Focal length along the longer image side.
  double get focalLong => width >= height ? fx : fy;

  /// Focal length along the shorter image side.
  double get focalShort => width >= height ? fy : fx;

  /// Field of view across the longer side, degrees.
  double get longFovDeg => _fovDeg(longSide, focalLong);

  /// Field of view across the shorter side, degrees.
  double get shortFovDeg => _fovDeg(shortSide, focalShort);

  /// The same camera for an image of [width] × [height] pixels (a uniform
  /// resize of the same grid, for example a preview JPEG).
  CameraIntrinsics scaledTo(int width, int height) {
    final sx = width / this.width;
    final sy = height / this.height;
    return CameraIntrinsics(
      fx: fx * sx,
      fy: fy * sy,
      cx: cx * sx,
      cy: cy * sy,
      sensorOrientationDeg: sensorOrientationDeg,
      width: width,
      height: height,
    );
  }

  Map<String, Object?> toJson() => {
    'fx': fx,
    'fy': fy,
    'cx': cx,
    'cy': cy,
    'width': width,
    'height': height,
  };

  /// Throws [FormatException] when a field is missing or has the wrong type.
  factory CameraIntrinsics.fromJson(Map<String, dynamic> j) {
    double d(String key) {
      final v = j[key];
      if (v is! num) throw FormatException('intrinsics.$key is not a number');
      return v.toDouble();
    }

    int i(String key) {
      final v = j[key];
      if (v is! int) throw FormatException('intrinsics.$key is not an int');
      return v;
    }

    return CameraIntrinsics(
      fx: d('fx'),
      fy: d('fy'),
      cx: d('cx'),
      cy: d('cy'),
      width: i('width'),
      height: i('height'),
    );
  }

  @override
  String toString() =>
      'CameraIntrinsics(fx: $fx, fy: $fy, cx: $cx, cy: $cy, '
      '${width}x$height)';
}

double _fovDeg(int size, double f) =>
    2 * math.atan(size / 2 / f) * 180 / math.pi;

/// Long side of a preview JPEG for [k], in pixels: the size that gives the
/// pixel density of an equirect [equirectWidth] pixels wide
/// (`ceil(equirectWidth / 2π · longSide / focalLong)`), clamped to
/// [min]…[max]. Examples: 4032×3024 with f 2843.5 gives 925, so 960; the
/// ultra-wide with f 1575 gives 1669.
int previewLongSideFor(
  CameraIntrinsics k, {
  int equirectWidth = 4096,
  int min = 960,
  int max = 2048,
}) {
  final pxPerRad = equirectWidth / (2 * math.pi);
  final side = (pxPerRad * k.longSide / k.focalLong).ceil();
  return side.clamp(min, max);
}
