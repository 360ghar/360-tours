import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/coverage_grid.dart';
import '../../domain/pose_math.dart';

/// The covered cells of [grid] on the front half of a small sphere, turned
/// so the current view direction ([yawDeg], [pitchDeg], app yaw) faces the
/// user at the centre. Offsets are relative to the sphere centre, in a
/// sphere of [radius]; screen right is the right of the view, screen up is
/// up. Back-half cells are left out.
List<Offset> coverageSpherePoints(
  CoverageGrid grid, {
  required double yawDeg,
  required double pitchDeg,
  required double radius,
}) {
  final p = pitchDeg * math.pi / 180;
  final cosP = math.cos(p), sinP = math.sin(p);
  final points = <Offset>[];
  for (var r = 0; r < grid.rows; r++) {
    final lat = 90 - (r + 0.5) * grid.cellDeg;
    for (var c = 0; c < grid.cols; c++) {
      if (!grid.isCovered(r, c)) continue;
      final lon = -180 + (c + 0.5) * grid.cellDeg;
      // Turn by −yaw (log world: yaw about +y), then by −pitch about +x,
      // so the view direction becomes (0, 0, −1).
      final d = logDirection(lon - yawDeg, lat);
      final y = d[1] * cosP + d[2] * sinP;
      final z = -d[1] * sinP + d[2] * cosP;
      if (z >= 0) continue; // back half
      points.add(Offset(d[0] * radius, -y * radius));
    }
  }
  return points;
}

/// A ~96 px sphere that fills as photos are accepted (ExecPlan
/// `ws1-m1-1-capture-ux.md`, U1). [coverageVersion] must grow when [grid]
/// changes in place; the painter repaints on it and on the view direction.
class CoverageSphere extends StatelessWidget {
  const CoverageSphere({
    super.key,
    required this.grid,
    required this.coverageVersion,
    required this.yawDeg,
    required this.pitchDeg,
    this.size = 96,
  });

  final CoverageGrid grid;
  final int coverageVersion;
  final double yawDeg;
  final double pitchDeg;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _SpherePainter(grid, coverageVersion, yawDeg, pitchDeg),
    ),
  );
}

class _SpherePainter extends CustomPainter {
  _SpherePainter(this.grid, this.version, this.yawDeg, this.pitchDeg);

  final CoverageGrid grid;
  final int version;
  final double yawDeg;
  final double pitchDeg;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 2;
    canvas.drawCircle(
      centre,
      radius,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    final cell = math.max(1.5, radius * grid.cellDeg * math.pi / 180 * 0.6);
    final fill = Paint()..color = AppColors.accent;
    for (final p in coverageSpherePoints(
      grid,
      yawDeg: yawDeg,
      pitchDeg: pitchDeg,
      radius: radius,
    )) {
      canvas.drawCircle(centre + p, cell, fill);
    }
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white70,
    );
    // The view direction is the centre.
    canvas.drawCircle(
      centre,
      4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SpherePainter old) =>
      old.version != version ||
      !identical(old.grid, grid) ||
      old.yawDeg != yawDeg ||
      old.pitchDeg != pitchDeg;
}
