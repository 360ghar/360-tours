import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';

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
            orientation: CaptureLogQuat(w: 1, x: 0, y: 0, z: 0),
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
            orientation: CaptureLogQuat(
              w: 0.9238795,
              x: 0,
              y: -0.3826834,
              z: 0,
            ),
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
  final fixture =
      File('test/fixtures/capture_log_v1_example.json').readAsStringSync();

  test('encoder reproduces the contract golden byte for byte', () {
    expect(encodeCaptureLog(_goldenSession()), fixture);
  });

  test('app fixture equals the contract golden', () {
    final golden =
        File('../../docs/capture-log-v1.example.json').readAsStringSync();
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
}
