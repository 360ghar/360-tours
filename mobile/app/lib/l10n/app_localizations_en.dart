// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLanguageSection => 'Language';

  @override
  String get settingsLanguageSystem => 'System default';

  @override
  String get settingsLanguageSaveFailed =>
      'Could not save the language. Try again.';

  @override
  String get settingsProcessingSection => 'Processing';

  @override
  String get settingsProcessingSaveFailed =>
      'Could not save the preference. Try again.';

  @override
  String get settingsProcessingDeviceFirst => 'On-device first';

  @override
  String get settingsProcessingDeviceFirstHint =>
      'Stitch on the phone; the cloud only steps in when that fails.';

  @override
  String get settingsProcessingCloudFirst => 'Cloud first';

  @override
  String get settingsProcessingCloudFirstHint =>
      'Ship raw frames to the backend stitcher. Better on older phones; needs a connection.';

  @override
  String get settingsCaptureHardwareSection => 'Capture hardware';

  @override
  String get settingsLidarTitle => 'LiDAR room scan';

  @override
  String get settingsLidarSubtitle => 'iPhone Pro models';

  @override
  String get settingsInsta360Title => 'Insta360 camera';

  @override
  String get settingsInsta360Searching =>
      'Looking for a camera on this network…';

  @override
  String get settingsInsta360NoneFound =>
      'None found. Join the camera\'s WiFi and reopen.';

  @override
  String settingsInsta360Detected(String name) {
    return '$name detected. SDK linkage pending (see plugin README).';
  }

  @override
  String get settingsCaptureLabTitle => 'Capture lab';

  @override
  String get settingsCaptureLabSubtitle =>
      'Record a capture log for stitch tests';

  @override
  String get captureCancel => 'Cancel';

  @override
  String get captureBack => 'Back';

  @override
  String get captureRetry => 'Retry';

  @override
  String get captureSkip => 'Skip';

  @override
  String get capturePreparing => 'Preparing camera and sensors…';

  @override
  String get captureCameraPermissionRequired =>
      'Camera access is required to scan a room.';

  @override
  String get captureOpenSettings => 'Open Settings';

  @override
  String get captureErrorCameraUnavailable =>
      'The camera is not available. Close other apps that use the camera, then try again.';

  @override
  String get captureErrorUnexpected =>
      'The camera stopped with an error. Try again.';

  @override
  String get captureResumeTitle => 'Resume capture';

  @override
  String get captureResumeFailed =>
      'Unable to resume capture.\nStart a new capture.';

  @override
  String get captureResumeStartNew => 'Start a new capture';

  @override
  String get captureResumeOfferTitle => 'Resume previous capture?';

  @override
  String captureResumeOfferBody(int frameCount, int total) {
    return 'You captured $frameCount of $total shots. Continue where you left off?';
  }

  @override
  String get captureResumeDiscard => 'Discard';

  @override
  String get captureResumeContinue => 'Resume';

  @override
  String get captureStayInPlace => 'Stay in the same spot. Rotate only';

  @override
  String get captureRetakeMissingAngles => 'Retake missing angles';

  @override
  String get captureUntitledRoom => 'Untitled room';

  @override
  String captureInstructionIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Capture incomplete. $count angles need to be retaken.',
      one: 'Capture incomplete. 1 angle needs to be retaken.',
    );
    return '$_temp0';
  }

  @override
  String get captureInstructionMoreAngles => 'A few more angles are needed';

  @override
  String get captureInstructionMoreAnglesRotate =>
      'A few more angles are needed — keep rotating';

  @override
  String get captureInstructionHoldStill => 'Hold still…';

  @override
  String get captureInstructionKeepSpot => 'Keep the phone in the same spot';

  @override
  String get captureInstructionHold => 'Hold…';

  @override
  String get captureInstructionUpright => 'Hold the phone upright';

  @override
  String get captureInstructionTurnRight => 'Turn right';

  @override
  String get captureInstructionTurnLeft => 'Turn left';

  @override
  String get captureInstructionTiltUp => 'Tilt up';

  @override
  String get captureInstructionTiltDown => 'Tilt down';

  @override
  String get captureRejectTooBlurry =>
      'Image unclear — hold the phone still and try again';

  @override
  String get captureRejectTooDark =>
      'Too dark — turn on a light, then try again';

  @override
  String get captureRejectTooBright =>
      'Too bright — point away from the window or light, then try again';

  @override
  String get captureRejectUnstable => 'Hold steady and try again';

  @override
  String get captureRejectWrongOrientation => 'Follow the guide and try again';

  @override
  String get captureRejectDuplicate =>
      'That angle is already captured — follow the guide';

  @override
  String get capturePropertyLabel => 'Linked property';

  @override
  String get capturePropertyLoading => 'Loading properties…';

  @override
  String get capturePropertyUnlinked => 'Unlinked';

  @override
  String get capturePropertyLoadFailed =>
      'Could not load your properties. The tour stays unlinked.';

  @override
  String captureReviewShotsCaptured(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shots captured',
      one: '1 shot captured',
    );
    return '$_temp0';
  }

  @override
  String get captureReviewIntro =>
      'Name this room. Stitching starts right away and the share link is ready as soon as the upload finishes.';

  @override
  String captureReviewSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count angles were skipped — the tour may have gaps.',
      one: '1 angle was skipped — the tour may have gaps.',
    );
    return '$_temp0';
  }

  @override
  String captureReviewLowQuality(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shots were low quality.',
      one: '1 shot was low quality.',
    );
    return '$_temp0';
  }

  @override
  String captureReviewAllGood(int count) {
    return 'All $count angles captured — looks good to stitch.';
  }

  @override
  String captureReviewRetakeMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Retake missing angles',
      one: 'Retake missing angle',
    );
    return '$_temp0';
  }

  @override
  String get captureReviewNameHint => 'Living room';

  @override
  String get captureReviewSave => 'Save scan';

  @override
  String get captureReviewSaving => 'Saving…';

  @override
  String get captureReviewPropertyNotInList =>
      'This property is not in your list. The tour stays unlinked.';
}
