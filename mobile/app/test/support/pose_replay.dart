import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';

/// Pose replay fixtures (`tours360.pose-replay/1`, ExecPlan
/// `ws1-m1-1-capture-ux.md`, "Interfaces"): recorded-style pose streams for
/// tests of the aim tracker, pivot monitor, auto-shutter and the guided
/// controller, with no device.
///
/// Format: `schema`, `mode`, `intrinsics`, `samples` (each `t`, `q`
/// `[w, x, y, z]`, `p` `[x, y, z]` or null, `tracking`, `frame`), and the
/// optional `segments` list (each `name`, `t0`, `t1`, and `target` or
/// `offsetM`) that names the parts of the stream. `q` is the raw plugin
/// quaternion: log convention for `arkitCamera`, the device attitude for
/// `coremotionDevice`.
///
/// The committed fixture [kPrecisePanFixturePath] is [precisePanV1]
/// encoded with [PoseReplay.encode]; `test/pose_replay_test.dart` checks
/// that they are equal. To regenerate it, run that test with
/// `--dart-define=UPDATE_FIXTURES=true`.

const kPoseReplaySchema = 'tours360.pose-replay/1';
const kPrecisePanFixturePath =
    'test/fixtures/capture_replay/precise_pan_v1.json';

/// Raw yaw of the first pose of a generated pan: the session's yaw origin.
const double kReplayYawOffsetDeg = 17;

class ReplaySample {
  const ReplaySample({
    required this.t,
    required this.q,
    required this.p,
    required this.tracking,
    required this.frame,
  });

  final double t;
  final Quat q;
  final List<double>? p;
  final String tracking;
  final PoseFrameMsg frame;

  /// The log-convention pose (CoreMotion attitudes are converted).
  Quat get logQuat => frame == PoseFrameMsg.arkitCamera
      ? logPoseFromArkit(q)
      : logPoseFromCoreMotion(q);

  PoseMsg toPoseMsg() => PoseMsg(
    qw: q.w,
    qx: q.x,
    qy: q.y,
    qz: q.z,
    px: p?[0],
    py: p?[1],
    pz: p?[2],
    frame: frame,
    trackingQuality: tracking,
    timestampS: t,
  );
}

/// A named time span of a replay: `settle`, `hold` (with [target]), `turn`,
/// `move` (position ramp) or `drift` (position plateau at [offsetM]).
class ReplaySegment {
  const ReplaySegment(this.name, this.t0, this.t1, {this.target, this.offsetM});

  final String name;
  final double t0;
  final double t1;
  final int? target;
  final double? offsetM;

  bool contains(double t) => t >= t0 - 1e-9 && t <= t1 + 1e-9;
}

class PoseReplay {
  const PoseReplay({
    required this.mode,
    required this.intrinsics,
    required this.samples,
    this.segments = const [],
  });

  final CaptureMode mode;
  final CameraIntrinsics intrinsics;
  final List<ReplaySample> samples;
  final List<ReplaySegment> segments;

  List<ReplaySegment> segmentsNamed(String name) => [
    for (final s in segments)
      if (s.name == name) s,
  ];

  List<PoseMsg> toPoseMsgs() => [for (final s in samples) s.toPoseMsg()];

