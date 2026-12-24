import 'capture_log.dart';

/// The guided capture mode the user picks.
///
/// - [precise]: mode A, ARKit + main lens (iOS 16+). Poses have a position,
///   so the pivot check runs.
/// - [quick]: mode B, ultra-wide lens + device motion. No position.
///
/// No mode is the default. The M5 device gate did not run, so code must
/// never pick a mode for the user: [fromWire] returns null for a missing or
/// unknown value, and callers ask the user (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Decision Log).
enum CaptureMode {
  precise('precise', CaptureLogMode.arkitMain, hasPosition: true),
  quick('quick', CaptureLogMode.motionUltrawide, hasPosition: false);

  const CaptureMode(this.wire, this.logMode, {required this.hasPosition});

  /// Stored value (mode store, guided session record).
  final String wire;

  /// `mode` of the capture log v1 this mode writes.
  final CaptureLogMode logMode;

  /// True when the pose source reports a camera position (ARKit).
  final bool hasPosition;

  /// The mode for a stored [wire] value, or null for null or an unknown
  /// value. Never falls back to a mode.
  static CaptureMode? fromWire(String? wire) {
    for (final m in values) {
      if (m.wire == wire) return m;
    }
    return null;
  }
}

/// Why a mode cannot run on this phone. The UI maps each value to a
/// localized text; the native `CapabilityMsg.reason` never reaches the UI.
enum ModeBlockReason {
  /// Precise needs iOS 16 or later.
  needsIos16,

  /// ARKit has no high-resolution frame capture on this phone.
  arkitUnavailable,

  /// Quick needs an ultra-wide back camera.
  noUltraWideCamera,

  /// Quick needs the motion sensors.
  noMotionSensors,
}

/// The reasons [mode] cannot run, from the plugin capability booleans and
/// the OS version text (for example `'26.5'`). An empty list means the mode
/// can run.
///
/// [osVersion] blocks Precise only when its major version parses and is
/// below 16; otherwise [arkitHighRes] decides (the plugin reports false
/// below iOS 16 as well).
List<ModeBlockReason> modeBlockReasons(
  CaptureMode mode, {
  required bool arkitHighRes,
  required bool ultraWideAvailable,
  required bool motionAvailable,
  required String osVersion,
  bool isIos = true,
}) {
  switch (mode) {
    case CaptureMode.precise:
      if (!isIos) return [ModeBlockReason.arkitUnavailable];
      final major = int.tryParse(osVersion.trim().split('.').first);
      if (major != null && major < 16) return [ModeBlockReason.needsIos16];
      if (!arkitHighRes) return [ModeBlockReason.arkitUnavailable];
      return const [];
    case CaptureMode.quick:
      return [
        if (!ultraWideAvailable) ModeBlockReason.noUltraWideCamera,
        if (!motionAvailable) ModeBlockReason.noMotionSensors,
      ];
  }
}
