import 'capture_targets.dart';
import 'pose_math.dart';

/// Pitch of the floor (nadir) target.
const double kNadirPitchDeg = -90;

/// One planned shot of a guided capture (app yaw, degrees).
class GuidedTarget {
  const GuidedTarget({
    required this.index,
    required this.yawDeg,
    required this.pitchDeg,
    this.isNadir = false,
  });

  /// Position in [GuidedPlan.targets].
  final int index;
  final double yawDeg;
  final double pitchDeg;

  /// The floor shot: it comes last, after a "step back" prompt.
  final bool isNadir;

  /// Unit direction in the log world (app yaw).
  List<double> get direction => logDirection(yawDeg, pitchDeg);

  Map<String, Object?> toJson() => {
    'index': index,
    'yawDeg': yawDeg,
    'pitchDeg': pitchDeg,
    'isNadir': isNadir,
  };

  /// Throws [FormatException] for a missing field or a wrong type.
  factory GuidedTarget.fromJson(Map<String, dynamic> j) {
    final index = j['index'];
    final yaw = j['yawDeg'];
    final pitch = j['pitchDeg'];
    final nadir = j['isNadir'];
    if (index is! int || yaw is! num || pitch is! num || nadir is! bool) {
      throw const FormatException('guided target is malformed');
    }
    return GuidedTarget(
      index: index,
      yawDeg: yaw.toDouble(),
      pitchDeg: pitch.toDouble(),
      isNadir: nadir,
    );
  }
}

/// The shot list of one guided capture: the [CaptureTargetPlanner] targets
/// for [profile] in visit order, then one nadir target `(0, −90)` last.
class GuidedPlan {
  const GuidedPlan({required this.profile, required this.targets});

  final CameraProfile profile;
  final List<GuidedTarget> targets;

  static GuidedPlan forProfile(CameraProfile p) {
    final planned = const CaptureTargetPlanner().createPlan(p).targets;
    return GuidedPlan(
      profile: p,
      targets: [
        for (var i = 0; i < planned.length; i++)
          GuidedTarget(
            index: i,
            yawDeg: planned[i].yaw,
            pitchDeg: planned[i].pitch,
          ),
        GuidedTarget(
          index: planned.length,
          yawDeg: 0,
          pitchDeg: kNadirPitchDeg,
          isNadir: true,
        ),
      ],
    );
  }

  int get length => targets.length;

  /// The nadir target (always the last one).
  GuidedTarget get nadir => targets.last;

  /// The stored targets, not only the profile: a planner change must not
  /// move the targets of a saved session.
  Map<String, Object?> toJson() => {
    'profile': profile.toJson(),
    'targets': [for (final t in targets) t.toJson()],
  };

  /// Throws [FormatException] when the profile or a target is malformed,
  /// the indices are not 0…n−1, the last target is not the only nadir, or
  /// the nadir is not `(0, −90)`.
  factory GuidedPlan.fromJson(Map<String, dynamic> j) {
    final profile = j['profile'];
    final targets = j['targets'];
    if (profile is! Map || targets is! List || targets.isEmpty) {
      throw const FormatException('guided plan is malformed');
    }
    final h = profile['hFovDeg'];
    final v = profile['vFovDeg'];
    final overlap = profile['overlap'];
    final name = profile['name'];
    if (h is! num || v is! num || overlap is! num || name is! String) {
      throw const FormatException('guided plan profile is malformed');
    }
    if (h <= 0 || h >= 180 || v <= 0 || v >= 180) {
      throw const FormatException('guided plan profile is out of range');
    }
    final parsed = <GuidedTarget>[];
    for (var i = 0; i < targets.length; i++) {
      final t = targets[i];
      if (t is! Map) throw const FormatException('guided target is malformed');
      final target = GuidedTarget.fromJson(Map<String, dynamic>.from(t));
      final last = i == targets.length - 1;
      if (target.index != i || target.isNadir != last) {
        throw const FormatException('guided plan target order is wrong');
      }
      if (last && (target.yawDeg != 0 || target.pitchDeg != kNadirPitchDeg)) {
        throw const FormatException('guided plan nadir is not (0, -90)');
      }
      parsed.add(target);
    }
    return GuidedPlan(
      profile: CameraProfile(
        hFovDeg: h.toDouble(),
        vFovDeg: v.toDouble(),
        overlap: overlap.toDouble(),
        name: name,
      ),
      targets: parsed,
    );
  }
}
