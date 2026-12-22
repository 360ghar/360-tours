import 'package:pano_capture/pano_capture.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/frame_quality.dart';
import '../guided_capture_state.dart';
import 'capture_error_text.dart';

/// Maps the guided capture enums to ARB text. The controller holds no user
/// text (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "controllers never
/// hold user text").

/// The text of [prompt]. [rejection] is the reason of a
/// [GuidedPrompt.frameRejected] notice.
String guidedPromptText(
  AppLocalizations l,
  GuidedPrompt prompt, {
  FrameRejectionReason? rejection,
}) => switch (prompt) {
  GuidedPrompt.findTarget => l.guidedFindTarget,
  GuidedPrompt.holdStill => l.guidedHoldStill,
  GuidedPrompt.moveBack => l.guidedMoveBack,
  GuidedPrompt.pivotDrift => l.guidedPivotDrift,
  GuidedPrompt.trackingLost => l.guidedTrackingLost,
  GuidedPrompt.trackingLimited => l.guidedTrackingLimited,
  GuidedPrompt.stepBack => l.guidedStepBack,
  GuidedPrompt.frameRejected => frameRejectionText(
    l,
    rejection ?? FrameRejectionReason.unstable,
  ),
  GuidedPrompt.captureFailed => l.guidedCaptureFailed,
  GuidedPrompt.needMoreShots => l.guidedNeedMoreShots,
};

/// The status line: a notice of the last action wins over the live prompt.
/// Null when there is nothing to say.
String? guidedStatusText(AppLocalizations l, GuidedCaptureState s) {
  final message = s.notice ?? s.prompt;
  if (message == null) return null;
  return guidedPromptText(l, message, rejection: s.lastRejection);
}

/// The exposure lock line, keyed on the lock result fields (never on the
/// native `note`). Null before the first shot.
String? guidedLockText(AppLocalizations l, GuidedCaptureState s) {
  if (s.lockFailed) return l.guidedLockFailed;
  final LockResultMsg? lock = s.lockResult;
  if (lock == null) return null;
  if (!lock.exposureLocked) return l.guidedLockFailed;
  return lock.antibanding50Hz
      ? l.guidedExposureLocked
      : l.guidedAntibandingNotApplied;
}

/// The text of [error].
String guidedErrorText(AppLocalizations l, GuidedError error) =>
    switch (error) {
      GuidedError.resumeUnavailable => l.captureResumeFailed,
      GuidedError.modeUnavailable => l.guidedErrorModeUnavailable,
      GuidedError.permissionDenied => l.guidedErrorPermissionDenied,
      GuidedError.cameraFailed => l.guidedErrorCameraFailed,
      GuidedError.stitchFailed => l.guidedErrorStitchFailed,
      GuidedError.saveFailed => l.guidedErrorSaveFailed,
    };
