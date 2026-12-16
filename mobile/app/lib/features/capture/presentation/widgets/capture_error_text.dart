import '../../../../l10n/app_localizations.dart';
import '../capture_state.dart';

/// Localized text for a legacy capture error. The controller sets only the
/// [CaptureErrorKind]; its platform detail goes to logs, never to the user.
String captureErrorText(AppLocalizations l, CaptureErrorKind kind) =>
    switch (kind) {
      CaptureErrorKind.cameraUnavailable => l.captureErrorCameraUnavailable,
      CaptureErrorKind.unexpected => l.captureErrorUnexpected,
    };
