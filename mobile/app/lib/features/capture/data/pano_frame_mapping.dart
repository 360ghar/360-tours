import 'dart:math' as math;

import 'package:pano_capture/pano_capture.dart';

import '../domain/android_pose.dart';
import '../domain/camera_intrinsics.dart';
import '../domain/capture_log.dart';
import '../domain/capture_targets.dart';
import '../domain/pose_conversion.dart';

/// Boundary mapping from `pano_capture` plugin messages to capture log v1.

/// Log-convention orientation of a plugin pose (CoreMotion is converted).
Quat logQuatOf(PoseMsg pose, {int? sensorOrientationDeg}) {
  final q = Quat(w: pose.qw, x: pose.qx, y: pose.qy, z: pose.qz).normalized;
  return switch (pose.frame) {
    PoseFrameMsg.arkitCamera => logPoseFromArkit(q),
    PoseFrameMsg.coremotionDevice => logPoseFromCoreMotion(q),
    PoseFrameMsg.androidDevice => logQuatFromAndroid(
      q,
      sensorOrientationDeg ??
          (throw const FormatException('Missing Android sensor orientation')),
    ),
  };
}

/// Domain intrinsics of a plugin K message.
CameraIntrinsics intrinsicsFromMsg(IntrinsicsMsg k) => CameraIntrinsics(
  fx: k.fx,
  fy: k.fy,
  cx: k.cx,
  cy: k.cy,
  sensorOrientationDeg: k.sensorOrientationDeg,
  width: k.width,
  height: k.height,
);

/// Planner profile for a portrait hold of the sensor-native (landscape)
/// frame: the short image side is horizontal on screen.
CameraProfile labCameraProfile(IntrinsicsMsg k, String name) =>
    CameraProfile.fromIntrinsics(intrinsicsFromMsg(k), name: name);

CaptureLogDevice deviceFromMsg(DeviceMsg device) => CaptureLogDevice(
  platform: device.platform,
  model: device.model,
  osVersion: device.osVersion,
  appVersion: device.appVersion,
);

TrackingQuality _quality(String wire) => TrackingQuality.values.firstWhere(
  (q) => q.wire == wire,
  orElse: () => TrackingQuality.unavailable,
);

/// One log frame from a plugin frame. [clockOriginS] is the platform time of
/// the session start; frame times are relative to it and never negative.
CaptureLogFrame frameFromMsg(
  FrameMsg msg, {
  required int index,
  required CaptureLogTarget? target,
  required double clockOriginS,
}) {
  final pose = msg.pose;
  final hasPosition = pose.px != null && pose.py != null && pose.pz != null;
  final duration = msg.exposureDurationS;
  final iso = msg.iso;
  final gains = msg.wbGainsRgb;
  return CaptureLogFrame(
    index: index,
    file: CaptureLogFrame.fileForIndex(index),
    target: target,
    timestampS: math.max(0, pose.timestampS - clockOriginS),
    width: msg.intrinsics.width,
    height: msg.intrinsics.height,
    intrinsics: CaptureLogIntrinsics(
      fx: msg.intrinsics.fx,
      fy: msg.intrinsics.fy,
      cx: msg.intrinsics.cx,
      cy: msg.intrinsics.cy,
    ),
    pose: CaptureLogPose(
      orientation: logQuatOf(
        pose,
        sensorOrientationDeg: msg.intrinsics.sensorOrientationDeg,
      ),
      position: hasPosition
          ? CaptureLogPosition(x: pose.px!, y: pose.py!, z: pose.pz!)
          : null,
      trackingQuality: _quality(pose.trackingQuality),
      trackingBackend: switch (pose.frame) {
        PoseFrameMsg.arkitCamera => TrackingBackend.arkit,
        PoseFrameMsg.coremotionDevice => TrackingBackend.coremotion,
        PoseFrameMsg.androidDevice => TrackingBackend.gameRotationVector,
      },
    ),
    // The contract needs both values and both > 0; otherwise write null.
    exposure: duration != null && duration > 0 && iso != null && iso > 0
        ? CaptureLogExposure(
            durationS: duration,
            iso: iso,
            locked: msg.exposureLocked,
          )
        : null,
    whiteBalance: gains != null && gains.length == 3
        ? CaptureLogWhiteBalance(gainsRgb: gains, locked: msg.wbLocked)
        : null,
  );
}
