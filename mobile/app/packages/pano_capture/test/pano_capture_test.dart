import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';

IntrinsicsMsg _intrinsics() => IntrinsicsMsg(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
  width: 4032,
  height: 3024,
);

PoseMsg _pose(double t) => PoseMsg(
  qw: 1,
  qx: 0,
  qy: 0,
  qz: 0,
  frame: PoseFrameMsg.arkitCamera,
  trackingQuality: 'good',
  timestampS: t,
);

class _FakeApi extends PanoCaptureHostApi {
  SessionConfigMsg? started;
  final List<int> captured = [];
  bool locked = false;
  bool stopped = false;
  PlatformException? captureError;

  @override
  Future<CapabilityMsg> checkCapability() async => CapabilityMsg(
    arkitHighRes: true,
    ultraWideAvailable: false,
    motionAvailable: true,
    reason: 'no ultra-wide camera',
    device: DeviceMsg(
      platform: 'ios',
      model: 'iPhone16,1',
      osVersion: '26.5',
      appVersion: '1.0.0+1',
    ),
  );

  @override
  Future<IntrinsicsMsg> startSession(SessionConfigMsg config) async {
    started = config;
    return _intrinsics();
  }

  @override
  Future<void> lockExposureAndWhiteBalance() async => locked = true;

  @override
  Future<FrameMsg> captureFrame(int index) async {
    if (captureError != null) throw captureError!;
    captured.add(index);
    return FrameMsg(
      index: index,
      filePath: '/tmp/s/frames/${index.toString().padLeft(4, '0')}.jpg',
      intrinsics: _intrinsics(),
      pose: _pose(index.toDouble()),
      exposureLocked: locked,
      wbLocked: locked,
    );
  }

  @override
  Future<void> stopSession() async => stopped = true;
}

void main() {
  test('delegates the session lifecycle to the host API', () async {
    final api = _FakeApi();
    final capture = PanoCapture(hostApi: api, poseStream: const Stream.empty());

    final cap = await capture.capability();
    expect(cap.ultraWideAvailable, isFalse);
    expect(cap.reason, 'no ultra-wide camera');
    expect(cap.device.model, 'iPhone16,1');

    final k = await capture.start(
      SessionConfigMsg(
        poseSource: PoseSourceMsg.arkit,
        lens: LensMsg.wide,
        outputDir: '/tmp/s',
      ),
    );
    expect(k.width, 4032);
    expect(api.started!.lens, LensMsg.wide);

    await capture.lock();
    final frame = await capture.capture(3);
    expect(frame.filePath, '/tmp/s/frames/0003.jpg');
    expect(frame.exposureLocked, isTrue);
    await capture.stop();
    expect(api.captured, [3]);
    expect(api.stopped, isTrue);
  });

  test(
    'platform errors become PanoCaptureException with the same code',
    () async {
      final api = _FakeApi()
        ..captureError = PlatformException(
          code: PanoCaptureException.sessionNotRunning,
          message: 'start a session first',
        );
      final capture = PanoCapture(
        hostApi: api,
        poseStream: const Stream.empty(),
      );
      await expectLater(
        capture.capture(0),
        throwsA(
          isA<PanoCaptureException>()
              .having((e) => e.code, 'code', 'session_not_running')
              .having((e) => e.message, 'message', 'start a session first'),
        ),
      );
    },
  );

  test('pose stream passes poses and translates errors', () async {
    final controller = StreamController<PoseMsg>();
    final capture = PanoCapture(
      hostApi: _FakeApi(),
      poseStream: controller.stream,
    );
    final events = <Object>[];
    final done = Completer<void>();
    capture.poses.listen(
      events.add,
      onError: (Object e) => events.add(e),
      onDone: done.complete,
    );
    controller
      ..add(_pose(0.5))
      ..addError(
        PlatformException(code: PanoCaptureException.permissionDenied),
      );
    await controller.close();
    await done.future;
    expect((events[0] as PoseMsg).timestampS, 0.5);
    expect((events[1] as PanoCaptureException).code, 'permission_denied');
  });
}
