import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/pano_frame_mapping.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';

IntrinsicsMsg _k() => IntrinsicsMsg(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
  width: 4032,
  height: 3024,
);

FrameMsg _frame({
  required PoseMsg pose,
  double? exposure = 0.01,
  double? iso = 200,
  List<double>? gains = const [1.9, 1.0, 1.6],
}) => FrameMsg(
  index: 0,
  filePath: '/s/frames/0000.jpg',
  intrinsics: _k(),
  pose: pose,
  exposureDurationS: exposure,
  iso: iso,
  exposureLocked: true,
  wbGainsRgb: gains,
  wbLocked: false,
);

PoseMsg _arkit({double t = 10}) => PoseMsg(
  qw: 1,
  qx: 0,
  qy: 0,
  qz: 0,
  px: 0.1,
  py: 1.5,
  pz: -0.2,
  frame: PoseFrameMsg.arkitCamera,
  trackingQuality: 'limited',
  timestampS: t,
);

PoseMsg _coremotion(Quat q, {double t = 10}) => PoseMsg(
  qw: q.w,
  qx: q.x,
  qy: q.y,
  qz: q.z,
  frame: PoseFrameMsg.coremotionDevice,
  trackingQuality: 'good',
  timestampS: t,
);

void main() {
  for (final angle in [90, 270]) {
    test('Android upright at $angle degrees keeps a sensor-native pose', () {
      final raw = _coremotion(Quat.axisAngle([1, 0, 0], 90))
        ..frame = PoseFrameMsg.androidDevice;
      final msg = _frame(pose: raw);
      msg.intrinsics.sensorOrientationDeg = angle;
      final pose = frameFromMsg(
        msg,
        index: 0,
        target: null,
        clockOriginS: 10,
      ).pose;
      final m = pose.orientation.toMatrix();
      expect(m[2], closeTo(0, 1e-6));
      expect(m[5], closeTo(0, 1e-6));
      expect(m[8], closeTo(1, 1e-6));
      expect(m[1], closeTo(angle == 90 ? 1 : -1, 1e-6));
      expect(pose.trackingBackend, TrackingBackend.gameRotationVector);
    });
  }
  test('Android cannot silently use a guessed orientation', () {
    final raw = _coremotion(Quat.identity)..frame = PoseFrameMsg.androidDevice;
    expect(() => logQuatOf(raw), throwsFormatException);
  });
  test('ARKit frame keeps the pose, position and intrinsics', () {
    final f = frameFromMsg(
      _frame(pose: _arkit(t: 12.5)),
      index: 3,
      target: const CaptureLogTarget(index: 5, yawDeg: 40, pitchDeg: 0),
      clockOriginS: 10,
    );
    expect(f.index, 3);
    expect(f.file, 'frames/0003.jpg');
    expect(f.target!.index, 5);
    expect(f.timestampS, 2.5);
    expect([f.width, f.height], [4032, 3024]);
    expect(f.intrinsics.cx, 2016.25);
    expect(f.pose.position!.y, 1.5);
    expect(f.pose.trackingQuality, TrackingQuality.limited);
    expect(f.pose.trackingBackend, TrackingBackend.arkit);
    expect(f.exposure!.iso, 200);
    expect(f.exposure!.locked, isTrue);
    expect(f.whiteBalance!.locked, isFalse);
  });

  test('CoreMotion frame is converted to the log convention', () {
    // Portrait upright, back camera at the horizon, turned right 90 deg.
    final device =
        Quat.axisAngle(const [0, 0, 1], -90) *
        Quat.axisAngle(const [1, 0, 0], 90);
    final f = frameFromMsg(
      _frame(pose: _coremotion(device)),
      index: 0,
      target: null,
      clockOriginS: 10,
    );
    final yp = yawPitchFromLogPose(f.pose.orientation);
    expect(yp.yawDeg, closeTo(90, 1e-6));
    expect(yp.pitchDeg, closeTo(0, 1e-6));
    expect(f.pose.position, isNull);
    expect(f.pose.trackingBackend, TrackingBackend.coremotion);
  });

  test('float32 ARKit quaternions are written with unit norm', () {
    // ARKit sends float32; the backend accepts |norm - 1| <= 1e-3.
    final q = Quat.axisAngle(const [0.3, -1, 0.2], 37);
    final f32 = Float32List.fromList([q.w, q.x, q.y, q.z]);
    final pose = PoseMsg(
      qw: f32[0],
      qx: f32[1],
      qy: f32[2],
      qz: f32[3],
      frame: PoseFrameMsg.arkitCamera,
      trackingQuality: 'good',
      timestampS: 0,
    );
    final o = logQuatOf(pose);
    final norm = math.sqrt(o.w * o.w + o.x * o.x + o.y * o.y + o.z * o.z);
    expect(norm, closeTo(1, 1e-12));
    expect(o.y, closeTo(q.y, 1e-6));
  });

  test('exposure is null unless duration and ISO are both positive', () {
    FrameMsg m({double? exposure, double? iso}) =>
        _frame(pose: _arkit(), exposure: exposure, iso: iso);
    CaptureLogExposure? e(FrameMsg msg) =>
        frameFromMsg(msg, index: 0, target: null, clockOriginS: 0).exposure;
    expect(e(m(exposure: 0.01, iso: null)), isNull);
    expect(e(m(exposure: null, iso: 100)), isNull);
    expect(e(m(exposure: 0, iso: 100)), isNull);
    expect(e(m(exposure: 0.01, iso: 100)), isNotNull);
  });

  test('white balance is null without three gains', () {
    final f = frameFromMsg(
      _frame(pose: _arkit(), gains: const [1, 1]),
      index: 0,
      target: null,
      clockOriginS: 0,
    );
    expect(f.whiteBalance, isNull);
  });

  test('frame time is relative to the session and never negative', () {
    final f = frameFromMsg(
      _frame(pose: _arkit(t: 9)),
      index: 0,
      target: null,
      clockOriginS: 10,
    );
    expect(f.timestampS, 0);
  });

  test('unknown tracking text maps to unavailable', () {
    final pose = _arkit()..trackingQuality = 'odd';
    final f = frameFromMsg(
      _frame(pose: pose),
      index: 0,
      target: null,
      clockOriginS: 0,
    );
    expect(f.pose.trackingQuality, TrackingQuality.unavailable);
  });

  test('portrait profile: short image side is horizontal', () {
    final p = labCameraProfile(_k(), 'lab-a');
    expect(p.hFovDeg, closeTo(56.003, 1e-3));
    expect(p.vFovDeg, closeTo(70.672, 1e-3));
    expect(p.name, 'lab-a');
    // A portrait-shaped buffer gives the same profile.
    final portrait = IntrinsicsMsg(
      fx: 2843.5,
      fy: 2843.5,
      cx: 1511.75,
      cy: 2016.25,
      width: 3024,
      height: 4032,
    );
    expect(labCameraProfile(portrait, 'x').hFovDeg, closeTo(p.hFovDeg, 1e-9));
    expect(
      labCameraProfile(portrait, 'x').vFovDeg,
      closeTo(2 * math.atan(2016 / 2843.5) * 180 / math.pi, 1e-9),
    );
  });

  test('device message maps field by field', () {
    final d = deviceFromMsg(
      DeviceMsg(
        platform: 'ios',
        model: 'iPhone16,1',
        osVersion: '26.5',
        appVersion: '1.0.0+1',
      ),
    );
    expect(d.toJson(), {
      'platform': 'ios',
      'model': 'iPhone16,1',
      'os_version': '26.5',
      'app_version': '1.0.0+1',
    });
  });
}
