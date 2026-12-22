import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'camera_intrinsics.dart';
import 'pose_conversion.dart';
import 'pose_math.dart';

/// Projects world directions onto the portrait camera preview (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Decision Log "dots").
///
/// [k] is the K that `startSession` returns, in the sensor-native
/// (landscape) grid. Only the ratio of K to its image size matters, so the
/// full-resolution K and a scaled preview K give the same result when the
/// aspect ratio is the same.
///
/// Rules: the camera looks along −z; sensor pixel `u = cx + fx·x/(−z)`,
/// `v = cy − fy·y/(−z)`. Back camera, portrait UI: screen right = camera +y,
/// screen down = camera +x, so the portrait image is `k.height` wide and
/// `k.width` tall, with portrait x = `k.height − v` and portrait y = `u`
/// at 90°. At 270° both screen axes are reversed.
/// The native previews use aspect fill: the image is scaled to cover
/// [viewSize] and centred, and the overflow is cropped.
class PreviewProjector {
  PreviewProjector({
    required this.k,
    required this.viewSize,
    this.sensorOrientationDeg = 90,
  }) : assert(sensorOrientationDeg == 90 || sensorOrientationDeg == 270),
       _scale = math.max(viewSize.width / k.height, viewSize.height / k.width) {
    _dx = (viewSize.width - k.height * _scale) / 2;
    _dy = (viewSize.height - k.width * _scale) / 2;
  }

  final CameraIntrinsics k;
  final Size viewSize;
  final int sensorOrientationDeg;

  /// View pixels per portrait image pixel.
  final double _scale;
  late final double _dx;
  late final double _dy;

  /// View position of [dirWorld] for a camera-to-world pose [camToWorld]
  /// (log convention), or null when the direction is behind the camera
  /// (or in its image plane). The result can be off screen; see
  /// [isOnScreen].
  Offset? project(List<double> dirWorld, Quat camToWorld) {
    final c = rotateVecInverse(camToWorld, dirWorld);
    final depth = -c[2];
    if (depth <= 1e-9) return null;
    final u = k.cx + k.fx * c[0] / depth;
    final v = k.cy - k.fy * c[1] / depth;
    final px = sensorOrientationDeg == 270 ? v : k.height - v;
    final py = sensorOrientationDeg == 270 ? k.width - u : u;
    return Offset(_dx + px * _scale, _dy + py * _scale);
  }

  /// True when [p] is inside the view.
  bool isOnScreen(Offset p) =>
      p.dx >= 0 &&
      p.dy >= 0 &&
      p.dx <= viewSize.width &&
      p.dy <= viewSize.height;

  /// Unit screen vector from the view centre toward [dirWorld] (screen
  /// right = +dx, down = +dy), also for a direction behind the camera; for
  /// an edge arrow. Null when the direction is straight ahead (the dot is at
  /// the centre). Straight behind has no screen direction: then the arrow
  /// says "turn right".
  Offset? screenDirection(List<double> dirWorld, Quat camToWorld) {
    final c = rotateVecInverse(camToWorld, dirWorld);
    final n = math.sqrt(c[0] * c[0] + c[1] * c[1]);
    // The camera looks along −z: c[2] > 0 is behind it.
    if (n < 1e-9) return c[2] > 0 ? const Offset(1, 0) : null;
    final norm = sensorOrientationDeg == 270 ? -n : n;
    return Offset(c[1] / norm, c[0] / norm);
  }
}
