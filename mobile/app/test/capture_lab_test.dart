import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/pano_capture_provider.dart';
import 'package:tours360/features/capture/presentation/capture_lab_controller.dart';
import 'package:tours360/features/capture/presentation/capture_lab_screen.dart';

import 'support/fake_pano_capture.dart';

/// Capture lab with a fake plugin: no camera, no ARKit (WS1 M1.0, M3).

/// The lab's frames: the clock starts at 100 and moves 2 s per shot.
class _Harness {
  _Harness({bool arkit = true})
    : api = FakePanoHostApi(
        capability: fakeCapability(
          arkitHighRes: arkit,
          reason: arkit ? null : 'ARKit high-resolution capture needs iOS 16',
        ),
      ) {
    api.framePose = (_) => fakeArkitPose(clock += 2);
    root = Directory.systemTemp.createTempSync('capture_lab');
    container = ProviderContainer(
      overrides: [
        panoCaptureProvider.overrideWithValue(fakePanoCapture(api, feed)),
        captureLabRootProvider.overrideWithValue(() async => root),
        captureLabShareProvider.overrideWithValue((p) async => shared.add(p)),
      ],
    );
    container.listen(captureLabControllerProvider, (_, _) {});
  }

  final FakePanoHostApi api;
  final feed = FakePoseFeed();
  final shared = <String>[];
  double clock = 100;
  late final Directory root;
  late final ProviderContainer container;

  CaptureLabController get c =>
      container.read(captureLabControllerProvider.notifier);
  CaptureLabState get s => container.read(captureLabControllerProvider);

  void dispose() {
    container.dispose();
    feed.close();
    root.deleteSync(recursive: true);
  }
}

PoseMsg _pose(double t, {double qw = 1, double qx = 0, double qy = 0}) =>
    fakeArkitPose(t, qw: qw, qx: qx, qy: qy);

