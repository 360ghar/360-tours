import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:pano_capture/pano_capture.dart';

/// Shared fake of the `pano_capture` plugin for app tests: no camera, no
/// ARKit (ExecPlan `ws1-m1-1-capture-ux.md`, "Interfaces").
///
/// [FakePanoHostApi] records every call, writes small textured JPEGs to
/// `<outputDir>/frames/%04d.jpg` and, when asked, `preview/%04d.jpg` at the
/// requested long side (never larger than [FakePanoHostApi.intrinsics]), and
/// throws queued errors. [FakePoseFeed] feeds the pose stream.

/// A host call that [FakePanoHostApi.queueError] can fail.
enum FakePanoCall { capability, start, lock, capture, stop }

/// One recorded `captureFrame` call.
class FakeCaptureCall {
  const FakeCaptureCall(this.index, this.previewLongSide);

  final int index;
  final int previewLongSide;
}

/// Main-lens K of the stored frame (4032×3024, fx = fy = 2843.5).
IntrinsicsMsg fakeMainIntrinsics() => IntrinsicsMsg(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
  width: 4032,
  height: 3024,
);

CapabilityMsg fakeAndroidCapability(int orientation) => CapabilityMsg(
  arkitHighRes: false,
  ultraWideAvailable: true,
  motionAvailable: true,
  sensorOrientationDeg: orientation,
  minZoomRatio: 0.5,
  device: DeviceMsg(
    platform: 'android',
    model: 'synthetic',
    osVersion: '15',
    appVersion: '1.0.0+1',
  ),
);

CapabilityMsg fakeCapability({
  bool arkitHighRes = true,
  bool ultraWideAvailable = true,
  bool motionAvailable = true,
  String osVersion = '26.5',
  String? reason,
}) => CapabilityMsg(
  arkitHighRes: arkitHighRes,
  ultraWideAvailable: ultraWideAvailable,
  motionAvailable: motionAvailable,
  reason: reason,
  device: DeviceMsg(
    platform: 'ios',
    model: 'iPhone16,1',
    osVersion: osVersion,
    appVersion: '1.0.0+1',
  ),
);

/// An ARKit pose (log convention) at platform time [t].
PoseMsg fakeArkitPose(
  double t, {
  double qw = 1,
  double qx = 0,
  double qy = 0,
  double qz = 0,
  double? px = 0,
  double? py = 0,
  double? pz = 0,
  String tracking = 'good',
}) => PoseMsg(
  qw: qw,
  qx: qx,
  qy: qy,
  qz: qz,
  px: px,
  py: py,
  pz: pz,
  frame: PoseFrameMsg.arkitCamera,
  trackingQuality: tracking,
  timestampS: t,
);

class FakePanoHostApi extends PanoCaptureHostApi {
  final anchorCalls = <MapAnchorRequestMsg>[];
  Future<MapAnchorMsg> Function(MapAnchorRequestMsg)? onAnchor;

  @override
  Future<MapAnchorMsg> readMapAnchor(MapAnchorRequestMsg request) async {
    anchorCalls.add(request);
    return await onAnchor?.call(request) ?? MapAnchorMsg();
  }

  FakePanoHostApi({
    CapabilityMsg? capability,
    IntrinsicsMsg? intrinsics,
    LockResultMsg? lockResult,
    this.frameWidth = 64,
    this.frameHeight = 48,
  }) : capability = capability ?? fakeCapability(),
       intrinsics = intrinsics ?? fakeMainIntrinsics(),
       lockResult =
           lockResult ??
           LockResultMsg(
             exposureLocked: true,
             whiteBalanceLocked: true,
             focusLocked: true,
             antibanding50Hz: true,
             exposureDurationS: 0.02,
             iso: 200,
           );

  CapabilityMsg capability;

  /// K that `startSession` and every frame report.
  IntrinsicsMsg intrinsics;

  /// What `lockExposureAndWhiteBalance` returns.
  LockResultMsg lockResult;

  /// Pixel size of the small JPEG written as the full frame. Frames still
  /// report [intrinsics]; tests read previews, never full frames.
  final int frameWidth;
  final int frameHeight;

  /// Pose of the frame with this index. [fakePanoCapture] sets it to the
  /// latest pose of the feed when a test has not set it.
  PoseMsg Function(int index)? framePose;

  double? exposureDurationS = 0.01;
  double? iso = 250;
  List<double>? wbGainsRgb = const [1.8, 1.0, 1.6];

  final List<SessionConfigMsg> started = [];
  final List<LockConfigMsg> lockCalls = [];
  final List<FakeCaptureCall> captureCalls = [];
  int capabilityCalls = 0;
  int stopCalls = 0;

  /// True between a successful `startSession` and `stopSession`.
  bool running = false;
  bool _locked = false;
  final Map<FakePanoCall, List<Object>> _errors = {};

  /// The config of the last `startSession` call.
  SessionConfigMsg? get config => started.isEmpty ? null : started.last;

