import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/presentation/capture_lab_controller.dart';
import 'package:tours360/features/capture/presentation/capture_lab_screen.dart';

/// Capture lab with a fake plugin: no camera, no ARKit (WS1 M1.0, M3).

IntrinsicsMsg _k() => IntrinsicsMsg(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
  width: 4032,
  height: 3024,
);

PoseMsg _pose(double t, {double qw = 1, double qx = 0, double qy = 0}) =>
    PoseMsg(
      qw: qw,
      qx: qx,
      qy: qy,
      qz: 0,
      px: 0,
      py: 0,
      pz: 0,
      frame: PoseFrameMsg.arkitCamera,
      trackingQuality: 'good',
      timestampS: t,
    );

class _FakeApi extends PanoCaptureHostApi {
  _FakeApi({this.arkit = true});

  final bool arkit;
  SessionConfigMsg? config;
  bool stopped = false;
  PlatformException? nextCaptureError;
  double clock = 100;

  @override
  Future<CapabilityMsg> checkCapability() async => CapabilityMsg(
    arkitHighRes: arkit,
    ultraWideAvailable: true,
    motionAvailable: true,
    reason: arkit ? null : 'ARKit high-resolution capture needs iOS 16',
    device: DeviceMsg(
      platform: 'ios',
      model: 'iPhone16,1',
      osVersion: '26.5',
      appVersion: '1.0.0+1',
    ),
  );

  @override
  Future<IntrinsicsMsg> startSession(SessionConfigMsg config) async {
    this.config = config;
    return _k();
  }

  @override
  Future<void> lockExposureAndWhiteBalance() async {}

  @override
  Future<FrameMsg> captureFrame(int index) async {
    final error = nextCaptureError;
    if (error != null) {
      nextCaptureError = null;
      throw error;
    }
    final name = index.toString().padLeft(4, '0');
    final file = File('${config!.outputDir}/frames/$name.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);
    clock += 2;
    return FrameMsg(
      index: index,
      filePath: file.path,
      intrinsics: _k(),
      pose: _pose(clock),
      exposureDurationS: 0.01,
      iso: 250,
      exposureLocked: false,
      wbGainsRgb: const [1.8, 1.0, 1.6],
      wbLocked: false,
    );
  }

  @override
  Future<void> stopSession() async => stopped = true;
}

class _Harness {
  _Harness({bool arkit = true}) : api = _FakeApi(arkit: arkit) {
    root = Directory.systemTemp.createTempSync('capture_lab');
    container = ProviderContainer(
      overrides: [
        panoCaptureProvider.overrideWithValue(
          PanoCapture(hostApi: api, poseStream: poses.stream),
        ),
        captureLabRootProvider.overrideWithValue(() async => root),
        captureLabShareProvider.overrideWithValue((p) async => shared.add(p)),
      ],
    );
    container.listen(captureLabControllerProvider, (_, _) {});
  }

  final _FakeApi api;
  final poses = StreamController<PoseMsg>.broadcast();
  final shared = <String>[];
  late final Directory root;
  late final ProviderContainer container;

  CaptureLabController get c =>
      container.read(captureLabControllerProvider.notifier);
  CaptureLabState get s => container.read(captureLabControllerProvider);

  void dispose() {
    container.dispose();
    poses.close();
    root.deleteSync(recursive: true);
  }
}

void main() {
  test('start, capture 3, finish: session.json and zip are shared', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    expect(h.s.phase, CaptureLabPhase.running);
    expect(h.api.config!.lens, LensMsg.wide);
    expect(h.api.config!.poseSource, PoseSourceMsg.arkit);
    expect(h.s.targets.last.pitch, -90, reason: 'nadir shot is last');

    h.poses.add(_pose(100));
    await pumpEventQueue();
    expect(h.s.yawDeg, closeTo(0, 1e-9));
    expect(h.s.trackingQuality, 'good');

    await h.c.lock();
    for (var i = 0; i < 3; i++) {
      await h.c.capture();
    }
    expect(h.s.frameCount, 3);
    expect(h.s.targetIndex, 3);

    await h.c.finish();
    expect(h.s.phase, CaptureLabPhase.done);
    expect(h.api.stopped, isTrue);
    expect(h.shared, [h.s.zipPath]);
    expect(File(h.s.zipPath!).existsSync(), isTrue);

    final sessionDir = Directory(h.api.config!.outputDir);
    final log =
        jsonDecode(File('${sessionDir.path}/session.json').readAsStringSync())
            as Map<String, Object?>;
    expect(log['schema'], 'tours360.capture-log/1');
    expect(log['mode'], 'arkit_main');
    expect((log['device'] as Map)['model'], 'iPhone16,1');
    final frames = (log['frames'] as List).cast<Map<String, Object?>>();
    expect(frames, hasLength(3));
    expect([for (final f in frames) (f['target'] as Map)['index']], [0, 1, 2]);
    expect(
      [for (final f in frames) f['file']],
      ['frames/0000.jpg', 'frames/0001.jpg', 'frames/0002.jpg'],
    );
    // Times count from the first pose (t = 100).
    expect([for (final f in frames) f['timestamp_s']], [2.0, 4.0, 6.0]);
  });

