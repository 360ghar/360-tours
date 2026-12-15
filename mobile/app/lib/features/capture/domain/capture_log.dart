import 'dart:convert';

/// Capture log v1 (`tours360.capture-log/1`): the per-session record the
/// Capture lab writes next to its JPEG frames. The backend replay harness
/// (`360ghar-backend/scripts/replay_capture.py`) reads it.
///
/// Contract: `360-tours/docs/capture-log-v1.md`. The encoder must produce the
/// golden `docs/capture-log-v1.example.json` byte for byte (see
/// `test/capture_log_test.dart`), so keep field order and number types:
/// [double] fields always encode with a decimal point (`0.0`), [int] fields
/// never do.
const String kCaptureLogSchema = 'tours360.capture-log/1';

/// Capture method recorded in `mode`.
enum CaptureLogMode {
  arkitMain('arkit_main'),
  motionUltrawide('motion_ultrawide'),
  tripodReference('tripod_reference');

  const CaptureLogMode(this.wire);
  final String wire;
}

/// Pose tracking state at the shutter.
enum TrackingQuality {
  good('good'),
  limited('limited'),
  unavailable('unavailable');

  const TrackingQuality(this.wire);
  final String wire;
}

/// Source of a frame's pose.
enum TrackingBackend {
  arkit('arkit'),
  coremotion('coremotion'),
  gameRotationVector('game_rotation_vector');

  const TrackingBackend(this.wire);
  final String wire;
}

class CaptureLogDevice {
  final String platform;
  final String model;
  final String osVersion;
  final String appVersion;

  const CaptureLogDevice({
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.appVersion,
  });

  Map<String, Object?> toJson() => {
        'platform': platform,
        'model': model,
        'os_version': osVersion,
        'app_version': appVersion,
      };
}

/// The planned shot this frame answers (`null` for an unplanned frame).
class CaptureLogTarget {
  final int index;
  final double yawDeg;
  final double pitchDeg;

  const CaptureLogTarget({
    required this.index,
    required this.yawDeg,
    required this.pitchDeg,
  });

  Map<String, Object?> toJson() => {
        'index': index,
        'yaw_deg': yawDeg,
        'pitch_deg': pitchDeg,
      };
}

/// Pinhole intrinsics in pixels of the stored image.
class CaptureLogIntrinsics {
  final double fx;
  final double fy;
  final double cx;
  final double cy;

  const CaptureLogIntrinsics({
    required this.fx,
    required this.fy,
    required this.cx,
    required this.cy,
  });

  Map<String, Object?> toJson() => {'fx': fx, 'fy': fy, 'cx': cx, 'cy': cy};
}

/// Unit quaternion `{w, x, y, z}`, camera-to-world, log convention (ARKit
/// camera axes: x right, y up, looks along -z; world y up).
class CaptureLogQuat {
  final double w;
  final double x;
  final double y;
  final double z;

  const CaptureLogQuat({
    required this.w,
    required this.x,
    required this.y,
    required this.z,
  });

  Map<String, Object?> toJson() => {'w': w, 'x': x, 'y': y, 'z': z};
}

class CaptureLogPosition {
  final double x;
  final double y;
  final double z;

  const CaptureLogPosition({required this.x, required this.y, required this.z});

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'z': z};
}

class CaptureLogPose {
  final CaptureLogQuat orientation;

  /// Metres in the session's world frame; `null` without 6-DoF tracking.
  final CaptureLogPosition? position;
  final TrackingQuality trackingQuality;
  final TrackingBackend trackingBackend;

  const CaptureLogPose({
    required this.orientation,
    required this.position,
    required this.trackingQuality,
    required this.trackingBackend,
  });

  Map<String, Object?> toJson() => {
        'orientation_quat': orientation.toJson(),
        'position_m': position?.toJson(),
        'tracking_quality': trackingQuality.wire,
        'tracking_backend': trackingBackend.wire,
      };
}

class CaptureLogExposure {
  final double durationS;
  final double iso;
  final bool locked;

  const CaptureLogExposure({
    required this.durationS,
    required this.iso,
    required this.locked,
  });

  Map<String, Object?> toJson() =>
      {'duration_s': durationS, 'iso': iso, 'locked': locked};
}

class CaptureLogWhiteBalance {
  /// Red, green, blue gains.
  final List<double> gainsRgb;
  final bool locked;

  const CaptureLogWhiteBalance({required this.gainsRgb, required this.locked});

  Map<String, Object?> toJson() => {'gains_rgb': gainsRgb, 'locked': locked};
}

class CaptureLogFrame {
  final int index;

  /// Path relative to the session folder, for example `frames/0000.jpg`.
  final String file;
  final CaptureLogTarget? target;

  /// Seconds since the session started.
  final double timestampS;

  /// Stored image size in pixels, sensor-native (EXIF orientation 1).
  final int width;
  final int height;
  final CaptureLogIntrinsics intrinsics;
  final CaptureLogPose pose;
  final CaptureLogExposure? exposure;
  final CaptureLogWhiteBalance? whiteBalance;

  const CaptureLogFrame({
    required this.index,
    required this.file,
    required this.target,
    required this.timestampS,
    required this.width,
    required this.height,
    required this.intrinsics,
    required this.pose,
    required this.exposure,
    required this.whiteBalance,
  });

  /// `frames/%04d.jpg` for [index].
  static String fileForIndex(int index) =>
      'frames/${index.toString().padLeft(4, '0')}.jpg';

  Map<String, Object?> toJson() => {
        'index': index,
        'file': file,
        'target': target?.toJson(),
        'timestamp_s': timestampS,
        'resolution': [width, height],
        'intrinsics': intrinsics.toJson(),
        // Reserved for a lens-distortion table (M1.3); M1.0 always writes null.
        'distortion': null,
        'pose': pose.toJson(),
        'exposure': exposure?.toJson(),
        'white_balance': whiteBalance?.toJson(),
      };
}

class CaptureLog {
  final String sessionId;

  /// UTC; encoded as ISO 8601 with whole seconds and a `Z` suffix.
  final DateTime createdAt;
  final CaptureLogMode mode;
  final CaptureLogDevice device;
  final List<CaptureLogFrame> frames;

  const CaptureLog({
    required this.sessionId,
    required this.createdAt,
    required this.mode,
    required this.device,
    required this.frames,
  });

  Map<String, Object?> toJson() => {
        'schema': kCaptureLogSchema,
        'session_id': sessionId,
        'created_at': _isoSeconds(createdAt),
        'mode': mode.wire,
        'device': device.toJson(),
        'frames': [for (final f in frames) f.toJson()],
      };
}

/// The exact bytes of `session.json`: 2-space indent and a trailing newline.
String encodeCaptureLog(CaptureLog log) =>
    '${const JsonEncoder.withIndent('  ').convert(log.toJson())}\n';

String _isoSeconds(DateTime t) {
  final u = t.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}'
      'T${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
}