  /// Deterministic text: fixed decimals (t 4, q 6, p 4), one sample per
  /// line, trailing newline.
  String encode() {
    final b = StringBuffer()
      ..writeln('{')
      ..writeln('"schema": "$kPoseReplaySchema",')
      ..writeln('"mode": "${mode.wire}",')
      ..writeln(
        '"intrinsics": {"fx": ${_f(intrinsics.fx, 4)}, '
        '"fy": ${_f(intrinsics.fy, 4)}, "cx": ${_f(intrinsics.cx, 4)}, '
        '"cy": ${_f(intrinsics.cy, 4)}, "width": ${intrinsics.width}, '
        '"height": ${intrinsics.height}},',
      )
      ..writeln('"segments": [');
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      b.write(
        '{"name": "${s.name}", "t0": ${_f(s.t0, 4)}, "t1": ${_f(s.t1, 4)}',
      );
      if (s.target != null) b.write(', "target": ${s.target}');
      if (s.offsetM != null) b.write(', "offsetM": ${_f(s.offsetM!, 4)}');
      b.writeln(i == segments.length - 1 ? '}' : '},');
    }
    b
      ..writeln('],')
      ..writeln('"samples": [');
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      final q = s.q;
      final p = s.p;
      b.write(
        '{"t": ${_f(s.t, 4)}, "q": [${_f(q.w, 6)}, ${_f(q.x, 6)}, '
        '${_f(q.y, 6)}, ${_f(q.z, 6)}], "p": ',
      );
      b.write(
        p == null ? 'null' : '[${_f(p[0], 4)}, ${_f(p[1], 4)}, ${_f(p[2], 4)}]',
      );
      b.write(', "tracking": "${s.tracking}", "frame": "${s.frame.name}"}');
      b.writeln(i == samples.length - 1 ? '' : ',');
    }
    b
      ..writeln(']')
      ..writeln('}');
    return b.toString();
  }

  factory PoseReplay.fromJson(Map<String, dynamic> j) {
    if (j['schema'] != kPoseReplaySchema) {
      throw FormatException('not a $kPoseReplaySchema file');
    }
    final mode = CaptureMode.fromWire(j['mode'] as String?);
    if (mode == null) throw const FormatException('unknown replay mode');
    double d(Object? v) => (v as num).toDouble();
    return PoseReplay(
      mode: mode,
      intrinsics: CameraIntrinsics.fromJson(
        Map<String, dynamic>.from(j['intrinsics'] as Map),
      ),
      segments: [
        for (final s in (j['segments'] as List?) ?? const [])
          ReplaySegment(
            (s as Map)['name'] as String,
            d(s['t0']),
            d(s['t1']),
            target: s['target'] as int?,
            offsetM: s['offsetM'] == null ? null : d(s['offsetM']),
          ),
      ],
      samples: [
        for (final s in j['samples'] as List)
          ReplaySample(
            t: d((s as Map)['t']),
            q: () {
              final q = s['q'] as List;
              return Quat(w: d(q[0]), x: d(q[1]), y: d(q[2]), z: d(q[3]));
            }(),
            p: s['p'] == null ? null : [for (final v in s['p'] as List) d(v)],
            tracking: s['tracking'] as String,
            frame: PoseFrameMsg.values.byName(s['frame'] as String),
          ),
      ],
    );
  }

  static PoseReplay decode(String text) =>
      PoseReplay.fromJson(jsonDecode(text) as Map<String, dynamic>);

  /// Reads a fixture; [path] is relative to the app folder.
  static PoseReplay load(String path) => decode(File(path).readAsStringSync());
}

/// Main-lens K of the fake plugin (4032×3024, fx = fy = 2843.5).
const kMainLensK = CameraIntrinsics(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
  width: 4032,
  height: 3024,
);

/// Ultra-wide K (4032×3024, f = 1575).
const kUltraWideK = CameraIntrinsics(
  fx: 1575,
  fy: 1575,
  cx: 2016,
  cy: 1512,
  width: 4032,
  height: 3024,
);

/// The guided plan of [k] (portrait hold).
GuidedPlan planFor(CameraIntrinsics k) =>
    GuidedPlan.forProfile(CameraProfile.fromIntrinsics(k, name: 'replay'));

/// The committed Precise fixture: [generatePan] for Precise with its
/// defaults.
PoseReplay precisePanV1() =>
    generatePan(mode: CaptureMode.precise, intrinsics: kMainLensK);

