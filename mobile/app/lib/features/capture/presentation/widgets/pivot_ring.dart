import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/pivot_monitor.dart';
import '../../domain/pose_conversion.dart';
import '../../domain/pose_math.dart';

/// Precise only: a ring around the view centre that shows how far the phone
/// is from the capture point (ExecPlan `ws1-m1-1-capture-ux.md`, Decision
/// Log "pivot"). Green `ok`, amber `warn` (2–4 cm), red `block` (> 4 cm;
/// shots stop), grey `unknown`. In `warn` and `block` an arrow on the ring
/// points back to the capture point, in screen axes of the current pose.
class PivotRing extends StatelessWidget {
  const PivotRing({
    super.key,
    required this.state,
    this.backDirection,
    this.cameraPose,
    this.size = 72,
    this.sensorOrientationDeg = 90,
  });

  final PivotState state;

  /// Unit world direction back to the capture point (log world).
  final List<double>? backDirection;

  /// Camera-to-world, app yaw.
  final Quat? cameraPose;
  final double size;
  final int sensorOrientationDeg;

  Color get color => switch (state) {
    PivotState.unknown => Colors.white38,
    PivotState.ok => AppColors.success,
    PivotState.warn => const Color(0xFFE0A030),
    PivotState.block => AppColors.danger,
  };

  /// Screen direction of [backDirection] (right = +dx, down = +dy), or null
  /// when there is no arrow (state `ok`/`unknown`, or the way back is along
  /// the optical axis).
  Offset? get arrow {
    final back = backDirection, pose = cameraPose;
    if (state != PivotState.warn && state != PivotState.block) return null;
    if (back == null || pose == null) return null;
    // Camera axes: screen right = camera +y, screen down = camera +x.
    final c = rotateVecInverse(pose, back);
    final n = math.sqrt(c[0] * c[0] + c[1] * c[1]);
    if (n < 0.2) return null;
    final norm = sensorOrientationDeg == 270 ? -n : n;
    return Offset(c[1] / norm, c[0] / norm);
  }

  @override
  Widget build(BuildContext context) {
    final a = arrow;
    return IgnorePointer(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 3),
              ),
            ),
            if (a != null)
              Transform.translate(
                offset: a * (size / 2),
                child: Transform.rotate(
                  angle: math.atan2(a.dy, a.dx),
                  child: Icon(Icons.arrow_forward, color: color, size: 22),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