  test('without pose events the first frame starts the clock', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    for (var i = 0; i < 3; i++) {
      await h.c.capture();
    }
    await h.c.finish();
    final log = jsonDecode(
      File('${h.api.config!.outputDir}/session.json').readAsStringSync(),
    );
    expect([for (final f in log['frames']) f['timestamp_s']], [0.0, 2.0, 4.0]);
  });

  test('share again reopens the sheet for the saved zip', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    await h.c.capture();
    await h.c.finish();
    await h.c.shareAgain();
    expect(h.shared, [h.s.zipPath, h.s.zipPath]);
  });

  test('a steep first pose does not set the yaw origin', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    // Pitched down 80 deg about camera +x: yaw is ill-conditioned here.
    final down = (-80 / 2) * 3.141592653589793 / 180;
    h.poses.add(_pose(100, qw: _cos(down), qx: _sin(down)));
    await pumpEventQueue();
    expect(h.s.yawDeg, isNull);
    expect(h.s.pitchDeg, closeTo(-80, 1e-9));
    // Level, turned right 30 deg (-30 deg about world +y): origin is here.
    final turn = (-30 / 2) * 3.141592653589793 / 180;
    h.poses.add(_pose(101, qw: _cos(turn), qy: _sin(turn)));
    await pumpEventQueue();
    expect(h.s.yawDeg, closeTo(0, 1e-9));
  });

  test('without ARKit the lab defaults to mode B', () async {
    final h = _Harness(arkit: false);
    addTearDown(h.dispose);
    await h.c.loadCapability();
    expect(h.s.mode, CaptureLabMode.motionUltrawide);
    expect(h.s.unavailableReason(CaptureLabMode.arkitMain), contains('iOS 16'));
    await h.c.start();
    expect(h.api.config!.lens, LensMsg.ultraWide);
    expect(h.api.config!.poseSource, PoseSourceMsg.coremotion);
  });

  test('tripod toggle writes mode tripod_reference', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.setTripodReference(true);
    await h.c.start();
    await h.c.capture();
    await h.c.finish();
    final json = File(
      '${h.api.config!.outputDir}/session.json',
    ).readAsStringSync();
    expect(jsonDecode(json)['mode'], 'tripod_reference');
  });

  test('a failed shot shows the error and keeps the session', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    h.api.nextCaptureError = PlatformException(
      code: PanoCaptureException.captureFailed,
      message: 'ARKit returned no frame',
    );
    await h.c.capture();
    expect(h.s.phase, CaptureLabPhase.running);
    expect(h.s.frameCount, 0);
    expect(h.s.targetIndex, 0);
    expect(h.s.error, 'ARKit returned no frame');
    await h.c.capture();
    expect(h.s.frameCount, 1);
    expect(h.s.error, isNull);
  });

  test('skip moves to the next target without a frame', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    await h.c.start();
    h.c.skip();
    await h.c.capture();
    await h.c.finish();
    final log = jsonDecode(
      File('${h.api.config!.outputDir}/session.json').readAsStringSync(),
    );
    expect(log['frames'][0]['target']['index'], 1);
  });

  testWidgets('screen shows why a mode is unavailable', (tester) async {
    final api = _FakeApi(arkit: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          panoCaptureProvider.overrideWithValue(
            PanoCapture(hostApi: api, poseStream: const Stream.empty()),
          ),
        ],
        child: const MaterialApp(home: CaptureLabScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ARKit high-resolution capture needs iOS 16'), findsOne);
    expect(find.text('Start'), findsOne);
  });
}

double _cos(double a) => math.cos(a);
double _sin(double a) => math.sin(a);
