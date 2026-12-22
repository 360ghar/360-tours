import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/pano_frame_mapping.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';

import 'support/pose_replay.dart';

void main() {
  group('CameraProfile.fromIntrinsics', () {
    test('main lens: portrait hold gives about 56.0 × 70.7 degrees', () {
      final p = CameraProfile.fromIntrinsics(kMainLensK, name: 'main');
      expect(p.hFovDeg, closeTo(56.003, 1e-3));
      expect(p.vFovDeg, closeTo(70.672, 1e-3));
      expect(p.name, 'main');
      expect(p.overlap, 0.30);
    });

    test('no 55 × 69 guess when K is known', () {
      final p = CameraProfile.fromIntrinsics(kUltraWideK, name: 'uw');
      expect(p.hFovDeg, isNot(kHFovDeg));
      expect(p.hFovDeg, closeTo(87.66, 0.02));
      expect(p.vFovDeg, closeTo(104.0, 0.1));
    });

    test('labCameraProfile is fromIntrinsics of the plugin K', () {
      final msg = IntrinsicsMsg(
        fx: 2843.5,
        fy: 2843.5,
        cx: 2016.25,
        cy: 1511.75,
        width: 4032,
        height: 3024,
      );
      final lab = labCameraProfile(msg, 'lab-a');
      final k = intrinsicsFromMsg(msg);
      expect(k.width, 4032);
      expect(k.cy, 1511.75);
      final direct = CameraProfile.fromIntrinsics(k, name: 'lab-a');
      expect(lab.hFovDeg, direct.hFovDeg);
      expect(lab.vFovDeg, direct.vFovDeg);
    });
  });

  group('previewLongSideFor', () {
    test('main lens is below the floor, so 960', () {
      expect(previewLongSideFor(kMainLensK), 960);
    });

    test('ultra-wide (f 1575) needs about 1669 px', () {
      expect(previewLongSideFor(kUltraWideK), 1669);
    });

    test('clamps to 960…2048 and follows the equirect width', () {
      const narrow = CameraIntrinsics(
        fx: 800,
        fy: 800,
        cx: 2016,
        cy: 1512,
        width: 4032,
        height: 3024,
      );
      expect(previewLongSideFor(narrow), 2048);
      expect(previewLongSideFor(kUltraWideK, equirectWidth: 2048), 960);
      expect(previewLongSideFor(kUltraWideK, min: 100, max: 5000), 1669);
    });

    test('a scaled K keeps the same answer (same field of view)', () {
      final scaled = kUltraWideK.scaledTo(1669, 1252);
      expect(previewLongSideFor(scaled), 1669);
    });
  });

  test('scaledTo scales focal length and principal point per axis', () {
    final s = kMainLensK.scaledTo(960, 720);
    expect(s.width, 960);
    expect(s.height, 720);
    expect(s.fx, closeTo(2843.5 * 960 / 4032, 1e-9));
    expect(s.fy, closeTo(2843.5 * 720 / 3024, 1e-9));
    expect(s.cx, closeTo(2016.25 * 960 / 4032, 1e-9));
    expect(s.cy, closeTo(1511.75 * 720 / 3024, 1e-9));
    expect(s.shortFovDeg, closeTo(kMainLensK.shortFovDeg, 1e-9));
  });

  test('JSON round trip; a wrong type throws FormatException', () {
    final back = CameraIntrinsics.fromJson(kMainLensK.toJson());
    expect(back.fx, kMainLensK.fx);
    expect(back.height, kMainLensK.height);
    expect(
      () => CameraIntrinsics.fromJson({...kMainLensK.toJson(), 'width': '1'}),
      throwsFormatException,
    );
  });

  test('ofLogFrame reads K and the resolution of a log frame', () {
    const frame = CaptureLogFrame(
      index: 0,
      file: 'frames/0000.jpg',
      target: null,
      timestampS: 0,
      width: 640,
      height: 480,
      intrinsics: CaptureLogIntrinsics(fx: 470, fy: 470, cx: 320, cy: 240),
      pose: CaptureLogPose(
        orientation: Quat.identity,
        position: null,
        trackingQuality: TrackingQuality.good,
        trackingBackend: TrackingBackend.synthetic,
      ),
      exposure: null,
      whiteBalance: null,
    );
    final k = CameraIntrinsics.ofLogFrame(frame);
    expect([k.fx, k.cx, k.cy], [470, 320, 240]);
    expect([k.width, k.height], [640, 480]);
  });
}
