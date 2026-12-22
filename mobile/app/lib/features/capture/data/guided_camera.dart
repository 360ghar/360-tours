import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pano_capture/pano_capture.dart';

import '../domain/camera_intrinsics.dart';
import '../domain/capture_mode.dart';
import 'pano_frame_mapping.dart';

/// Start, restart and recovery must agree about both the camera grid and
/// the axes of the raw poses. No implicit switch to a different capture mode.
Future<CameraIntrinsics> openGuidedCamera(
  PanoCapture capture,
  CaptureMode mode,
  String dir,
  String platform, {
  int? expectedRotation,
}) async {
  final precise = mode == CaptureMode.precise;
  final android = platform == 'android';
  if ((android && precise) || (!android && platform != 'ios')) {
    throw const PanoCaptureException(PanoCaptureException.unsupported);
  }
  final msg = await capture.start(
    SessionConfigMsg(
      poseSource: android
          ? PoseSourceMsg.gameRotationVector
          : precise
          ? PoseSourceMsg.arkit
          : PoseSourceMsg.coremotion,
      lens: precise ? LensMsg.wide : LensMsg.ultraWide,
      outputDir: dir,
    ),
  );
  final rotation = msg.sensorOrientationDeg;
  if (android &&
      ((rotation != 90 && rotation != 270) ||
          (expectedRotation != null && rotation != expectedRotation))) {
    throw const PanoCaptureException(PanoCaptureException.unsupported);
  }
  return intrinsicsFromMsg(msg);
}

/// Native sessions can terminate without a shutter request. Treat a
/// terminal event like a suspension, including during recovery.
StreamSubscription<PoseMsg> watchCameraPoses(
  PanoCapture capture,
  void Function(PoseMsg) onPose,
  VoidCallback onLost,
) => capture.poses.listen(
  onPose,
  onError: (Object error) {
    if (error is PanoCaptureException &&
        error.code == PanoCaptureException.captureFailed) {
      onLost();
    } else {
      debugPrint('guided capture: pose error $error');
    }
  },
);
