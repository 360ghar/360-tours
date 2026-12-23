/// Pose-tagged still capture for 360 Tours (WS1 M1.0 Capture lab, M1.1
/// guided capture).
///
/// Two iOS modes, picked by [SessionConfigMsg]:
/// - A: ARKit world tracking + main lens + `captureHighResolutionFrame`
///   (iOS 16+). Poses come in the capture log convention.
/// - B: ultra-wide lens (AVFoundation) + CoreMotion `.xArbitraryZVertical`.
///   Poses are raw device attitudes; convert them in Dart.
///
/// Android supports B with CameraX and the game rotation vector sensor.
/// Native code writes JPEG frames to `<outputDir>/frames/%04d.jpg` (and,
/// on request, previews to `<outputDir>/preview/%04d.jpg`) and returns
/// metadata; Dart builds `session.json`. [PanoCapturePreview] shows the live
/// camera of the running session. ARKit does not run in the simulator:
/// inject a fake [PanoCaptureHostApi] and pose stream in tests.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'src/messages.g.dart';

export 'src/ar_core.dart';
export 'src/messages.g.dart'
    show
        CapabilityMsg,
        DeviceMsg,
        FrameMsg,
        HeadingFrameMsg,
        IntrinsicsMsg,
        LensMsg,
        LockConfigMsg,
        LockResultMsg,
        MapAnchorMsg,
        MapAnchorRequestMsg,
        PanoCaptureHostApi,
        PoseFrameMsg,
        PoseMsg,
        PoseSourceMsg,
        SessionConfigMsg;

/// A platform error from the plugin. [code] is one of the `PanoCaptureException`
/// code constants.
class PanoCaptureException implements Exception {
  /// The requested mode or lens is not available on this device.
  static const String unsupported = 'unsupported';

  /// The user refused camera (or motion) access.
  static const String permissionDenied = 'permission_denied';

  /// A call needs a running session.
  static const String sessionNotRunning = 'session_not_running';

  /// The shutter or the JPEG write failed.
  static const String captureFailed = 'capture_failed';

  final String code;
  final String? message;

  const PanoCaptureException(this.code, [this.message]);

  @override
  String toString() =>
      'PanoCaptureException($code${message == null ? '' : ': $message'})';
}

/// Facade over the generated Pigeon API. Platform errors surface as
/// [PanoCaptureException].
class PanoCapture {
  PanoCapture({PanoCaptureHostApi? hostApi, Stream<PoseMsg>? poseStream})
    : _api = hostApi ?? PanoCaptureHostApi(),
      _poseSource = poseStream == null ? poseUpdates : (() => poseStream);

  final PanoCaptureHostApi _api;
  final Stream<PoseMsg> Function() _poseSource;

  /// Live pose while a session runs, at most 30 Hz.
  Stream<PoseMsg> get poses => _poseSource().transform(
    StreamTransformer<PoseMsg, PoseMsg>.fromHandlers(
      handleError: (error, stackTrace, sink) =>
          sink.addError(_translate(error), stackTrace),
    ),
  );

  Future<CapabilityMsg> capability() => _guard(_api.checkCapability);

  /// Read once, before any AR or camera session is opened.
  Future<MapAnchorMsg> readMapAnchor(MapAnchorRequestMsg request) =>
      _guard(() => _api.readMapAnchor(request));

  /// Starts a session; returns the intrinsics of the frames [capture] writes.
  Future<IntrinsicsMsg> start(SessionConfigMsg config) =>
      _guard(() => _api.startSession(config));

  /// Locks exposure, white balance and focus at their current values. With
  /// [antibanding50Hz] the plugin first snaps the exposure duration to a
  /// whole multiple of 10 ms when the camera format allows it;
  /// [LockResultMsg.antibanding50Hz] tells whether it did.
  Future<LockResultMsg> lock({bool antibanding50Hz = true}) => _guard(
    () => _api.lockExposureAndWhiteBalance(
      LockConfigMsg(antibanding50Hz: antibanding50Hz),
    ),
  );

  /// Takes one still and writes `frames/%04d.jpg` for [index]. When
  /// [previewLongSide] > 0 it also writes `preview/%04d.jpg` with that long
  /// side ([FrameMsg.previewPath]).
  Future<FrameMsg> capture(int index, {int previewLongSide = 0}) =>
      _guard(() => _api.captureFrame(index, previewLongSide));

  Future<void> stop() => _guard(_api.stopSession);

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } catch (error) {
      throw _translate(error);
    }
  }

  static Object _translate(Object error) => error is PlatformException
      ? PanoCaptureException(error.code, error.message)
      : error;
}

/// Platform view type of the live camera preview (`PreviewViewFactory.swift`).
const String kPanoCapturePreviewViewType = 'pano_capture/preview';

/// Live camera preview of the running session: an `ARSCNView` in mode A, an
/// `AVCaptureVideoPreviewLayer` in mode B, both aspect fill. It shows black
/// until a session starts and after it stops. Android uses CameraX. Other platforms show black.
class PanoCapturePreview extends StatelessWidget {
  const PanoCapturePreview({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return const UiKitView(viewType: kPanoCapturePreviewViewType);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return const AndroidView(viewType: kPanoCapturePreviewViewType);
    }
    return const ColoredBox(color: Color(0xFF000000));
  }
}
