import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

import '../domain/capture_mode.dart';

/// Plugin facade; tests override it with `fakePanoCapture` (a fake host API
/// and pose stream).
final panoCaptureProvider = Provider<PanoCapture>((ref) => PanoCapture());

/// What the `pano_capture` plugin can run on this phone, or null when it
/// cannot run at all: outside iOS or Android (`defaultTargetPlatform`, so tests can
/// override it), or `checkCapability` failed. It never throws.
///
/// `CapabilityMsg.reason` is one joined English string, so it goes to
/// `debugPrint` only; the UI builds a localized reason per mode from the
/// booleans.
final captureCapabilityProvider = FutureProvider<CapabilityMsg?>((ref) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android)) {
    return null;
  }
  final capture = ref.watch(panoCaptureProvider);
  try {
    final capability = await capture.capability();
    final reason = capability.reason;
    if (reason != null) debugPrint('pano_capture: $reason');
    return capability;
  } on Object catch (error) {
    debugPrint('pano_capture: capability check failed: $error');
    return null;
  }
});

/// Why each mode cannot run with [cap] ([modeBlockReasons]); an empty list
/// means the mode can run. The keys are in [CaptureMode.values] order,
/// which is a display order only, never a preference.
Map<CaptureMode, List<ModeBlockReason>> modeBlocksOf(CapabilityMsg cap) => {
  for (final mode in CaptureMode.values)
    mode: modeBlockReasons(
      mode,
      arkitHighRes: cap.arkitHighRes,
      isIos: cap.device.platform == 'ios',
      ultraWideAvailable:
          cap.ultraWideAvailable &&
          (cap.device.platform == 'ios' ||
              (cap.device.platform == 'android' &&
                  (cap.sensorOrientationDeg == 90 ||
                      cap.sensorOrientationDeg == 270) &&
                  (cap.minZoomRatio ?? 0) > 0 &&
                  (cap.minZoomRatio ?? 1) < 1)),
      motionAvailable: cap.motionAvailable,
      osVersion: cap.device.osVersion,
    ),
};
