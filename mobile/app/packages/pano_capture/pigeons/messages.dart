// Pigeon definitions for pano_capture. Regenerate after any change:
//   cd app/packages/pano_capture && dart run pigeon --input pigeons/messages.dart
// and commit all generated files.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    dartOptions: DartOptions(),
    swiftOut: 'ios/Classes/Messages.g.swift',
    swiftOptions: SwiftOptions(),
    kotlinOut:
        'android/src/main/kotlin/com/tours360/pano_capture/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.tours360.pano_capture'),
    dartPackageName: 'pano_capture',
  ),
)
/// Frame of a [PoseMsg] quaternion. `arkitCamera` is already in the capture
/// log convention; `coremotionDevice` is a raw `CMAttitude` quaternion that
/// Dart converts (`pose_conversion.dart`).
enum PoseFrameMsg { arkitCamera, coremotionDevice, androidDevice }

enum PoseSourceMsg { arkit, coremotion, gameRotationVector }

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
    this.sensorOrientationDeg,
    this.minZoomRatio,
  });

  /// ARKit world tracking and `captureHighResolutionFrame` (iOS 16+).
  bool arkitHighRes;
  bool ultraWideAvailable;
  bool motionAvailable;

  /// Why a mode is unavailable, one joined English string. For logs only:
  /// the app builds a localized reason per mode from the booleans.
  String? reason;
  DeviceMsg device;

  /// Android back sensor orientation and minimum zoom. Null on iOS.
  int? sensorOrientationDeg;
  double? minZoomRatio;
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
    this.sensorOrientationDeg,
  });

  double fx;
  double fy;
  double cx;
  double cy;
  int width;
  int height;

  /// 90 or 270 on Android. Null on iOS.
  int? sensorOrientationDeg;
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

  /// `<outputDir>/preview/%04d.jpg`: a downscale of the frame (JPEG 0.85, same
  /// sensor-native grid, no orientation tag). Null when the call asked for
  /// no preview (`previewLongSide` 0).
  String? previewPath;

  /// Pixel size of [previewPath]. Scale [intrinsics] by
  /// `previewWidth / intrinsics.width` to use K on the preview.
  int? previewWidth;
  int? previewHeight;
}

class LockConfigMsg {
  LockConfigMsg({required this.antibanding50Hz});

  /// Snap the exposure duration to a whole multiple of 10 ms (the flicker
  /// period of 50 Hz mains light) before the lock, when the format allows it.
  bool antibanding50Hz;
}

/// Result of [PanoCaptureHostApi.lockExposureAndWhiteBalance].
class LockResultMsg {
  LockResultMsg({
    required this.exposureLocked,
    required this.whiteBalanceLocked,
    required this.focusLocked,
    required this.antibanding50Hz,
    this.exposureDurationS,
    this.iso,
    this.note,
  });

  bool exposureLocked;
  bool whiteBalanceLocked;
  bool focusLocked;

  /// True only when the 50 Hz snap was applied.
  bool antibanding50Hz;

  /// The locked exposure duration (the snapped target when the snap was
  /// applied).
  double? exposureDurationS;

  /// The locked ISO (the compensated target when the snap was applied).
  double? iso;

  /// Why the snap was not applied, and on iOS 27+ whether the device lists
  /// the `flicker` exposure signal. English, for logs and the Capture lab.
  String? note;
}

enum HeadingFrameMsg { trueNorthNwu, magneticEnu }

class MapAnchorRequestMsg {
  MapAnchorRequestMsg({required this.timeoutMs, required this.wantLocation});
  int timeoutMs;
  bool wantLocation;
}

/// One optional GPS fix and a device-to-north attitude, taken before AR.
/// The monotonic timestamp belongs to the attitude, not to the GPS callback.
class MapAnchorMsg {
  MapAnchorMsg({
    this.qw,
    this.qx,
    this.qy,
    this.qz,
    this.attitudeTimestampS,
    this.headingFrame,
    this.declinationDeg,
    this.headingAccuracyDeg,
    this.latitude,
    this.longitude,
    this.altitudeM,
    this.accuracyM,
  });
  double? qw;
  double? qx;
  double? qy;
  double? qz;
  double? attitudeTimestampS;
  HeadingFrameMsg? headingFrame;
  double? declinationDeg;
  double? headingAccuracyDeg;
  double? latitude;
  double? longitude;
  double? altitudeM;
  double? accuracyM;
}

@HostApi()
abstract class PanoCaptureHostApi {
  @async
  CapabilityMsg checkCapability();

  @async
  MapAnchorMsg readMapAnchor(MapAnchorRequestMsg request);

  /// Returns the intrinsics of the frames [captureFrame] will write.
  @async
  IntrinsicsMsg startSession(SessionConfigMsg config);

  /// Locks exposure, white balance and focus. With
  /// [LockConfigMsg.antibanding50Hz] it first tries the 50 Hz snap.
  @async
  LockResultMsg lockExposureAndWhiteBalance(LockConfigMsg config);

  /// Writes `<outputDir>/frames/%04d.jpg` for [index]. When
  /// [previewLongSide] > 0 it also writes `<outputDir>/preview/%04d.jpg`
  /// with that long side (never larger than the frame). 0 = no preview.
  @async
  FrameMsg captureFrame(int index, int previewLongSide);

  @async
  void stopSession();
}

@EventChannelApi()
abstract class PanoCaptureEventApi {
  /// Live pose, at most 30 Hz.
  PoseMsg poseUpdates();
}