  /// The next call of [call] throws [error] (FIFO per call).
  void queueError(FakePanoCall call, Object error) =>
      (_errors[call] ??= []).add(error);

  void _throwQueued(FakePanoCall call) {
    final queue = _errors[call];
    if (queue != null && queue.isNotEmpty) throw queue.removeAt(0);
  }

  @override
  Future<CapabilityMsg> checkCapability() async {
    capabilityCalls++;
    _throwQueued(FakePanoCall.capability);
    return capability;
  }

  @override
  Future<IntrinsicsMsg> startSession(SessionConfigMsg config) async {
    started.add(config);
    _throwQueued(FakePanoCall.start);
    running = true;
    _locked = false;
    return intrinsics;
  }

  @override
  Future<LockResultMsg> lockExposureAndWhiteBalance(
    LockConfigMsg config,
  ) async {
    lockCalls.add(config);
    _throwQueued(FakePanoCall.lock);
    _requireRunning();
    _locked = true;
    return lockResult;
  }

  @override
  Future<FrameMsg> captureFrame(int index, int previewLongSide) async {
    captureCalls.add(FakeCaptureCall(index, previewLongSide));
    _throwQueued(FakePanoCall.capture);
    _requireRunning();
    final dir = config!.outputDir;
    final name = index.toString().padLeft(4, '0');
    final frame = File('$dir/frames/$name.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync(fakeTexturedJpeg(frameWidth, frameHeight));
    String? previewPath;
    int? previewWidth;
    int? previewHeight;
    if (previewLongSide > 0) {
      final k = intrinsics;
      final longest = k.width > k.height ? k.width : k.height;
      final scale = previewLongSide >= longest
          ? 1.0
          : previewLongSide / longest;
      previewWidth = (k.width * scale).round();
      previewHeight = (k.height * scale).round();
      previewPath =
          (File('$dir/preview/$name.jpg')
                ..createSync(recursive: true)
                ..writeAsBytesSync(
                  fakeTexturedJpeg(previewWidth, previewHeight),
                ))
              .path;
    }
    return FrameMsg(
      index: index,
      filePath: frame.path,
      intrinsics: intrinsics,
      pose: framePose?.call(index) ?? fakeArkitPose(0),
      exposureDurationS: exposureDurationS,
      iso: iso,
      exposureLocked: _locked && lockResult.exposureLocked,
      wbGainsRgb: wbGainsRgb,
      wbLocked: _locked && lockResult.whiteBalanceLocked,
      previewPath: previewPath,
      previewWidth: previewWidth,
      previewHeight: previewHeight,
    );
  }

  @override
  Future<void> stopSession() async {
    stopCalls++;
    _throwQueued(FakePanoCall.stop);
    running = false;
    _locked = false;
  }

  void _requireRunning() {
    if (!running) {
      throw PlatformException(
        code: PanoCaptureException.sessionNotRunning,
        message: 'start a session first',
      );
    }
  }
}

/// Pose stream of the fake plugin. Broadcast, so a controller can listen
/// again after a suspend.
class FakePoseFeed {
  final StreamController<PoseMsg> _controller =
      StreamController<PoseMsg>.broadcast();

  /// The last pose added.
  PoseMsg? last;

  Stream<PoseMsg> get stream => _controller.stream;

  void add(PoseMsg pose) {
    last = pose;
    _controller.add(pose);
  }

  void addError(Object error) => _controller.addError(error);

  /// Adds each pose and yields to the event loop after each one, so
  /// listeners handle them in order (a pose replay).
  Future<void> play(Iterable<PoseMsg> poses) async {
    for (final pose in poses) {
      add(pose);
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> close() => _controller.close();
}

/// A [PanoCapture] over [api] and [feed]. Frames take the latest pose of
/// [feed] unless the test sets [FakePanoHostApi.framePose].
PanoCapture fakePanoCapture(FakePanoHostApi api, FakePoseFeed feed) {
  api.framePose ??= (_) => feed.last ?? fakeArkitPose(0);
  return PanoCapture(hostApi: api, poseStream: feed.stream);
}

final Map<(int, int), Uint8List> _jpegCache = {};

/// A decodable JPEG of [width]×[height]: a mid-grey checkerboard that passes
/// `FrameQualityGate` (sharp edges, mean luma about 0.5). Cached per size.
Uint8List fakeTexturedJpeg(int width, int height) =>
    _jpegCache.putIfAbsent((width, height), () {
      final image = img.Image(width: width, height: height);
      final longest = width > height ? width : height;
      final cell = longest ~/ 48 < 2 ? 2 : longest ~/ 48;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final dark = ((x ~/ cell) + (y ~/ cell)).isEven;
          final v = dark ? 64 : 192;
          image.setPixelRgb(x, y, v, v, v);
        }
      }
      return img.encodeJpg(image, quality: 90);
    });
