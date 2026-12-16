/// Enum values of capture log v1 (`docs/capture-log-v1.md`). Each
/// `fromWire` throws [FormatException] for a value the contract does not
/// list. `capture_log.dart` exports this file.
library;

/// Capture method recorded in `mode`.
enum CaptureLogMode {
  arkitMain('arkit_main'),
  motionUltrawide('motion_ultrawide'),
  tripodReference('tripod_reference'),

  /// Backend synthetic captures (`make_synthetic_capture.py`).
  synthetic('synthetic');

  const CaptureLogMode(this.wire);
  final String wire;

  static CaptureLogMode fromWire(String wire) =>
      _byWire(values, wire, (v) => v.wire, 'mode');
}

/// Pose tracking state at the shutter.
enum TrackingQuality {
  good('good'),
  limited('limited'),
  unavailable('unavailable');

  const TrackingQuality(this.wire);
  final String wire;

  static TrackingQuality fromWire(String wire) =>
      _byWire(values, wire, (v) => v.wire, 'tracking_quality');
}

/// Source of a frame's pose.
enum TrackingBackend {
  arkit('arkit'),
  coremotion('coremotion'),
  gameRotationVector('game_rotation_vector'),

  /// Backend synthetic captures.
  synthetic('synthetic');

  const TrackingBackend(this.wire);
  final String wire;

  static TrackingBackend fromWire(String wire) =>
      _byWire(values, wire, (v) => v.wire, 'tracking_backend');
}

T _byWire<T>(
  List<T> values,
  String wire,
  String Function(T) wireOf,
  String field,
) {
  for (final v in values) {
    if (wireOf(v) == wire) return v;
  }
  throw FormatException('capture log: unknown $field "$wire"');
}
