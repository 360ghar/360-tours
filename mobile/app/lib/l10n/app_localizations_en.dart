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
  String get settingsProcessingDeviceFirst => 'Refine on this phone';

  @override
  String get settingsProcessingDeviceFirstHint =>
      'Try OpenCV to improve seams in standard camera panoramas.';

  @override
  String get settingsProcessingCloudFirst => 'Quick blend';

  @override
  String get settingsProcessingCloudFirstHint =>
      'Skip OpenCV for a faster standard camera stitch. Seams may be visible.';

  @override
  String get settingsCaptureHardwareSection => 'Capture hardware';

  @override
  String get cloudWorldLoading => 'Loading tour…';

  @override
  String get permissionLocationTitle => 'Location access';

  @override
  String get cloudWorldCheckRooms =>
      'Check the room shapes and orientation before building.';

  @override
  String get cloudWorldConfirming => 'Confirming the reviewed floor…';

  @override
  String get cloudWorldBuilding => 'Building your model…';

  @override
  String get cloudWorldParsing => 'Reading room measurements…';

  @override
  String get cloudWorldChanged =>
      'The plan changed. Review the latest version in your browser.';

  @override
  String get cloudWorldIncomplete =>
      'Import interrupted. Start a new import with the original file.';

  @override
  String get cloudWorldFailed =>
      'Could not finish this model. Your draft stays private.';

  @override
  String get cloudWorldPreparing => 'Preparing private upload…';

  @override
  String get cloudWorldIllustrated => 'AI visualisation — artist’s impression';

  @override
  String get cloudWorldReviewAgain => 'Review the current plan again.';

  @override
  String get cloudWorldConfirmPlan => 'Confirm plan and build';

  @override
  String get cloudWorldMapCredit => '© OpenStreetMap contributors';

  @override
  String get intakeCancelProblem =>
      'Could not stop the upload. Retry cancellation.';

  @override
  String get intakeRetryStop => 'Retry cancellation';

  @override
  String get cloudShareUnavailable => 'Sharing is unavailable on this device.';

  @override
  String get cloudWorldReady =>
      'Model ready. Review and publish it in your browser, signed in with the same account. Once it is published you can view and share it here.';

  @override
  String get cloudWorldReview => 'Review in browser';

  @override
  String get cloudWorldEdit => 'Edit walkthrough';

  @override
  String get cloudWorldView => 'View published tour';

  @override
  String get cloudWorldShare => 'Share published tour';

  @override
  String get cloudWorldBrowserError => 'Could not open the browser. Try again.';

  @override
  String get cloudWorldUnreleased =>
      'Publish the tour in the editor before viewing or sharing it.';

  @override
  String get cloudWorldOffline =>
      'Could not verify the release. Check your connection and try again.';

  @override
  String get capturePhoneFilesGuide =>
      'Choose MOV or MP4 from Files (2–600 seconds, up to 4 GiB). On iPhone, use Share → Save to Files in Photos. The original uploads with any audio and metadata, without camera tracking. For tracking, record in the app with ARKit.';

  @override
  String get captureWalkShortcut => 'Record a walkthrough';

  @override
  String get captureWalkGuide =>
      'Record a short, slow walk in landscape. Move several steps and turn gently as you walk. Keep familiar objects in view and avoid blank walls. A model may still fail. Camera poses are recorded without audio.';

  @override
  String get captureWalkLimited =>
      'This clip has too little movement or too few turns to build a model. Nothing was uploaded. Save the original before leaving, or discard it and record a longer walk with gentle turns.';

  @override
  String get captureWalkExport => 'Export unredacted video';

  @override
  String get captureWalkExportFailed =>
      'Could not export the video. Try again before leaving.';

  @override
  String get captureLidarConsent => 'I have permission to scan this space.';

  @override
  String get captureLidarPrivacy =>
      'Keep people and private documents out of view. This scan stays on this device until you choose to share or upload it.';

  @override
  String get captureLidarMissingGeometry =>
      'This scan lacks usable room geometry. You can still share the 3D scan. To build a tour, rescan the full floor and walls with a current version of RoomPlan.';

  @override
  String get cloudRoomPlanInvalidInput =>
      'Choose a RoomPlan JSON file with floor outlines, walls and linked openings. You can also rescan the entire room.';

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

  @override
  String get modePickerTitle => 'Choose a capture mode';

  @override
  String get modePickerBody =>
      'The app remembers your choice for the next capture.';

  @override
  String get modePrecise => 'Precise';

  @override
  String get modePreciseExplanation =>
      'Main lens with ARKit tracking. More photos, and a check that the phone stays in one spot.';

  @override
  String get modeQuick => 'Quick';

  @override
  String get modeQuickExplanation =>
      'Ultra-wide lens with the motion sensors. Fewer photos, so it is faster.';

  @override
  String get modeBlockNeedsIos16 => 'Needs iOS 16 or later.';

  @override
  String get modeBlockArkitUnavailable =>
      'This iPhone cannot take high-resolution ARKit photos.';

  @override
  String get modeBlockNoUltraWideCamera =>
      'This iPhone has no ultra-wide camera.';

  @override
  String get modeBlockNoMotionSensors =>
      'The motion sensors are not available.';

  @override
  String get modeChipChange => 'Change';

  @override
  String get guidedStarting => 'Starting the camera…';

  @override
  String get guidedFindTarget => 'Turn to the dot';

  @override
  String get guidedHoldStill => 'Hold still…';

  @override
  String get guidedMoveBack => 'Move the phone back to the capture point';

  @override
  String get guidedPivotDrift => 'Keep the phone in the same spot';

  @override
  String get guidedTrackingLost =>
      'Tracking is lost. Point at a part of the room with detail';

  @override
  String get guidedTrackingLimited => 'Tracking is limited. Turn slowly';

  @override
  String get guidedStepBack => 'Step back for the floor photo';

  @override
  String get guidedCaptureFailed => 'The photo failed. Hold still to try again';

  @override
  String get guidedNeedMoreShots =>
      'More photos are needed. Shoot the skipped dots';

  @override
  String get guidedLockFailed => 'Exposure is not locked';

  @override
  String get guidedExposureLocked => 'Exposure locked';

  @override
  String get guidedAntibandingNotApplied =>
      'Exposure locked. The 50 Hz flicker guard is not applied';

  @override
  String get guidedShutter => 'Take photo';

  @override
  String get guidedFinish => 'Finish';

  @override
  String get guidedStepBackTitle => 'Floor photo';

  @override
  String get guidedStepBackBody =>
      'Take one step back. Hold the phone over the spot where you stood and point it at the floor.';

  @override
  String get guidedStepBackReady => 'Ready';

  @override
  String get guidedReanchorTitle => 'Line up again';

  @override
  String get guidedReanchorBody =>
      'Stand where you stood before. Point the phone at the spot in this photo, hold still, then tap Continue.';

  @override
  String get guidedReanchorContinue => 'Continue';

  @override
  String get guidedPaused => 'Capture paused';

  @override
  String get guidedChecking => 'Checking your photos…';

  @override
  String get guidedResultsTitle => 'Check the result';

  @override
  String guidedResultsCoverage(int percent) {
    return '$percent% of the room is covered';
  }

  @override
  String guidedResultsWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weak photos',
      one: '1 weak photo',
      zero: 'No weak photos',
    );
    return '$_temp0';
  }

  @override
  String guidedResultsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos were skipped',
      one: '1 photo was skipped',
    );
    return '$_temp0';
  }

  @override
  String get guidedResultsHint =>
      'Weak photos leave a gap or do not overlap the photos next to them. Re-shoot them while you are still in the room.';

  @override
  String guidedResultsAdvice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count photos may not line up exactly with the photos next to them. You can re-shoot them while you are still in the room, or continue.',
      one: '1 photo may not line up exactly with the photos next to it. You can re-shoot it while you are still in the room, or continue.',
    );
    return '$_temp0';
  }

  @override
  String guidedResultsReshoot(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Re-shoot $count photos',
      one: 'Re-shoot 1 photo',
    );
    return '$_temp0';
  }

  @override
  String get guidedResultsUseAnyway => 'Use anyway';

  @override
  String get guidedResultsContinue => 'Continue';

  @override
  String get guidedErrorModeUnavailable =>
      'This capture mode cannot run on this phone.';

  @override
  String get guidedErrorPermissionDenied =>
      'Camera and motion access are needed. Allow them in Settings.';

  @override
  String get guidedErrorCameraFailed =>
      'The camera could not start. Try again.';

  @override
  String get guidedErrorStitchFailed =>
      'The photos could not be checked. Try again.';

  @override
  String get guidedErrorSaveFailed =>
      'The capture could not be saved. Try again.';

  @override
  String get settingsAccountSection => 'Account';

  @override
  String get accountDeleteTitle => 'Delete account';

  @override
  String get accountDeleteSubtitle =>
      'Delete your 360ghar account and the captures on this phone';

  @override
  String get accountDeleteIntro => 'When you delete your account:';

  @override
  String get accountDeleteAllApps =>
      'Your 360ghar account is deleted. All 360ghar apps use this account.';

  @override
  String get accountDeleteSignIn =>
      'You cannot sign in with this account again.';

  @override
  String get accountDeletePersonalDetails =>
      'Your personal details are removed.';

  @override
  String get accountDeleteLocalCaptures =>
      'The captures stored on this phone are deleted, also the ones that are not uploaded.';

  @override
  String get accountDeleteCannotUndo => 'You cannot undo this.';

  @override
  String get accountDeleteButton => 'Delete my account';

  @override
  String get accountDeleteConfirmTitle => 'Delete your account?';

  @override
  String get accountDeleteConfirmBody =>
      'Your 360ghar account and the captures on this phone are deleted. You cannot undo this.';

  @override
  String get accountDeleteCancel => 'Cancel';

  @override
  String get accountDeleteConfirmAction => 'Delete';

  @override
  String get accountDeleteProgress => 'Deleting your account…';

  @override
  String get accountDeleteErrorUnavailable =>
      'Account deletion is not available now. Try again in a moment.';

  @override
  String get accountDeleteErrorOffline =>
      'Could not reach the server. Check your connection and try again.';

  @override
  String get accountDeleteErrorFailed =>
      'Could not delete your account. Try again.';

  @override
  String get accountDeleteErrorKept =>
      'Your account and the data on this phone did not change.';

  @override
  String get accountDeleteRetry => 'Try again';

  @override
  String get accountDeleteDone => 'Your account is deleted.';

  @override
  String get accountDeleteSignOut => 'Sign out';

  @override
  String get permissionRationaleTitle => 'Camera access';

  @override
  String get permissionCameraRationale =>
      '360 Tours uses the camera to take 360° photos of rooms for virtual tours.';

  @override
  String get permissionPhotosRationale =>
      '360 Tours uses your photo library to add your 360° photos to a tour and to save panoramas.';

  @override
  String get permissionLocationRationale =>
      '360 Tours uses your location at the start of a capture to place the tour on the property map.';

  @override
  String get permissionRationaleContinue => 'Continue';

  @override
  String get permissionRationaleNotNow => 'Not now';

  @override
  String get captureConsentTitle => 'Before you capture';

  @override
  String get captureConsentRights =>
      'I have permission to photograph this space, upload the photos and share the tour.';

  @override
  String get captureConsentUpload =>
      'Saving uploads the source photos and creates an unlisted share link for a new tour. The guided preview stays on this phone. Cloud stitching costs 5 credits per attempt. Retrying privacy processing is free.';

  @override
  String get captureStandardCamera => 'Use standard camera';

  @override
  String get captureConsentPrivacy =>
      'Cloud processing blurs faces and number plates by default. GPS or EXIF data can make the location public.';

  @override
  String get captureConsentAccept => 'I agree and want to continue';

  @override
  String get captureOwnerlessTitle => 'Unfinished capture on this phone';

  @override
  String get captureOwnerlessBody =>
      'This older capture has no account information. It cannot be opened. Remove its local files or keep them on this phone.';

  @override
  String get captureOwnerlessRemove => 'Remove from this phone';

  @override
  String get captureOwnerlessKeep => 'Keep files';

  @override
  String get captureOwnerlessError =>
      'Could not check the files on this phone. Try again.';

  @override
  String get capturePrivatePreview => 'Private preview saved on this phone';

  @override
  String get captureCameraInterrupted =>
      'The camera stopped. Your saved photos are safe.';

  @override
  String get capturePrivacyPending =>
      'Sharing is paused until the guided rooms pass privacy processing.';

  @override
  String get intakeTitle => 'Upload 360 photos';

  @override
  String get intakeConsentTitle => 'Before you choose photos';

  @override
  String get intakeRights =>
      'I have permission to use these photos, upload the originals and share the tour.';

  @override
  String get intakePrivacy =>
      'If uploaded, original photos and their metadata go to the server. Faces and number plates are blurred by default. GPS or EXIF data can make the location public.';

  @override
  String get intakeCost =>
      'Checking photos on this phone is free. Automatic tour assembly costs 10 credits per attempt.';

  @override
  String get intakeAccept => 'I agree. Choose photos';

  @override
  String get intakeInstructions =>
      'Choose one panorama per room. JPEG, PNG, WebP and HEIC files up to 200 MiB each are supported.';

  @override
  String get intakeHandoff =>
      'Upload creates an unlisted tour that anyone with the link can view. Leaving before upload removes the private copies from this phone.';

  @override
  String get intakeTourName => '360° photo tour';

  @override
  String get intakeUploadFailed =>
      'Couldn’t save this upload. Check your phone’s storage and try again.';

  @override
  String get intakePhotos => 'Photos';

  @override
  String get intakeFiles => 'Files';

  @override
  String get intakeRemove => 'Remove photo';

  @override
  String intakeUpload(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Upload $count photos',
      one: 'Upload 1 photo',
    );
    return '$_temp0';
  }

  @override
  String get intakeFull => 'Full 360° photo';

  @override
  String get intakePartial => 'Partial panorama';

  @override
  String get intakeUnknown => 'Check on upload';

  @override
  String get intakeInsta360 =>
      'Export as 360 photo from the Insta360 app first';

  @override
  String get intakeNotPanorama => 'Not a panorama';

  @override
  String get intakeTooLarge => 'The file or image dimensions are too large';

  @override
  String get intakeUnsupported => 'Choose a JPEG, PNG, WebP or HEIC photo';

  @override
  String get intakeReadFailed =>
      'Could not read the selected photo. Try again.';

  @override
  String get intakeClosed => 'Your account changed. Choose photos again.';

  @override
  String cloudFrames(int sent, int total) {
    return 'Uploading frames $sent/$total';
  }

  @override
  String get cloudPreparing => 'Preparing private upload';

  @override
  String get cloudStitching => 'Stitching the panorama';

  @override
  String get cloudFinishing => 'Checking privacy and preparing the tour';

  @override
  String get cloudReady => 'Refined panorama ready';

  @override
  String get cloudView => 'View';

  @override
  String get cloudRetry => 'Retry refinement';

  @override
  String get cloudConfirmRetry => 'Check and retry';

  @override
  String get cloudUseCurrent => 'Use current panorama';

  @override
  String get cloudPaid =>
      'We’ll check the previous attempt first. A new stitch costs 5 credits.';

  @override
  String get cloudFree =>
      'The panorama is stitched. Retrying privacy processing is free.';

  @override
  String get cloudQuality =>
      'The photos did not align well enough for a clear panorama.';

  @override
  String get cloudNotStitchable =>
      'These photos cannot be stitched. Capture the room again.';

  @override
  String get cloudQuota =>
      'There aren’t enough credits to refine this panorama.';

  @override
  String get cloudStorage => 'Upload storage is unavailable. Try again later.';

  @override
  String get cloudTimeout =>
      'Processing is taking longer than expected. Check again.';

  @override
  String get cloudLog =>
      'Capture details are unreadable. This preview stays on your phone.';

  @override
  String get cloudModeration =>
      'Sharing is paused for review. Your preview is still private.';

  @override
  String get cloudPrivacy => 'The privacy check could not finish.';

  @override
  String get cloudChanged =>
      'This tour changed elsewhere. Your edits are safe.';

  @override
  String get cloudFailure => 'Couldn’t finish refining this panorama.';

  @override
  String get cloudSignIn => 'Sign in again to resume this upload.';

  @override
  String get cloudActionFailed => 'Couldn’t save this change. Try again.';

  @override
  String get cloudPrivateHint =>
      'You can view and share this tour once it is published.';

  @override
  String get cloudViewTour => 'View 360°';

  @override
  String get cloudShareLink => 'Share link';

  @override
  String get cloudRooms => 'Rooms & hotspots';

  @override
  String get cloudFloorPlan => 'Floor plan';

  @override
  String get cloudAnalytics => 'Analytics';

  @override
  String get cloudDelete => 'Delete scan';

  @override
  String intakeUploaded(int sent, int total) {
    return 'Photos uploaded $sent/$total';
  }

  @override
  String intakeReadyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scenes ready',
      one: '1 scene ready',
    );
    return '$_temp0';
  }

  @override
  String intakeIssue(int index, String reason) {
    return 'Photo $index — $reason';
  }

  @override
  String get intakeAssembling => 'Assembling your tour';

  @override
  String get intakeAssemblySkipped =>
      'Automatic assembly couldn’t finish. You can share the ready scenes.';

  @override
  String get intakeAssemblyQuota =>
      'Not enough credits for assembly. You can share the ready scenes.';

  @override
  String get intakePublishing => 'Creating your share link';

  @override
  String get intakePublished => 'Tour ready to share';

  @override
  String get intakeChecking => 'Checking photos and preparing scenes';

  @override
  String get intakeNoScenes =>
      'None of these photos could be used. Choose other panoramas.';

  @override
  String get intakeProblem =>
      'Couldn’t complete the upload. Your private copies are on this phone.';

  @override
  String get intakeBadFile => 'The private copy is unavailable or has changed.';

  @override
  String get intakeRejected => 'Couldn’t prepare this photo.';

  @override
  String get intakeCancelled =>
      'Upload stopped. Delete this scan to remove the private copies.';

  @override
  String get intakeStop => 'Stop upload';

  @override
  String get intakeStopping => 'Stopping upload';

  @override
  String get intakeRetry => 'Retry upload';

  @override
  String get cloudDeletePending =>
      'Deletion is not confirmed. The link can still work. Check your connection and try again.';

  @override
  String get cloudDeleteRetry => 'Retry deletion';

  @override
  String get cloudRemoveTitle => 'Delete this scan?';

  @override
  String get cloudRemoveBody =>
      'This removes the local copies and requests removal of the tour and share link.';

  @override
  String get cloudRemoveAction => 'Delete';

  @override
  String get cloudNoAccess => 'Scan unavailable';
}
