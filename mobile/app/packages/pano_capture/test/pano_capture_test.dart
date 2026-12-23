import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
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
  MapAnchorRequestMsg? anchorRequest;
  @override
  Future<MapAnchorMsg> readMapAnchor(MapAnchorRequestMsg request) async {
    anchorRequest = request;
    return MapAnchorMsg(
      qw: 0.7,
      qx: 0.7,
      qy: 0,
      qz: 0,
      headingFrame: HeadingFrameMsg.trueNorthNwu,
      attitudeTimestampS: 123.12,
    );
  }

  SessionConfigMsg? started;
  final List<int> captured = [];
  final List<int> previewLongSides = [];
  final List<bool> lockAntibanding = [];
  bool locked = false;
  bool stopped = false;
  PlatformException? captureError;
  PlatformException? lockError;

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
  Future<LockResultMsg> lockExposureAndWhiteBalance(
    LockConfigMsg config,
  ) async {
    if (lockError != null) throw lockError!;
    lockAntibanding.add(config.antibanding50Hz);
    locked = true;
    return LockResultMsg(
      exposureLocked: true,
      whiteBalanceLocked: true,
      focusLocked: true,
      antibanding50Hz: config.antibanding50Hz,
      exposureDurationS: config.antibanding50Hz ? 0.02 : 0.016,
      iso: 200,
      note: config.antibanding50Hz ? null : 'snap not requested',
    );
  }

  @override
  Future<FrameMsg> captureFrame(int index, int previewLongSide) async {
    if (captureError != null) throw captureError!;
    captured.add(index);
    previewLongSides.add(previewLongSide);
    final name = index.toString().padLeft(4, '0');
    return FrameMsg(
      index: index,
      filePath: '/tmp/s/frames/$name.jpg',
      intrinsics: _intrinsics(),
      pose: _pose(index.toDouble()),
      exposureLocked: locked,
      wbLocked: locked,
      previewPath: previewLongSide > 0 ? '/tmp/s/preview/$name.jpg' : null,
      previewWidth: previewLongSide > 0 ? previewLongSide : null,
      previewHeight: previewLongSide > 0 ? previewLongSide * 3 ~/ 4 : null,
    );
  }

  @override
  Future<void> stopSession() async => stopped = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('one optional map anchor crosses the codec without a fix', () async {
    final api = _FakeApi();
    final capture = PanoCapture(hostApi: api);
    const codec = PanoCaptureHostApi.pigeonChannelCodec;
    T roundTrip<T>(T value) =>
        codec.decodeMessage(codec.encodeMessage(value)) as T;
    final request = MapAnchorRequestMsg(timeoutMs: 2100, wantLocation: false);
    final msg = roundTrip(await capture.readMapAnchor(roundTrip(request)));
    expect(api.anchorRequest!.timeoutMs, 2100);
    expect(api.anchorRequest!.wantLocation, isFalse);
    expect(msg.headingFrame, HeadingFrameMsg.trueNorthNwu);
    expect(msg.attitudeTimestampS, 123.12);
    expect(msg.latitude, isNull);
    expect(msg.qw, 0.7);
    msg.headingFrame = HeadingFrameMsg.magneticEnu;
    expect(roundTrip(msg).headingFrame, HeadingFrameMsg.magneticEnu);
  });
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

  test('lock asks for 50 Hz antibanding by default', () async {
    final api = _FakeApi();
    final capture = PanoCapture(hostApi: api, poseStream: const Stream.empty());

    final result = await capture.lock();
    expect(api.lockAntibanding, [true]);
    expect(result.antibanding50Hz, isTrue);
    expect(result.exposureDurationS, 0.02);
    expect(result.iso, 200);
    expect(result.note, isNull);

    final off = await capture.lock(antibanding50Hz: false);
    expect(api.lockAntibanding, [true, false]);
    expect(off.antibanding50Hz, isFalse);
    expect(off.note, 'snap not requested');
  });

  test('capture passes previewLongSide; the default is no preview', () async {
    final api = _FakeApi();
    final capture = PanoCapture(hostApi: api, poseStream: const Stream.empty());

    final plain = await capture.capture(0);
    expect(plain.previewPath, isNull);
    final withPreview = await capture.capture(1, previewLongSide: 960);
    expect(api.previewLongSides, [0, 960]);
    expect(withPreview.previewPath, '/tmp/s/preview/0001.jpg');
    expect(withPreview.previewWidth, 960);
    expect(withPreview.previewHeight, 720);
  });

  test('a lock error becomes PanoCaptureException', () async {
    final api = _FakeApi()
      ..lockError = PlatformException(
        code: PanoCaptureException.sessionNotRunning,
        message: 'start a session first',
      );
    final capture = PanoCapture(hostApi: api, poseStream: const Stream.empty());
    await expectLater(
      capture.lock(),
      throwsA(
        isA<PanoCaptureException>().having(
          (e) => e.code,
          'code',
          'session_not_running',
        ),
      ),
    );
  });

  testWidgets('PanoCapturePreview is a UiKitView on iOS', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PanoCapturePreview(),
      ),
    );
    if (kIsWeb) {
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(ColoredBox), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
      return;
    }
    final view = tester.widget<UiKitView>(find.byType(UiKitView));
    expect(view.viewType, kPanoCapturePreviewViewType);
    expect(kPanoCapturePreviewViewType, 'pano_capture/preview');
    debugDefaultTargetPlatformOverride = null;
  });

  test('ARCore probe commands are sent by the plugin', () async {
    const channel = MethodChannel('tours360/arcore');
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'device' => 'test:model',
        'measure' => {'samples': 30},
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const plugin = PanoArCore();
    final model = await plugin.device();
    expect(model, 'test:model');
    expect((await plugin.measure(model!))!['samples'], 30);
    await plugin.cancel();
    await plugin.finish();
    expect(calls, ['device', 'measure', 'cancel', 'finish']);
  });

  testWidgets('Android uses the same native preview channel', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => call.method == 'create' ? 1 : null,
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: PanoCapturePreview(),
      ),
    );
    if (kIsWeb) {
      expect(find.byType(AndroidView), findsNothing);
      expect(find.byType(ColoredBox), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
      return;
    }
    final view = tester.widget<AndroidView>(find.byType(AndroidView));
    expect(view.viewType, kPanoCapturePreviewViewType);
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android Quick config and native orientation cross the codec', () async {
    final api = _FakeApi();
    final stream = Stream.value(_pose(3)..frame = PoseFrameMsg.androidDevice);
    final capture = PanoCapture(hostApi: api, poseStream: stream);
    final config = SessionConfigMsg(
      poseSource: PoseSourceMsg.gameRotationVector,
      lens: LensMsg.ultraWide,
      outputDir: '/tmp/s',
    );
    const codec = PanoCaptureHostApi.pigeonChannelCodec;
    T roundTrip<T>(T value) =>
        codec.decodeMessage(codec.encodeMessage(value)) as T;
    await capture.start(roundTrip(config));
    expect(api.started!.poseSource, PoseSourceMsg.gameRotationVector);
    final cap = await capture.capability()
      ..sensorOrientationDeg = 270
      ..minZoomRatio = 0.5;
    expect(roundTrip(cap).minZoomRatio, 0.5);
    expect(roundTrip(cap).sensorOrientationDeg, 270);
    expect(
      roundTrip(_intrinsics()..sensorOrientationDeg = 90).sensorOrientationDeg,
      90,
    );
    expect(
      roundTrip(await capture.poses.single).frame,
      PoseFrameMsg.androidDevice,
    );
  });

  testWidgets('PanoCapturePreview is a black box on desktop', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(const PanoCapturePreview());
    expect(find.byType(UiKitView), findsNothing);
    final box = tester.widget<ColoredBox>(find.byType(ColoredBox));
    expect(box.color, const Color(0xFF000000));
    debugDefaultTargetPlatformOverride = null;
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
