// Pigeon definitions for pano_capture. Regenerate after any change:
//   cd app/packages/pano_capture && dart run pigeon --input pigeons/messages.dart
// and commit both generated files.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    dartOptions: DartOptions(),
    swiftOut: 'ios/Classes/Messages.g.swift',
    swiftOptions: SwiftOptions(),
    dartPackageName: 'pano_capture',
  ),
)
/// Frame of a [PoseMsg] quaternion. `arkitCamera` is already in the capture
/// log convention; `coremotionDevice` is a raw `CMAttitude` quaternion that
/// Dart converts (`pose_conversion.dart`).
enum PoseFrameMsg { arkitCamera, coremotionDevice }

enum PoseSourceMsg { arkit, coremotion }

enum LensMsg { wide, ultraWide }

/// Device fields of capture log v1 (`device`).
class DeviceMsg {
  DeviceMsg({
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.appVersion,
  });

  /// `ios` or `android`.
  String platform;

  /// Machine identifier, for example `iPhone16,1`.
  String model;
  String osVersion;

  /// `<short version>+<build>`, for example `1.0.0+1`.
  String appVersion;
}

class CapabilityMsg {
  CapabilityMsg({
    required this.arkitHighRes,
    required this.ultraWideAvailable,
    required this.motionAvailable,
    this.reason,
    required this.device,
  });

  /// ARKit world tracking and `captureHighResolutionFrame` (iOS 16+).
  bool arkitHighRes;
  bool ultraWideAvailable;
  bool motionAvailable;

  /// Why a mode is unavailable, for the UI.
  String? reason;
  DeviceMsg device;
}

class SessionConfigMsg {
  SessionConfigMsg({
    required this.poseSource,
    required this.lens,
    required this.outputDir,
  });

  PoseSourceMsg poseSource;
  LensMsg lens;

  /// Absolute session folder; frames go to `<outputDir>/frames/%04d.jpg`.
  String outputDir;
}

/// Pinhole intrinsics in pixels of the stored (sensor-native) image.
class IntrinsicsMsg {
  IntrinsicsMsg({
    required this.fx,
    required this.fy,
    required this.cx,
    required this.cy,
    required this.width,
    required this.height,
  });

  double fx;
  double fy;
  double cx;
  double cy;
  int width;
  int height;
}

class PoseMsg {
  PoseMsg({
    required this.qw,
    required this.qx,
    required this.qy,
    required this.qz,
    this.px,
    this.py,
    this.pz,
    required this.frame,
    required this.trackingQuality,
    required this.timestampS,
  });

  double qw;
  double qx;
  double qy;
  double qz;

  /// Metres; ARKit only.
  double? px;
  double? py;
  double? pz;
  PoseFrameMsg frame;

  /// `good | limited | unavailable`.
  String trackingQuality;

  /// Seconds on the platform's monotonic clock.
  double timestampS;
}

class FrameMsg {
  FrameMsg({
    required this.index,
    required this.filePath,
    required this.intrinsics,
    required this.pose,
    this.exposureDurationS,
    this.iso,
    required this.exposureLocked,
    this.wbGainsRgb,
    required this.wbLocked,
  });

  int index;
  String filePath;
  IntrinsicsMsg intrinsics;
  PoseMsg pose;
  double? exposureDurationS;
  double? iso;
  bool exposureLocked;
  List<double>? wbGainsRgb;
  bool wbLocked;
}

@HostApi()
abstract class PanoCaptureHostApi {
  CapabilityMsg checkCapability();

  /// Returns the intrinsics of the frames [captureFrame] will write.
  @async
  IntrinsicsMsg startSession(SessionConfigMsg config);

  @async
  void lockExposureAndWhiteBalance();

  /// Writes `<outputDir>/frames/%04d.jpg` for [index].
  @async
  FrameMsg captureFrame(int index);

  @async
  void stopSession();
}

@EventChannelApi()
abstract class PanoCaptureEventApi {
  /// Live pose, at most 30 Hz.
  PoseMsg poseUpdates();
}
