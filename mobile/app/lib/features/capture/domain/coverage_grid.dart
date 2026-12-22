import 'dart:math' as math;

import 'camera_intrinsics.dart';
import 'pose_conversion.dart';
import 'pose_math.dart';

/// Which parts of the sphere the accepted frames cover, on a
/// latitude/longitude grid of [cellDeg] cells (log world: latitude = pitch,
/// longitude = app yaw).
///
/// Row 0 is the top band (latitude +90 to +90 − [cellDeg]); column 0 starts
/// at longitude −180. A cell is covered when its centre direction falls
/// inside the image of a painted frame. [fraction] weights each cell by its
/// solid angle, `Δlon · (sin latTop − sin latBottom)`, the exact integral of
/// cos(latitude) over the cell.
class CoverageGrid {
  CoverageGrid({this.cellDeg = 5})
    : rows = (180 / cellDeg).round(),
      cols = (360 / cellDeg).round() {
    _covered = List.filled(rows * cols, false);
    _rowWeight = List.generate(rows, (r) {
      final top = (90 - r * cellDeg) * math.pi / 180;
      final bottom = (90 - (r + 1) * cellDeg) * math.pi / 180;
      return math.sin(top) - math.sin(bottom);
    });
    _totalWeight = _rowWeight.fold(0.0, (a, b) => a + b) * cols;
    _centres = [
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < cols; c++)
          logDirection(-180 + (c + 0.5) * cellDeg, 90 - (r + 0.5) * cellDeg),
    ];
  }

  final double cellDeg;
  final int rows;
  final int cols;

  late final List<bool> _covered;
  late final List<double> _rowWeight;
  late final double _totalWeight;
  late final List<List<double>> _centres;
  double _coveredWeight = 0;
  int _version = 0;

  /// Grows each time the covered cells change (for repaint).
  int get version => _version;

  /// Covered solid angle / 4π, 0…1.
  double get fraction => _coveredWeight / _totalWeight;

  bool isCovered(int row, int col) => _covered[row * cols + col];

  /// Marks every cell whose centre lies inside the image of a frame taken
  /// with camera-to-world pose [q] (log convention, app yaw) and K [k].
  void paintFrame(Quat q, CameraIntrinsics k) {
    final m = q.toMatrix();
    var changed = false;
    for (var i = 0; i < _centres.length; i++) {
      if (_covered[i]) continue;
      final d = _centres[i];
      // Camera coordinates: Rᵀ · d.
      final x = m[0] * d[0] + m[3] * d[1] + m[6] * d[2];
      final y = m[1] * d[0] + m[4] * d[1] + m[7] * d[2];
      final z = m[2] * d[0] + m[5] * d[1] + m[8] * d[2];
      final depth = -z;
      if (depth <= 1e-9) continue;
      final u = k.cx + k.fx * x / depth;
      final v = k.cy - k.fy * y / depth;
      if (u < 0 || v < 0 || u > k.width || v > k.height) continue;
      _covered[i] = true;
      _coveredWeight += _rowWeight[i ~/ cols];
      changed = true;
    }
    if (changed) _version++;
  }

  /// Clears every cell (a re-shoot rebuilds the grid from the kept frames).
  void clear() {
    _covered.fillRange(0, _covered.length, false);
    _coveredWeight = 0;
    _version++;
  }
}
