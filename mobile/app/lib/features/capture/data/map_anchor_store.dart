import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:pano_capture/pano_capture.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/capture_paths.dart';
import '../domain/capture_mode.dart';
import '../domain/guided_session.dart';
import '../domain/map_anchor.dart';
import '../domain/pose_conversion.dart';
import 'pano_frame_mapping.dart';

/// Two small, private files. The capture log remains byte-compatible with
/// v1. Synchronous rename here avoids interleaving a late write and discard.
class CaptureSidecars {
  CaptureSidecars(this.root, this.sessionDir);
  final Directory root;
  final String sessionDir;

  File _file(String name) {
    final path = '$sessionDir/$name.json';
    if (!isDirectChildOf(sessionDir, root) || !isSafeCapturePath(path, root)) {
      throw const FileSystemException('Invalid capture sidecar path');
    }
    return File(path);
  }

  void _write(String name, Map<String, dynamic> json) {
    final file = _file(name);
    final temp = File('${file.path}.${const Uuid().v4()}.tmp');
    temp.createSync(exclusive: true);
    try {
      temp.writeAsStringSync(jsonEncode(json), flush: true);
      temp.renameSync(file.path);
    } finally {
      if (temp.existsSync()) temp.deleteSync();
    }
  }

  /// Ask before native capture starts, at most once per session. A missing
  /// platform capability or a denied permission is a valid empty result.
  Future<InitialBearing?> readOnce({
    required PanoCapture capture,
    required Future<bool> Function()? requestLocation,
    required bool Function() current,
  }) async {
    if (_file('map_anchor').existsSync()) return null;
    var allowed = false;
    try {
      allowed = await requestLocation?.call() == true;
    } on Object {
      // The platform permission API itself can be unavailable.
    }
    if (!current()) throw StateError('Capture ended');
    const timeoutMs = 3000;
    MapAnchorMsg sample;
    try {
      sample = await capture
          .readMapAnchor(
            MapAnchorRequestMsg(timeoutMs: timeoutMs, wantLocation: allowed),
          )
          .timeout(const Duration(milliseconds: timeoutMs + 500));
    } on Object {
      sample = MapAnchorMsg();
    }
    if (!current()) throw StateError('Capture ended');
    final lat = sample.latitude, lng = sample.longitude;
    final hasFix =
        allowed &&
        lat != null &&
        lat.abs() <= 90 &&
        lng != null &&
        lng.abs() <= 180;
    final altitude = sample.altitudeM, accuracy = sample.accuracyM;
    final anchor = MapAnchor(
      readAt: DateTime.now().toUtc(),
      latitude: hasFix ? lat : null,
      longitude: hasFix ? lng : null,
      altitudeM: hasFix && altitude != null && altitude.isFinite
          ? altitude
          : null,
      accuracyM:
          hasFix && accuracy != null && accuracy.isFinite && accuracy >= 0
          ? accuracy
          : null,
    );
    _write('map_anchor', anchor.toJson());
    return InitialBearing._fromSample(this, anchor, sample);
  }

  void writeCloudMeta(GuidedSessionRecord record, String platform) {
    final origin = record.yawOriginRawDeg;
    if (record.sessionDir != sessionDir || origin == null || !origin.isFinite) {
      throw const FormatException('Missing capture yaw origin');
    }
    final source = switch ((record.mode, platform)) {
      (CaptureMode.quick, 'android') => 'game_rotation_vector',
      (CaptureMode.quick, 'ios') => 'coremotion',
      (CaptureMode.precise, 'ios') => 'arkit',
      _ => throw const FormatException('Unsupported pose source'),
    };
    _write('cloud_meta', {
      'schema': 'tours360.capture-cloud/1',
      'app_mode': record.mode.wire,
      'log_mode': record.mode.logMode.wire,
      'lens': record.mode == CaptureMode.precise ? 'wide' : 'ultra_wide',
      'pose_source': source,
      'yaw_origin_raw_deg': origin,
      'target_count': record.plan.length,
    });
    // CaptureAccess obtains consent before opening this owner's camera.
    // Bind the saved files to the same session and parent before enqueue.
    _write('cloud_owner', {
      'schema': 'tours360.capture-owner/1',
      'owner_id': record.ownerId,
      'session_id': record.sessionId,
      'parent_id': record.intoAssetId,
      'share_by_link': record.intoAssetId == null,
    });
  }
}

