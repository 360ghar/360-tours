import 'dart:convert';
import 'dart:math' as math;

import 'capture_log_enums.dart';
import 'pose_conversion.dart';

export 'capture_log_enums.dart';

/// Capture log v1 (`tours360.capture-log/1`): the per-session record the
/// Capture lab writes next to its JPEG frames. The backend replay harness
/// (`360ghar-backend/scripts/replay_capture.py`) reads it.
///
/// Contract: `360-tours/docs/capture-log-v1.md`. The encoder must produce the
/// golden `docs/capture-log-v1.example.json` byte for byte (see
/// `test/capture_log_test.dart`), so keep field order and number types:
/// [double] fields always encode with a decimal point (`0.0`), [int] fields
/// never do.
///
/// [decodeCaptureLog] reads every value the contract lists (also the
/// backend's `synthetic` captures) and throws [FormatException] on any other
/// value, a missing field or a wrong type. It ignores `distortion`, which is
/// reserved; the encoder always writes null.
const String kCaptureLogSchema = 'tours360.capture-log/1';

/// The contract tolerance of `|orientation_quat| − 1`.
const double kQuatNormTolerance = 1e-3;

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

  factory CaptureLogDevice.fromJson(Map<String, dynamic> j) => CaptureLogDevice(
    platform: _req<String>(j, 'platform'),
    model: _req<String>(j, 'model'),
    osVersion: _req<String>(j, 'os_version'),
    appVersion: _req<String>(j, 'app_version'),
  );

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

  factory CaptureLogTarget.fromJson(Map<String, dynamic> j) => CaptureLogTarget(
    index: _req<int>(j, 'index'),
    yawDeg: _dbl(j, 'yaw_deg'),
    pitchDeg: _dbl(j, 'pitch_deg'),
  );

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

  factory CaptureLogIntrinsics.fromJson(Map<String, dynamic> j) =>
      CaptureLogIntrinsics(
        fx: _dbl(j, 'fx'),
        fy: _dbl(j, 'fy'),
        cx: _dbl(j, 'cx'),
        cy: _dbl(j, 'cy'),
      );

  Map<String, Object?> toJson() => {'fx': fx, 'fy': fy, 'cx': cx, 'cy': cy};
}

class CaptureLogPosition {
  final double x;
  final double y;
  final double z;

  const CaptureLogPosition({required this.x, required this.y, required this.z});

  factory CaptureLogPosition.fromJson(Map<String, dynamic> j) =>
      CaptureLogPosition(x: _dbl(j, 'x'), y: _dbl(j, 'y'), z: _dbl(j, 'z'));

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'z': z};
}

class CaptureLogPose {
  /// Camera-to-world, log convention (see `pose_conversion.dart`).
  final Quat orientation;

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

  /// Throws [FormatException] also for a quaternion that is not a unit
  /// quaternion within the contract tolerance ([kQuatNormTolerance]).
  factory CaptureLogPose.fromJson(Map<String, dynamic> j) {
    final q = _obj(j, 'orientation_quat');
    final position = _optObj(j, 'position_m');
    final orientation = Quat(
      w: _dbl(q, 'w'),
      x: _dbl(q, 'x'),
      y: _dbl(q, 'y'),
      z: _dbl(q, 'z'),
    );
    final norm = math.sqrt(
      orientation.w * orientation.w +
          orientation.x * orientation.x +
          orientation.y * orientation.y +
          orientation.z * orientation.z,
    );
    if (!((norm - 1).abs() <= kQuatNormTolerance)) {
      throw const FormatException(
        'capture log: orientation_quat is not a unit quaternion',
      );
    }
    return CaptureLogPose(
      orientation: orientation,
      position: position == null ? null : CaptureLogPosition.fromJson(position),
      trackingQuality: TrackingQuality.fromWire(
        _req<String>(j, 'tracking_quality'),
      ),
      trackingBackend: TrackingBackend.fromWire(
        _req<String>(j, 'tracking_backend'),
      ),
    );
  }

  Map<String, Object?> toJson() => {
    'orientation_quat': {
      'w': orientation.w,
      'x': orientation.x,
      'y': orientation.y,
      'z': orientation.z,
    },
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

  factory CaptureLogExposure.fromJson(Map<String, dynamic> j) =>
      CaptureLogExposure(
        durationS: _dbl(j, 'duration_s'),
        iso: _dbl(j, 'iso'),
        locked: _req<bool>(j, 'locked'),
      );

  Map<String, Object?> toJson() => {
    'duration_s': durationS,
    'iso': iso,
    'locked': locked,
  };
}

class CaptureLogWhiteBalance {
  /// Red, green, blue gains.
  final List<double> gainsRgb;
  final bool locked;

