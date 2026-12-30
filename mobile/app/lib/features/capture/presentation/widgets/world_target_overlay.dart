import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/auto_shutter.dart';
import '../../domain/camera_intrinsics.dart';
import '../../domain/guided_plan.dart';
import '../../domain/pose_conversion.dart';
import '../../domain/screen_projection.dart';

/// Target dots fixed on the room (ExecPlan `ws1-m1-1-capture-ux.md`, U1).
///
/// Each open target is projected with [PreviewProjector] from the live
/// camera pose, so a dot stays on the same spot of the room while the
/// phone turns. Open targets are hollow; the current target is filled and
/// gets a hold ring when the aim error is within the auto-shutter limit.
/// A captured target shows no dot, unless it is current (a re-shoot).
/// When the current target is off screen (or behind the phone), an arrow
/// at the view edge points to it. A fixed reticle marks the view centre.
///
/// Keys for tests: `guided-dot-<index>`, `guided-hold-ring`,
/// `guided-edge-arrow`.
class WorldTargetOverlay extends StatelessWidget {
  const WorldTargetOverlay({
    super.key,
    required this.plan,
    required this.intrinsics,
    required this.cameraPose,
    required this.currentTarget,
    required this.capturedTargets,
    this.aimErrorDeg,
  });

  final GuidedPlan plan;

  /// K of the session (sensor-native grid).
  final CameraIntrinsics intrinsics;

  /// Camera-to-world, app yaw; null before the yaw origin (no dots).
  final Quat? cameraPose;
  final int? currentTarget;
  final Set<int> capturedTargets;
  final double? aimErrorDeg;

  static const double _dot = 18;
  static const double _current = 26;
  static const double _ring = 46;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final centre = size.center(Offset.zero);
        final pose = cameraPose;
        final children = <Widget>[
          Positioned(
            left: centre.dx - 20,
            top: centre.dy - 20,
            child: const IgnorePointer(child: _Reticle()),
          ),
        ];
        if (pose != null) {
          final projector = PreviewProjector(
            k: intrinsics,
            viewSize: size,
            sensorOrientationDeg: intrinsics.sensorOrientationDeg ?? 90,
          );
          for (final t in plan.targets) {
            final current = t.index == currentTarget;
            // A re-shoot keeps the old frame: its target is current again.
            if (capturedTargets.contains(t.index) && !current) continue;
            final p = projector.project(t.direction, pose);
            final visible = p != null && projector.isOnScreen(p);
            if (!visible) {
              if (current) {
                final arrow = _edgeArrow(projector, t, pose, size);
                if (arrow != null) children.add(arrow);
              }
              continue;
            }
            if (current) {
              final hold = (aimErrorDeg ?? double.infinity) <= kMaxAimErrorDeg;
              if (hold) {
                children.add(
                  _at(
                    p,
                    _ring,
                    const _Ring(key: Key('guided-hold-ring'), size: _ring),
                  ),
                );
              }
            }
            children.add(
              _at(
                p,
                current ? _current : _dot,
                _Dot(
                  key: ValueKey('guided-dot-${t.index}'),
                  size: current ? _current : _dot,
                  filled: current,
                ),
              ),
            );
          }
        }
        return IgnorePointer(child: Stack(children: children));
      },
    );
  }

  static Widget _at(Offset p, double size, Widget child) =>
      Positioned(left: p.dx - size / 2, top: p.dy - size / 2, child: child);

  Widget? _edgeArrow(
    PreviewProjector projector,
    GuidedTarget t,
    Quat pose,
    Size size,
  ) {
    final dir = projector.screenDirection(t.direction, pose);
    if (dir == null) return null;
    final centre = size.center(Offset.zero);
    // Where the ray from the centre meets the view rectangle, 36 px inside.
    final halfW = size.width / 2 - 36, halfH = size.height / 2 - 36;
    final reach = math.min(
      dir.dx.abs() < 1e-9 ? double.infinity : halfW / dir.dx.abs(),
      dir.dy.abs() < 1e-9 ? double.infinity : halfH / dir.dy.abs(),
    );
    final p = centre + dir * reach;
    return Positioned(
      key: const Key('guided-edge-arrow'),
      left: p.dx - 20,
      top: p.dy - 20,
      child: Transform.rotate(
        angle: math.atan2(dir.dy, dir.dx),
        child: const Icon(
          Icons.arrow_forward_rounded,
          size: 40,
          color: AppColors.accent,
          shadows: [Shadow(blurRadius: 8)],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({super.key, required this.size, required this.filled});

  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: filled ? AppColors.accent : Colors.transparent,
      border: Border.all(color: Colors.white, width: filled ? 3 : 2),
      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
    ),
  );
}

class _Ring extends StatelessWidget {
  const _Ring({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.success, width: 4),
    ),
  );
}

class _Reticle extends StatelessWidget {
  const _Reticle();

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    // The dark edge keeps the ring visible on a bright wall or window.
    decoration: _circle(Colors.black45, 5),
    foregroundDecoration: _circle(Colors.white, 2.5),
  );

  BoxDecoration _circle(Color color, double width) => BoxDecoration(
    shape: BoxShape.circle,
    border: Border.all(
      color: color,
      width: width,
      strokeAlign: BorderSide.strokeAlignCenter,
    ),
  );
}
