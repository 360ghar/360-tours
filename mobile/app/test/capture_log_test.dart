import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';

/// Capture log v1 parity: the Dart encoder must reproduce the contract golden
/// byte for byte. Three copies must stay identical:
/// `360-tours/docs/capture-log-v1.example.json`, this app's
/// `test/fixtures/capture_log_v1_example.json`, and the backend's
/// `tests/fixtures/capture_log/v1_example.json`.
const _intrinsics = CaptureLogIntrinsics(
  fx: 2843.5,
  fy: 2843.5,
  cx: 2016.25,
  cy: 1511.75,
);

CaptureLog _goldenSession() => CaptureLog(
  sessionId: '3f1c2a9e-5b7d-4e21-9c0a-6d8e2f4b1a77',
  createdAt: DateTime.utc(2026, 12, 15, 10, 30),
  mode: CaptureLogMode.arkitMain,
  device: const CaptureLogDevice(
    platform: 'ios',
    model: 'iPhone16,1',
    osVersion: '26.5',
    appVersion: '1.0.0+1',
  ),
  frames: [
    CaptureLogFrame(
      index: 0,
      file: CaptureLogFrame.fileForIndex(0),
      target: const CaptureLogTarget(index: 0, yawDeg: 0, pitchDeg: 0),
      timestampS: 0,
      width: 4032,
      height: 3024,
      intrinsics: _intrinsics,
      pose: const CaptureLogPose(
        orientation: Quat(w: 1, x: 0, y: 0, z: 0),
        position: CaptureLogPosition(x: 0, y: 0, z: 0),
        trackingQuality: TrackingQuality.good,
        trackingBackend: TrackingBackend.arkit,
      ),
      exposure: const CaptureLogExposure(
        durationS: 0.0166667,
        iso: 320,
        locked: true,
      ),
      whiteBalance: const CaptureLogWhiteBalance(
        gainsRgb: [1.85, 1, 1.62],
        locked: true,
      ),
    ),
    CaptureLogFrame(
      index: 1,
      file: CaptureLogFrame.fileForIndex(1),
      target: null,
      timestampS: 3.25,
      width: 4032,
      height: 3024,
      intrinsics: _intrinsics,
      pose: const CaptureLogPose(
        orientation: Quat(w: 0.9238795, x: 0, y: -0.3826834, z: 0),
        position: null,
        trackingQuality: TrackingQuality.limited,
        trackingBackend: TrackingBackend.arkit,
      ),
      exposure: null,
      whiteBalance: null,
    ),
  ],
);