  const CaptureLogWhiteBalance({required this.gainsRgb, required this.locked});

  factory CaptureLogWhiteBalance.fromJson(Map<String, dynamic> j) {
    final gains = _req<List<dynamic>>(j, 'gains_rgb');
    if (gains.length != 3 || gains.any((g) => g is! num)) {
      throw const FormatException('capture log: gains_rgb needs 3 numbers');
    }
    return CaptureLogWhiteBalance(
      gainsRgb: [for (final g in gains) (g as num).toDouble()],
      locked: _req<bool>(j, 'locked'),
    );
  }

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

  factory CaptureLogFrame.fromJson(Map<String, dynamic> j) {
    final resolution = _req<List<dynamic>>(j, 'resolution');
    if (resolution.length != 2 || resolution.any((v) => v is! int)) {
      throw const FormatException('capture log: resolution needs 2 ints');
    }
    final target = _optObj(j, 'target');
    final exposure = _optObj(j, 'exposure');
    final whiteBalance = _optObj(j, 'white_balance');
    return CaptureLogFrame(
      index: _req<int>(j, 'index'),
      file: _req<String>(j, 'file'),
      target: target == null ? null : CaptureLogTarget.fromJson(target),
      timestampS: _dbl(j, 'timestamp_s'),
      width: resolution[0] as int,
      height: resolution[1] as int,
      intrinsics: CaptureLogIntrinsics.fromJson(_obj(j, 'intrinsics')),
      pose: CaptureLogPose.fromJson(_obj(j, 'pose')),
      exposure: exposure == null ? null : CaptureLogExposure.fromJson(exposure),
      whiteBalance: whiteBalance == null
          ? null
          : CaptureLogWhiteBalance.fromJson(whiteBalance),
    );
  }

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

  /// Throws [FormatException] for another schema id, an unknown enum
  /// value, a missing field or a wrong type.
  factory CaptureLog.fromJson(Map<String, dynamic> j) {
    final schema = j['schema'];
    if (schema != kCaptureLogSchema) {
      throw FormatException('capture log: schema must be $kCaptureLogSchema');
    }
    final createdAt = DateTime.tryParse(_req<String>(j, 'created_at'));
    if (createdAt == null) {
      throw const FormatException('capture log: created_at is not a date');
    }
    final frames = _req<List<dynamic>>(j, 'frames');
    return CaptureLog(
      sessionId: _req<String>(j, 'session_id'),
      createdAt: createdAt,
      mode: CaptureLogMode.fromWire(_req<String>(j, 'mode')),
      device: CaptureLogDevice.fromJson(_obj(j, 'device')),
      frames: [
        for (final f in frames)
          if (f is Map)
            CaptureLogFrame.fromJson(Map<String, dynamic>.from(f))
          else
            throw const FormatException(
              'capture log: a frame is not an object',
            ),
      ],
    );
  }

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

/// Reads `session.json` text. Throws [FormatException] (see [CaptureLog]).
CaptureLog decodeCaptureLog(String json) {
  final decoded = jsonDecode(json);
  if (decoded is! Map) {
    throw const FormatException('capture log: top level is not an object');
  }
  return CaptureLog.fromJson(Map<String, dynamic>.from(decoded));
}

T _req<T>(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v is T) return v;
  throw FormatException('capture log: "$key" is missing or not a $T');
}

double _dbl(Map<String, dynamic> j, String key) => _req<num>(j, key).toDouble();

Map<String, dynamic> _obj(Map<String, dynamic> j, String key) =>
    Map<String, dynamic>.from(_req<Map<dynamic, dynamic>>(j, key));

/// A nullable object: the key must be present (the contract writes `null`
/// explicitly; the backend model also requires the key).
Map<String, dynamic>? _optObj(Map<String, dynamic> j, String key) {
  if (!j.containsKey(key)) {
    throw FormatException('capture log: "$key" is missing');
  }
  return j[key] == null ? null : _obj(j, key);
}

String _isoSeconds(DateTime t) {
  final u = t.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}'
      'T${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
}
