import 'dart:math' as math;

import 'pose_conversion.dart';

/// The frame in which the device attitude was measured.
enum HeadingFrame {
  trueNorthNwu('true_north_nwu'),
  magneticEnu('magnetic_enu');

  const HeadingFrame(this.wire);
  final String wire;
}

double _wrap(double degrees) {
  final wrapped = degrees % 360;
  // Rounding a tiny negative angle can produce exactly 360.
  return wrapped == 360 ? 0 : wrapped;
}

/// Back-camera bearing in clockwise degrees from true north. Declination
/// is positive east of true north. No roll or screen rotation enters the
/// calculation because the camera points along device -z.
double? cameraBearingDeg(
  Quat deviceToRef,
  HeadingFrame frame, {
  double declinationDeg = 0,
}) {
  if (!declinationDeg.isFinite) return null;
  final m = deviceToRef.normalized.toMatrix();
  final x = -m[2], y = -m[5], z = -m[8];
  if (!x.isFinite ||
      !y.isFinite ||
      !z.isFinite ||
      z.abs() > math.sqrt(0.75) ||
      x * x + y * y < 1e-12) {
    return null;
  }
  final radians = switch (frame) {
    HeadingFrame.trueNorthNwu => math.atan2(-y, x),
    HeadingFrame.magneticEnu => math.atan2(x, y),
  };
  return _wrap(radians * 180 / math.pi + declinationDeg);
}

/// App yaw zero, in clockwise degrees from true north.
double? headingAtYawOrigin({
  required double bearingDeg,
  required double rawYawAtReadDeg,
  required double yawOriginRawDeg,
}) {
  final degrees = bearingDeg + (yawOriginRawDeg - rawYawAtReadDeg);
  return degrees.isFinite ? _wrap(degrees) : null;
}

/// Private per-session sidecar. A missing fix and a missing heading are
/// independent. A reader never invents an origin or substitutes zero.
class MapAnchor {
  const MapAnchor({
    required this.readAt,
    this.latitude,
    this.longitude,
    this.altitudeM,
    this.accuracyM,
    this.headingDeg,
    this.headingAccuracyDeg,
    this.headingFrame,
  });

  static const schema = 'tours360.map-anchor/1';
  final DateTime readAt;
  final double? latitude, longitude, altitudeM, accuracyM;
  final double? headingDeg, headingAccuracyDeg;
  final HeadingFrame? headingFrame;

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'latitude': latitude,
    'longitude': longitude,
    'altitude_m': altitudeM,
    'accuracy_m': accuracyM,
    'heading_deg': headingDeg,
    'heading_accuracy_deg': headingAccuracyDeg,
    'heading_frame': headingFrame?.wire,
    'read_at': readAt.toUtc().toIso8601String(),
  };

  factory MapAnchor.fromJson(Map<String, dynamic> json) {
    double? number(String key, [double? min, double? max]) {
      final value = json[key];
      if (value == null) return null;
      if (value is! num ||
          !value.isFinite ||
          (min != null && value < min) ||
          (max != null && value > max)) {
        throw FormatException('Invalid map anchor $key');
      }
      return value.toDouble();
    }

    final timestamp = json['read_at'];
    final at = timestamp is String ? DateTime.tryParse(timestamp) : null;
    if (json['schema'] != schema || at == null || !at.isUtc) {
      throw const FormatException('Invalid map anchor schema or time');
    }
    final lat = number('latitude', -90, 90),
        lng = number('longitude', -180, 180);
    final altitude = number('altitude_m'), accuracy = number('accuracy_m', 0);
    final heading = number('heading_deg', 0, 360),
        error = number('heading_accuracy_deg', 0, 180);
    final frame = switch (json['heading_frame']) {
      null => null,
      'true_north_nwu' => HeadingFrame.trueNorthNwu,
      'magnetic_enu' => HeadingFrame.magneticEnu,
      _ => throw const FormatException('Invalid heading frame'),
    };
    if ((lat == null) != (lng == null) ||
        (lat == null && (altitude != null || accuracy != null)) ||
        (heading == null) != (frame == null) ||
        heading == 360 ||
        (heading == null && error != null)) {
      throw const FormatException('Incomplete map anchor');
    }
    return MapAnchor(
      readAt: at,
      latitude: lat,
      longitude: lng,
      altitudeM: altitude,
      accuracyM: accuracy,
      headingDeg: heading,
      headingAccuracyDeg: error,
      headingFrame: frame,
    );
  }
}
