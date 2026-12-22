import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';

List<ModeBlockReason> _reasons(
  CaptureMode m, {
  bool arkitHighRes = true,
  bool ultraWideAvailable = true,
  bool motionAvailable = true,
  String osVersion = '17.4',
}) => modeBlockReasons(
  m,
  arkitHighRes: arkitHighRes,
  ultraWideAvailable: ultraWideAvailable,
  motionAvailable: motionAvailable,
  osVersion: osVersion,
);

void main() {
  group('CaptureMode', () {
    test('wire values, log modes and position', () {
      expect(CaptureMode.precise.wire, 'precise');
      expect(CaptureMode.quick.wire, 'quick');
      expect(CaptureMode.precise.logMode, CaptureLogMode.arkitMain);
      expect(CaptureMode.quick.logMode, CaptureLogMode.motionUltrawide);
      expect(CaptureMode.precise.hasPosition, isTrue);
      expect(CaptureMode.quick.hasPosition, isFalse);
    });

    test('fromWire reads both values; null or unknown gives null', () {
      expect(CaptureMode.fromWire('precise'), CaptureMode.precise);
      expect(CaptureMode.fromWire('quick'), CaptureMode.quick);
      expect(CaptureMode.fromWire(null), isNull);
      expect(CaptureMode.fromWire(''), isNull);
      expect(CaptureMode.fromWire('arkit_main'), isNull);
      expect(CaptureMode.fromWire('Precise'), isNull);
    });
  });

  group('modeBlockReasons', () {
    test('all capabilities on iOS 17: both modes can run', () {
      expect(_reasons(CaptureMode.precise), isEmpty);
      expect(_reasons(CaptureMode.quick), isEmpty);
    });

    test('iOS 15: precise needs iOS 16; quick still runs', () {
      expect(
        _reasons(CaptureMode.precise, osVersion: '15.7.1', arkitHighRes: false),
        [ModeBlockReason.needsIos16],
      );
      expect(_reasons(CaptureMode.quick, osVersion: '15.7.1'), isEmpty);
    });

    test('iOS 17 without ARKit high-res frames: arkitUnavailable', () {
      expect(_reasons(CaptureMode.precise, arkitHighRes: false), [
        ModeBlockReason.arkitUnavailable,
      ]);
    });

    test('no ultra-wide camera: quick noUltraWideCamera', () {
      expect(_reasons(CaptureMode.quick, ultraWideAvailable: false), [
        ModeBlockReason.noUltraWideCamera,
      ]);
      expect(_reasons(CaptureMode.precise, ultraWideAvailable: false), isEmpty);
    });

    test('no motion sensors: quick noMotionSensors', () {
      expect(_reasons(CaptureMode.quick, motionAvailable: false), [
        ModeBlockReason.noMotionSensors,
      ]);
      expect(
        _reasons(
          CaptureMode.quick,
          motionAvailable: false,
          ultraWideAvailable: false,
        ),
        [ModeBlockReason.noUltraWideCamera, ModeBlockReason.noMotionSensors],
      );
    });

    test('an unparseable OS version leaves the decision to ARKit', () {
      expect(_reasons(CaptureMode.precise, osVersion: 'n/a'), isEmpty);
      expect(
        _reasons(CaptureMode.precise, osVersion: 'n/a', arkitHighRes: false),
        [ModeBlockReason.arkitUnavailable],
      );
      expect(_reasons(CaptureMode.precise, osVersion: '16'), isEmpty);
    });
  });
}