/// Pair a north attitude only with the first stable raw pose. The two
/// clocks are monotonic platform seconds. A delayed GPS callback cannot
/// supply a timestamp or select a later raw yaw.
class InitialBearing {
  InitialBearing._(
    this._files,
    this._anchor,
    this._at,
    this._bearing,
    this._pitch,
    this._frame,
    this._accuracy,
  );
  final CaptureSidecars _files;
  final MapAnchor _anchor;
  final double _at, _bearing, _pitch;
  final HeadingFrame _frame;
  final double? _accuracy;

  static InitialBearing? _fromSample(
    CaptureSidecars files,
    MapAnchor anchor,
    MapAnchorMsg msg,
  ) {
    final w = msg.qw, x = msg.qx, y = msg.qy, z = msg.qz;
    final at = msg.attitudeTimestampS, accuracy = msg.headingAccuracyDeg;
    if (w == null ||
        x == null ||
        y == null ||
        z == null ||
        at == null ||
        !at.isFinite ||
        at < 0 ||
        msg.headingFrame == null ||
        (accuracy != null &&
            (!accuracy.isFinite || accuracy < 0 || accuracy > 30))) {
      return null;
    }
    final frame = msg.headingFrame == HeadingFrameMsg.trueNorthNwu
        ? HeadingFrame.trueNorthNwu
        : HeadingFrame.magneticEnu;
    if (frame == HeadingFrame.magneticEnu && msg.declinationDeg == null) {
      return null;
    }
    final q = Quat(w: w, x: x, y: y, z: z);
    final bearing = cameraBearingDeg(
      q,
      frame,
      declinationDeg: msg.declinationDeg ?? 0,
    );
    if (bearing == null) return null;
    final pitch = math.asin(-q.normalized.toMatrix()[8]) * 180 / math.pi;
    return InitialBearing._(files, anchor, at, bearing, pitch, frame, accuracy);
  }

  double? _first, _last, _yaw, _initialPitch, _heading;
  int _count = 0;
  bool _done = false;

  /// Require three good poses spanning 50–300 ms with less than 3° of
  /// movement. Do not wait for the user to finish turning and retry.
  void observe(
    PoseMsg pose,
    int? sensorOrientationDeg,
    double? yawOriginRawDeg,
  ) {
    if (_done) return;
    final t = pose.timestampS;
    final raw = yawPitchFromLogPose(
      logQuatOf(pose, sensorOrientationDeg: sensorOrientationDeg),
    );
    final first = _first ??= t;
    final yaw = _yaw ??= raw.yawDeg;
    final pitch = _initialPitch ??= raw.pitchDeg;
    final delta = ((raw.yawDeg - yaw + 180) % 360) - 180;
    if (pose.trackingQuality != 'good' ||
        yawOriginRawDeg == null ||
        !t.isFinite ||
        t < _at ||
        first - _at > 1.5 ||
        t - first > 0.3 ||
        (_last != null && t <= _last!) ||
        !delta.isFinite ||
        delta.abs() > 3 ||
        !pitch.isFinite ||
        (raw.pitchDeg - pitch).abs() > 3 ||
        (raw.pitchDeg - _pitch).abs() > 8) {
      _done = true;
      return;
    }
    _last = t;
    if (++_count >= 3 && t - first >= 0.05) {
      _heading = headingAtYawOrigin(
        bearingDeg: _bearing,
        rawYawAtReadDeg: yaw,
        yawOriginRawDeg: yawOriginRawDeg,
      );
      _done = true;
    }
  }

  /// Commit only when that same yaw origin belongs to a saved first shot.
  /// A suspend or kill before any shot leaves the fix but no stale heading.
  void commit() {
    if (_heading == null) return;
    _files._write('map_anchor', {
      ..._anchor.toJson(),
      'heading_deg': _heading,
      'heading_accuracy_deg': _accuracy,
      'heading_frame': _frame.wire,
    });
  }
}