void main() {
  final fixture = File(
    'test/fixtures/capture_log_v1_example.json',
  ).readAsStringSync();

  test('encoder reproduces the contract golden byte for byte', () {
    expect(encodeCaptureLog(_goldenSession()), fixture);
  });

  test('app fixture equals the contract golden', () {
    final golden = File(
      '../../docs/capture-log-v1.example.json',
    ).readAsStringSync();
    expect(fixture, golden);
  });

  test('whole-number doubles keep a decimal point; ints do not', () {
    final decoded =
        jsonDecode(encodeCaptureLog(_goldenSession())) as Map<String, Object?>;
    final frame = (decoded['frames'] as List).first as Map<String, Object?>;
    expect(frame['timestamp_s'], isA<double>());
    expect(frame['resolution'], [4032, 3024]);
    expect(encodeCaptureLog(_goldenSession()), contains('"iso": 320.0'));
  });

  test('frame file names are zero-padded to four digits', () {
    expect(CaptureLogFrame.fileForIndex(7), 'frames/0007.jpg');
    expect(CaptureLogFrame.fileForIndex(1234), 'frames/1234.jpg');
  });

  test('created_at is UTC with whole seconds', () {
    final log = CaptureLog(
      sessionId: 's',
      createdAt: DateTime.utc(2026, 1, 2, 3, 4, 5, 678),
      mode: CaptureLogMode.motionUltrawide,
      device: const CaptureLogDevice(
        platform: 'ios',
        model: 'm',
        osVersion: 'o',
        appVersion: 'a',
      ),
      frames: const [],
    );
    expect(log.toJson()['created_at'], '2026-01-02T03:04:05Z');
    expect(log.toJson()['mode'], 'motion_ultrawide');
  });
  group('decode', () {
    test('decode then encode equals the golden bytes', () {
      expect(encodeCaptureLog(decodeCaptureLog(fixture)), fixture);
    });

    test('decoded values match the golden session', () {
      final log = decodeCaptureLog(fixture);
      expect(log.mode, CaptureLogMode.arkitMain);
      expect(log.createdAt, DateTime.utc(2026, 12, 15, 10, 30));
      expect(log.frames, hasLength(2));
      final f0 = log.frames[0];
      expect(f0.target!.index, 0);
      expect([f0.width, f0.height], [4032, 3024]);
      expect(f0.pose.position!.x, 0);
      expect(f0.exposure!.iso, 320);
      expect(f0.whiteBalance!.gainsRgb, [1.85, 1.0, 1.62]);
      final f1 = log.frames[1];
      expect(f1.target, isNull);
      expect(f1.pose.position, isNull);
      expect(f1.pose.trackingQuality, TrackingQuality.limited);
      expect(f1.pose.orientation.y, -0.3826834);
      expect(f1.exposure, isNull);
    });

    test('a backend synthetic capture decodes', () {
      // The shape of `make_synthetic_capture.py` output (synthetic.py).
      final log = decodeCaptureLog(jsonEncode(_syntheticLog()));
      expect(log.mode, CaptureLogMode.synthetic);
      expect(log.device.platform, 'synthetic');
      expect(log.device.osVersion, 'n/a');
      final f = log.frames.single;
      expect(f.pose.trackingBackend, TrackingBackend.synthetic);
      expect(f.pose.position, isNull);
      expect([f.width, f.height], [640, 480]);
      expect(f.intrinsics.fx, 470);
      expect(f.target!.yawDeg, 36);
      expect(f.timestampS, 0.5);
    });

    test('unknown enum values throw FormatException', () {
      Map<String, Object?> frame0(Map<String, Object?> log) =>
          (log['frames'] as List).first as Map<String, Object?>;
      Map<String, Object?> pose0(Map<String, Object?> log) =>
          frame0(log)['pose'] as Map<String, Object?>;

      final mode = _syntheticLog()..['mode'] = 'arkit_ultra';
      expect(() => decodeCaptureLog(jsonEncode(mode)), throwsFormatException);
      final quality = _syntheticLog();
      pose0(quality)['tracking_quality'] = 'great';
      expect(
        () => decodeCaptureLog(jsonEncode(quality)),
        throwsFormatException,
      );
      final backend = _syntheticLog();
      pose0(backend)['tracking_backend'] = 'lidar';
      expect(
        () => decodeCaptureLog(jsonEncode(backend)),
        throwsFormatException,
      );
    });

    test('a wrong schema, a missing field or a wrong type throws '
        'FormatException', () {
      final schema = _syntheticLog()..['schema'] = 'tours360.capture-log/2';
      expect(() => decodeCaptureLog(jsonEncode(schema)), throwsFormatException);
      final missing = _syntheticLog()..remove('session_id');
      expect(
        () => decodeCaptureLog(jsonEncode(missing)),
        throwsFormatException,
      );
      // Review F34: a nullable field is written as null, never left out.
      for (final key in ['target', 'exposure', 'white_balance']) {
        final log = _syntheticLog();
        ((log['frames'] as List).first as Map).remove(key);
        expect(
          () => decodeCaptureLog(jsonEncode(log)),
          throwsFormatException,
          reason: key,
        );
      }
      final noPosition = _syntheticLog();
      (((noPosition['frames'] as List).first as Map)['pose'] as Map).remove(
        'position_m',
      );
      expect(
        () => decodeCaptureLog(jsonEncode(noPosition)),
        throwsFormatException,
      );
      final badIndex = _syntheticLog();
      ((badIndex['frames'] as List).first as Map)['index'] = 1.5;
      expect(
        () => decodeCaptureLog(jsonEncode(badIndex)),
        throwsFormatException,
      );
      final badResolution = _syntheticLog();
      ((badResolution['frames'] as List).first as Map)['resolution'] = [640];
      expect(
        () => decodeCaptureLog(jsonEncode(badResolution)),
        throwsFormatException,
      );
      expect(() => decodeCaptureLog('[]'), throwsFormatException);
      expect(() => decodeCaptureLog('{'), throwsFormatException);
    });

    test('a quaternion off unit length throws FormatException '
        '(review F35)', () {
      Map<String, Object?> quat0(Map<String, Object?> log) =>
          (((log['frames'] as List).first as Map)['pose']
                  as Map)['orientation_quat']
              as Map<String, Object?>;
      for (final bad in [
        {'w': 0.0, 'x': 0.0, 'y': 0.0, 'z': 0.0},
        {'w': 2.0, 'x': 0.0, 'y': 0.0, 'z': 0.0},
        {'w': 0.999, 'x': 0.0, 'y': 0.0, 'z': 0.0},
      ]) {
        final log = _syntheticLog();
        final quat = quat0(log);
        for (final e in bad.entries) {
          quat[e.key] = e.value;
        }
        expect(
          () => decodeCaptureLog(jsonEncode(log)),
          throwsFormatException,
          reason: '$bad',
        );
      }
      // Seven decimals, as the golden stores them, are within 1e-3.
      final ok = _syntheticLog();
      final quat = quat0(ok);
      for (final e in {'w': 0.9238795, 'x': 0.0, 'y': -0.3826834}.entries) {
        quat[e.key] = e.value;
      }
      quat['z'] = 0.0;
      expect(decodeCaptureLog(jsonEncode(ok)).frames, hasLength(1));
    });
  });
}

Map<String, Object?> _syntheticLog() => {
  'schema': 'tours360.capture-log/1',
  'session_id': 'synthetic-living_room-7',
  'created_at': '2026-01-01T00:00:00Z',
  'mode': 'synthetic',
  'device': {
    'platform': 'synthetic',
    'model': 'synthetic',
    'os_version': 'n/a',
    'app_version': 'capture_stitch',
  },
  'frames': [
    {
      'index': 0,
      'file': 'frames/0000.jpg',
      'target': {'index': 0, 'yaw_deg': 36.0, 'pitch_deg': 0.0},
      'timestamp_s': 0.5,
      'resolution': [640, 480],
      'intrinsics': {'fx': 470.0, 'fy': 470.0, 'cx': 319.5, 'cy': 239.5},
      'distortion': null,
      'pose': {
        'orientation_quat': {
          'w': 0.7071067811865476,
          'x': 0.0,
          'y': 0.0,
          'z': -0.7071067811865476,
        },
        'position_m': null,
        'tracking_quality': 'good',
        'tracking_backend': 'synthetic',
      },
      'exposure': null,
      'white_balance': null,
    },
  ],
};
