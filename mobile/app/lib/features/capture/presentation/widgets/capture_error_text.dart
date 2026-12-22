import '../../../../l10n/app_localizations.dart';
import '../../domain/frame_quality.dart';
import '../capture_state.dart';

/// Localized text for a legacy capture error. The controller sets only the
/// [CaptureErrorKind]; its platform detail goes to logs, never to the user.
String captureErrorText(AppLocalizations l, CaptureErrorKind kind) =>
    switch (kind) {
      CaptureErrorKind.cameraUnavailable => l.captureErrorCameraUnavailable,
      CaptureErrorKind.unexpected => l.captureErrorUnexpected,
    };

/// Localized text for a frame the quality gate rejected (legacy and guided
/// capture).
String frameRejectionText(AppLocalizations l, FrameRejectionReason reason) =>
    switch (reason) {
      FrameRejectionReason.tooBlurry => l.captureRejectTooBlurry,
      FrameRejectionReason.tooDark => l.captureRejectTooDark,
      FrameRejectionReason.tooBright => l.captureRejectTooBright,
      FrameRejectionReason.unstable => l.captureRejectUnstable,
      FrameRejectionReason.wrongOrientation => l.captureRejectWrongOrientation,
      FrameRejectionReason.duplicate => l.captureRejectDuplicate,
    };