void main() {
  test('start, capture 3, finish: session.json and zip are shared', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    expect(h.s.phase, CaptureLabPhase.running);
    expect(h.api.config!.lens, LensMsg.wide);
    expect(h.api.config!.poseSource, PoseSourceMsg.arkit);
    expect(h.s.targets.last.pitch, -90, reason: 'nadir shot is last');

    h.feed.add(_pose(100));
    await pumpEventQueue();
    expect(h.s.yawDeg, closeTo(0, 1e-9));
    expect(h.s.trackingQuality, 'good');

    await h.c.lock();
    expect(h.api.lockCalls.single.antibanding50Hz, isTrue);
    expect(h.s.lockSummary, '50 Hz snap: 20.0 ms, ISO 200');
    for (var i = 0; i < 3; i++) {
      await h.c.capture();
    }
    expect(h.s.frameCount, 3);
    expect(h.s.targetIndex, 3);
    expect([for (final c in h.api.captureCalls) c.previewLongSide], [0, 0, 0]);

    await h.c.finish();
    expect(h.s.phase, CaptureLabPhase.done);
    expect(h.api.stopCalls, 1);
    expect(h.shared, [h.s.zipPath]);
    expect(File(h.s.zipPath!).existsSync(), isTrue);

    final sessionDir = Directory(h.api.config!.outputDir);
    final log = jsonDecode(
      File('${sessionDir.path}/session.json').readAsStringSync(),
    ) as Map<String, Object?>;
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

  test(
    'a terminal pose error stops the lab but preserves a manual export',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.c.loadCapability();
      h.c.selectMode(CaptureLabMode.arkitMain);
      await h.c.start();
      await h.c.capture();
      h.feed.addError(
        PlatformException(code: PanoCaptureException.captureFailed),
      );
      await Future<void>.delayed(Duration.zero);
      expect(h.api.running, isFalse);
      expect(h.s.phase, CaptureLabPhase.done);
      expect(h.s.frameCount, 1);
      expect(h.shared, isEmpty);
      await h.c.retryExport();
      expect(h.shared, hasLength(1));
    },
  );

  test('without pose events the first frame starts the clock', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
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
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    await h.c.capture();
    await h.c.finish();
    await h.c.shareAgain();
    expect(h.shared, [h.s.zipPath, h.s.zipPath]);
  });

  test('a failed export can be tried again (review F15)', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    await h.c.capture();
    final dir = h.api.config!.outputDir;
    // A read-only folder: session.json cannot be written.
    Process.runSync('chmod', ['555', dir]);
    addTearDown(() => Process.runSync('chmod', ['755', dir]));
    await h.c.finish();
    expect(h.s.phase, CaptureLabPhase.done);
    expect(h.s.zipPath, isNull);
    expect(h.s.error, isNotNull);
    expect(h.shared, isEmpty);

    Process.runSync('chmod', ['755', dir]);
    await h.c.retryExport();
    expect(h.s.phase, CaptureLabPhase.done);
    expect(h.s.error, isNull);
    expect(h.shared, [h.s.zipPath]);
    expect(File(h.s.zipPath!).existsSync(), isTrue);
  });

  test('reset discards an unsaved session folder; a saved one stays '
      '(review F27)', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    await h.c.capture();
    final discarded = Directory(h.api.config!.outputDir);
    expect(discarded.existsSync(), isTrue);
    await h.c.reset();
    expect(discarded.existsSync(), isFalse);

    await h.c.start();
    await h.c.capture();
    await h.c.finish();
    final saved = Directory(h.api.config!.outputDir);
    final zip = h.s.zipPath!;
    await h.c.reset();
    expect(saved.existsSync(), isTrue);
    expect(File(zip).existsSync(), isTrue);
  });

  test('reset reports a folder it cannot delete; an already deleted folder '
      'is no error (review N10)', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    await h.c.capture();
    final dir = Directory(h.api.config!.outputDir);
    final frames = Directory('${dir.path}/frames');
    // A read-only frames folder: its frames cannot be deleted.
    Process.runSync('chmod', ['555', frames.path]);
    addTearDown(() => Process.runSync('chmod', ['755', frames.path]));
    await h.c.reset();
    expect(h.s.phase, CaptureLabPhase.idle);
    expect(h.s.error, isNotNull);
    expect(frames.listSync(), isNotEmpty);

    Process.runSync('chmod', ['755', frames.path]);
    await h.c.start();
    await h.c.capture();
    Directory(h.api.config!.outputDir).deleteSync(recursive: true);
    await h.c.reset();
    expect(h.s.phase, CaptureLabPhase.idle);
    expect(h.s.error, isNull);
  });

  test('each mode shows only its own reason (review F41)', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    h.api.capability = fakeCapability(
      arkitHighRes: false,
      ultraWideAvailable: false,
      reason:
          'ARKit high-resolution capture needs iOS 16; '
          'no rear ultra-wide camera',
    );
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    expect(
      h.s.unavailableReason(CaptureLabMode.arkitMain),
      'ARKit high-resolution capture needs iOS 16',
    );
    expect(
      h.s.unavailableReason(CaptureLabMode.motionUltrawide),
      'no rear ultra-wide camera',
    );
  });

  test('a steep first pose does not set the yaw origin', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    // Pitched down 80 deg about camera +x: yaw is ill-conditioned here.
    final down = (-80 / 2) * 3.141592653589793 / 180;
    h.feed.add(_pose(100, qw: _cos(down), qx: _sin(down)));
    await pumpEventQueue();
    expect(h.s.yawDeg, isNull);
    expect(h.s.pitchDeg, closeTo(-80, 1e-9));
    // Level, turned right 30 deg (-30 deg about world +y): origin is here.
    final turn = (-30 / 2) * 3.141592653589793 / 180;
    h.feed.add(_pose(101, qw: _cos(turn), qy: _sin(turn)));
    await pumpEventQueue();
    expect(h.s.yawDeg, closeTo(0, 1e-9));
  });

  for (final rotation in [90, 270]) {
    test(
      'Android $rotation lab records the game rotation vector after a tap',
      () async {
        final h = _Harness(arkit: false);
        addTearDown(h.dispose);
        h.api.capability = fakeAndroidCapability(rotation);
        h.api.intrinsics.sensorOrientationDeg = rotation;
        await h.c.loadCapability();
        expect(h.s.mode, isNull);
        expect(h.s.unavailableReason(CaptureLabMode.arkitMain), isNotNull);
        await h.c.start();
        expect(h.api.started, isEmpty);
        h.c.selectMode(CaptureLabMode.motionUltrawide);
        await h.c.start(requestAndroidCamera: () async => true);
        expect(h.api.config!.poseSource, PoseSourceMsg.gameRotationVector);
        final pose = fakeArkitPose(1, qw: math.sqrt(0.5), qx: math.sqrt(0.5))
          ..frame = PoseFrameMsg.androidDevice;
        await h.feed.play([pose]);
        expect(h.s.yawDeg, closeTo(0, 1e-9));
        expect(h.s.pitchDeg, closeTo(0, 1e-9));
        h.api.framePose = (_) => pose;
        await h.c.capture();
        await h.c.finish();
        final log = jsonDecode(
          File('${h.api.config!.outputDir}/session.json').readAsStringSync(),
        );
        expect(
          log['frames'][0]['pose']['tracking_backend'],
          'game_rotation_vector',
        );
      },
    );
  }

  test('without ARKit the lab still waits for a tap', () async {
    final h = _Harness(arkit: false);
    addTearDown(h.dispose);
    await h.c.loadCapability();
    expect(h.s.mode, isNull);
    h.c.selectMode(CaptureLabMode.motionUltrawide);
    expect(h.s.unavailableReason(CaptureLabMode.arkitMain), contains('iOS 16'));
    await h.c.start();
    expect(h.api.config!.lens, LensMsg.ultraWide);
    expect(h.api.config!.poseSource, PoseSourceMsg.coremotion);
  });

  test('tripod toggle writes mode tripod_reference', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    h.c.setTripodReference(true);
    await h.c.start();
    await h.c.capture();
    await h.c.finish();
    final json = File('${h.api.config!.outputDir}/session.json')
        .readAsStringSync();
    expect(jsonDecode(json)['mode'], 'tripod_reference');
  });

  test('a failed shot shows the error and keeps the session', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.c.loadCapability();
    h.c.selectMode(CaptureLabMode.arkitMain);
    await h.c.start();
    h.api.queueError(
      FakePanoCall.capture,
      PlatformException(
        code: PanoCaptureException.captureFailed,
        message: 'ARKit returned no frame',
      ),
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
    h.c.selectMode(CaptureLabMode.arkitMain);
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
    final api = FakePanoHostApi(
      capability: fakeCapability(
        arkitHighRes: false,
        reason: 'ARKit high-resolution capture needs iOS 16',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          panoCaptureProvider.overrideWithValue(
            fakePanoCapture(api, FakePoseFeed()),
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
