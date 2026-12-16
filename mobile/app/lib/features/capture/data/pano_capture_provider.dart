import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

/// Plugin facade; tests override it with `fakePanoCapture` (a fake host API
/// and pose stream).
final panoCaptureProvider = Provider<PanoCapture>((ref) => PanoCapture());

/// What the `pano_capture` plugin can run on this phone, or null when it
/// cannot run at all: not iOS (`defaultTargetPlatform`, so tests can
/// override it), or `checkCapability` failed. It never throws.
///
/// `CapabilityMsg.reason` is one joined English string, so it goes to
/// `debugPrint` only; the UI builds a localized reason per mode from the
/// booleans.
final captureCapabilityProvider = FutureProvider<CapabilityMsg?>((ref) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return null;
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
