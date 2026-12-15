/// Pose-tagged still capture for the 360 Tours Capture lab (WS1 M1.0).
///
/// Two iOS modes, picked by [SessionConfigMsg]:
/// - A: ARKit world tracking + main lens + `captureHighResolutionFrame`
///   (iOS 16+). Poses come in the capture log convention.
/// - B: ultra-wide lens (AVFoundation) + CoreMotion `.xArbitraryZVertical`.
///   Poses are raw device attitudes; convert them in Dart.
///
/// Native code writes JPEG frames to `<outputDir>/frames/%04d.jpg` and
/// returns metadata; Dart builds `session.json`. ARKit does not run in the
/// simulator: inject a fake [PanoCaptureHostApi] and pose stream in tests.
library;

import 'dart:async';

import 'package:flutter/services.dart';

import 'src/messages.g.dart';

export 'src/messages.g.dart'
    show
        CapabilityMsg,
        DeviceMsg,
        FrameMsg,
        IntrinsicsMsg,
        LensMsg,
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

  /// Starts a session; returns the intrinsics of the frames [capture] writes.
  Future<IntrinsicsMsg> start(SessionConfigMsg config) =>
      _guard(() => _api.startSession(config));

  /// Locks exposure and white balance at their current values.
  Future<void> lock() => _guard(_api.lockExposureAndWhiteBalance);

  /// Takes one still and writes `frames/%04d.jpg` for [index].
  Future<FrameMsg> capture(int index) => _guard(() => _api.captureFrame(index));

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