/// A pan over the first [targetCount] plan targets of [intrinsics]:
///
/// 1. `settle` ([settleS]): the phone rises from pitch −15° to target 0.
/// 2. Per target: `hold` ([holdS], target index), then `turn` ([turnS],
///    cosine ease) to the next target.
/// 3. Precise only, after the last hold, aimed at the last target: per
///    entry of [driftsM], `move` ([moveS], position ramps along world +x)
///    and `drift` ([driftS] plateau at that offset).
///
/// Samples come at [rateHz]. Raw yaw = app yaw + [yawOffsetDeg]. Holds and
/// drifts get seeded noise: orientation up to ±[aimJitterDeg] per axis,
/// position up to ±[positionJitterM] per axis. Precise poses are ARKit
/// (`arkitCamera`, position, tracking `good`); Quick poses are CoreMotion
/// device attitudes (`coremotionDevice`, no position).
PoseReplay generatePan({
  required CaptureMode mode,
  required CameraIntrinsics intrinsics,
  int targetCount = 6,
  double rateHz = 30,
  double settleS = 0.5,
  double holdS = 0.6,
  double turnS = 0.5,
  double moveS = 0.5,
  double driftS = 1.8,
  List<double> driftsM = const [0.03, 0.05],
  double yawOffsetDeg = kReplayYawOffsetDeg,
  double aimJitterDeg = 0.02,
  double positionJitterM = 0.005,
  int seed = 7,
}) {
  final rng = math.Random(seed);
  double noise(double amp) => (rng.nextDouble() * 2 - 1) * amp;
  final targets = planFor(intrinsics).targets.take(targetCount).toList();
  final arkit = mode.hasPosition;
  final dt = 1 / rateHz;
  final samples = <ReplaySample>[];
  final segments = <ReplaySegment>[];
  var t = 0.0;

  void emit(double yaw, double pitch, List<double> pos, {required bool still}) {
    final jitter = still ? aimJitterDeg : 0.0;
    final logQ = portraitHoldQuat(
      yaw + yawOffsetDeg + noise(jitter),
      pitch + noise(jitter),
      rollDeg: noise(jitter),
    );
    samples.add(
      ReplaySample(
        t: double.parse(_f(t, 4)),
        q: arkit ? logQ : deviceAttitudeForLogPose(logQ),
        p: arkit ? [for (final v in pos) v + noise(positionJitterM)] : null,
        tracking: 'good',
        frame: arkit ? PoseFrameMsg.arkitCamera : PoseFrameMsg.coremotionDevice,
      ),
    );
    t += dt;
  }

  void span(
    String name,
    double seconds,
    void Function(double s) at, {
    int? target,
    double? offsetM,
  }) {
    final t0 = t;
    final n = (seconds * rateHz).round();
    for (var i = 0; i < n; i++) {
      at(n == 1 ? 1 : i / (n - 1));
    }
    segments.add(
      ReplaySegment(name, t0, t - dt, target: target, offsetM: offsetM),
    );
  }

  double ease(double s) => (1 - math.cos(math.pi * s)) / 2;
  const origin = [0.0, 0.0, 0.0];

  final first = targets.first;
  span('settle', settleS, (s) {
    final pitch = -15 + (first.pitchDeg + 15) * ease(s);
    emit(first.yawDeg, pitch, origin, still: false);
  });
  for (var i = 0; i < targets.length; i++) {
    final cur = targets[i];
    span(
      'hold',
      holdS,
      (_) => emit(cur.yawDeg, cur.pitchDeg, origin, still: true),
      target: cur.index,
    );
    if (i == targets.length - 1) break;
    final next = targets[i + 1];
    span('turn', turnS, (s) {
      final e = ease(s);
      emit(
        cur.yawDeg + (next.yawDeg - cur.yawDeg) * e,
        cur.pitchDeg + (next.pitchDeg - cur.pitchDeg) * e,
        origin,
        still: false,
      );
    });
  }
  if (arkit) {
    final last = targets.last;
    var from = 0.0;
    for (final offset in driftsM) {
      final start = from;
      span('move', moveS, (s) {
        final x = start + (offset - start) * ease(s);
        emit(last.yawDeg, last.pitchDeg, [x, 0, 0], still: true);
      });
      span(
        'drift',
        driftS,
        (_) => emit(last.yawDeg, last.pitchDeg, [offset, 0, 0], still: true),
        offsetM: offset,
      );
      from = offset;
    }
  }
  return PoseReplay(
    mode: mode,
    intrinsics: intrinsics,
    samples: samples,
    segments: segments,
  );
}

/// The CoreMotion device attitude whose log pose is [logPose]: the inverse
/// of `logPoseFromCoreMotion` (`D = Lᵀ · R · Cᵀ`).
Quat deviceAttitudeForLogPose(Quat logPose) {
  // Transposes of `_logFromCoreMotionWorld` and `_cameraInDevice` in
  // pose_conversion.dart.
  const lT = <double>[1, 0, 0, 0, 0, -1, 0, 1, 0];
  const cT = <double>[0, -1, 0, 1, 0, 0, 0, 0, 1];
  final d = Quat.fromMatrix(_mul(_mul(lT, logPose.toMatrix()), cT));
  return kCoreMotionQuatIsDeviceToReference ? d : d.conjugate;
}

List<double> _mul(List<double> a, List<double> b) => [
  for (var r = 0; r < 3; r++)
    for (var c = 0; c < 3; c++)
      a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c],
];

/// Fixed decimals with no negative zero.
String _f(double v, int digits) {
  final s = v.toStringAsFixed(digits);
  return s.startsWith('-') && double.parse(s) == 0 ? s.substring(1) : s;
}
