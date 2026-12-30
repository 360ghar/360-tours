import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_hi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('hi'),
  ];

  /// Title of the settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Settings section that selects the app language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageSection;

  /// Language option: follow the phone language.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsLanguageSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the language. Try again.'**
  String get settingsLanguageSaveFailed;

  /// Settings section for where stitching runs.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get settingsProcessingSection;

  /// No description provided for @settingsProcessingSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the preference. Try again.'**
  String get settingsProcessingSaveFailed;

  /// No description provided for @settingsProcessingDeviceFirst.
  ///
  /// In en, this message translates to:
  /// **'Refine on this phone'**
  String get settingsProcessingDeviceFirst;

  /// No description provided for @settingsProcessingDeviceFirstHint.
  ///
  /// In en, this message translates to:
  /// **'Try OpenCV to improve seams in standard camera panoramas.'**
  String get settingsProcessingDeviceFirstHint;

  /// No description provided for @settingsProcessingCloudFirst.
  ///
  /// In en, this message translates to:
  /// **'Quick blend'**
  String get settingsProcessingCloudFirst;

  /// No description provided for @settingsProcessingCloudFirstHint.
  ///
  /// In en, this message translates to:
  /// **'Skip OpenCV for a faster standard camera stitch. Seams may be visible.'**
  String get settingsProcessingCloudFirstHint;

  /// No description provided for @settingsCaptureHardwareSection.
  ///
  /// In en, this message translates to:
  /// **'Capture hardware'**
  String get settingsCaptureHardwareSection;

  /// No description provided for @cloudWorldLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading tour…'**
  String get cloudWorldLoading;

  /// No description provided for @permissionLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Location access'**
  String get permissionLocationTitle;

  /// No description provided for @cloudWorldCheckRooms.
  ///
  /// In en, this message translates to:
  /// **'Check the room shapes and orientation before building.'**
  String get cloudWorldCheckRooms;

  /// No description provided for @cloudWorldConfirming.
  ///
  /// In en, this message translates to:
  /// **'Confirming the reviewed floor…'**
  String get cloudWorldConfirming;

  /// No description provided for @cloudWorldBuilding.
  ///
  /// In en, this message translates to:
  /// **'Building your model…'**
  String get cloudWorldBuilding;

  /// No description provided for @cloudWorldParsing.
  ///
  /// In en, this message translates to:
  /// **'Reading room measurements…'**
  String get cloudWorldParsing;

  /// No description provided for @cloudWorldChanged.
  ///
  /// In en, this message translates to:
  /// **'The plan changed. Review the latest version in your browser.'**
  String get cloudWorldChanged;

  /// No description provided for @cloudWorldIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Import interrupted. Start a new import with the original file.'**
  String get cloudWorldIncomplete;

  /// No description provided for @cloudWorldFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not finish this model. Your draft stays private.'**
  String get cloudWorldFailed;

  /// No description provided for @cloudWorldPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing private upload…'**
  String get cloudWorldPreparing;

  /// No description provided for @cloudWorldIllustrated.
  ///
  /// In en, this message translates to:
  /// **'AI visualisation — artist’s impression'**
  String get cloudWorldIllustrated;

  /// No description provided for @cloudWorldReviewAgain.
  ///
  /// In en, this message translates to:
  /// **'Review the current plan again.'**
  String get cloudWorldReviewAgain;

  /// No description provided for @cloudWorldConfirmPlan.
  ///
  /// In en, this message translates to:
  /// **'Confirm plan and build'**
  String get cloudWorldConfirmPlan;

  /// No description provided for @cloudWorldMapCredit.
  ///
  /// In en, this message translates to:
  /// **'© OpenStreetMap contributors'**
  String get cloudWorldMapCredit;

  /// No description provided for @intakeCancelProblem.
  ///
  /// In en, this message translates to:
  /// **'Could not stop the upload. Retry cancellation.'**
  String get intakeCancelProblem;

  /// No description provided for @intakeRetryStop.
  ///
  /// In en, this message translates to:
  /// **'Retry cancellation'**
  String get intakeRetryStop;

  /// No description provided for @cloudShareUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sharing is unavailable on this device.'**
  String get cloudShareUnavailable;

  /// No description provided for @cloudWorldReady.
  ///
  /// In en, this message translates to:
  /// **'Model ready. Review and publish it in your browser, signed in with the same account. Once it is published you can view and share it here.'**
  String get cloudWorldReady;

  /// No description provided for @cloudWorldReview.
  ///
  /// In en, this message translates to:
  /// **'Review in browser'**
  String get cloudWorldReview;

  /// No description provided for @cloudWorldEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit walkthrough'**
  String get cloudWorldEdit;

  /// No description provided for @cloudWorldView.
  ///
  /// In en, this message translates to:
  /// **'View published tour'**
  String get cloudWorldView;

  /// No description provided for @cloudWorldShare.
  ///
  /// In en, this message translates to:
  /// **'Share published tour'**
  String get cloudWorldShare;

  /// No description provided for @cloudWorldBrowserError.
  ///
  /// In en, this message translates to:
  /// **'Could not open the browser. Try again.'**
  String get cloudWorldBrowserError;

  /// No description provided for @cloudWorldUnreleased.
  ///
  /// In en, this message translates to:
  /// **'Publish the tour in the editor before viewing or sharing it.'**
  String get cloudWorldUnreleased;

  /// No description provided for @cloudWorldOffline.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the release. Check your connection and try again.'**
  String get cloudWorldOffline;

  /// No description provided for @capturePhoneFilesGuide.
  ///
  /// In en, this message translates to:
  /// **'Choose MOV or MP4 from Files (2–600 seconds, up to 4 GiB). On iPhone, use Share → Save to Files in Photos. The original uploads with any audio and metadata, without camera tracking. For tracking, record in the app with ARKit.'**
  String get capturePhoneFilesGuide;

  /// No description provided for @captureWalkShortcut.
  ///
  /// In en, this message translates to:
  /// **'Record a walkthrough'**
  String get captureWalkShortcut;

  /// No description provided for @captureWalkGuide.
  ///
  /// In en, this message translates to:
  /// **'Record a short, slow walk in landscape. Move several steps and turn gently as you walk. Keep familiar objects in view and avoid blank walls. A model may still fail. Camera poses are recorded without audio.'**
  String get captureWalkGuide;

  /// No description provided for @captureWalkLimited.
  ///
  /// In en, this message translates to:
  /// **'This clip has too little movement or too few turns to build a model. Nothing was uploaded. Save the original before leaving, or discard it and record a longer walk with gentle turns.'**
  String get captureWalkLimited;

  /// No description provided for @captureWalkExport.
  ///
  /// In en, this message translates to:
  /// **'Export unredacted video'**
  String get captureWalkExport;

  /// No description provided for @captureWalkExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export the video. Try again before leaving.'**
  String get captureWalkExportFailed;

  /// No description provided for @captureLidarConsent.
  ///
  /// In en, this message translates to:
  /// **'I have permission to scan this space.'**
  String get captureLidarConsent;

  /// No description provided for @captureLidarPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Keep people and private documents out of view. This scan stays on this device until you choose to share or upload it.'**
  String get captureLidarPrivacy;

  /// No description provided for @captureLidarMissingGeometry.
  ///
  /// In en, this message translates to:
  /// **'This scan lacks usable room geometry. You can still share the 3D scan. To build a tour, rescan the full floor and walls with a current version of RoomPlan.'**
  String get captureLidarMissingGeometry;

  /// No description provided for @cloudRoomPlanInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Choose a RoomPlan JSON file with floor outlines, walls and linked openings. You can also rescan the entire room.'**
  String get cloudRoomPlanInvalidInput;

  /// No description provided for @settingsLidarTitle.
  ///
  /// In en, this message translates to:
  /// **'LiDAR room scan'**
  String get settingsLidarTitle;

  /// No description provided for @settingsLidarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'iPhone Pro models'**
  String get settingsLidarSubtitle;

  /// No description provided for @settingsInsta360Title.
  ///
  /// In en, this message translates to:
  /// **'Insta360 camera'**
  String get settingsInsta360Title;

  /// No description provided for @settingsInsta360Searching.
  ///
  /// In en, this message translates to:
  /// **'Looking for a camera on this network…'**
  String get settingsInsta360Searching;

  /// No description provided for @settingsInsta360NoneFound.
  ///
  /// In en, this message translates to:
  /// **'None found. Join the camera\'s WiFi and reopen.'**
  String get settingsInsta360NoneFound;

  /// An Insta360 camera was found on the network.
  ///
  /// In en, this message translates to:
  /// **'{name} detected. SDK linkage pending (see plugin README).'**
  String settingsInsta360Detected(String name);

  /// No description provided for @settingsCaptureLabTitle.
  ///
  /// In en, this message translates to:
  /// **'Capture lab'**
  String get settingsCaptureLabTitle;

  /// No description provided for @settingsCaptureLabSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Record a capture log for stitch tests'**
  String get settingsCaptureLabSubtitle;

  /// No description provided for @captureCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get captureCancel;

  /// No description provided for @captureBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get captureBack;

  /// No description provided for @captureRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get captureRetry;

  /// Skip the current capture target.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get captureSkip;

  /// No description provided for @capturePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing camera and sensors…'**
  String get capturePreparing;

  /// No description provided for @captureCameraPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Camera access is required to scan a room.'**
  String get captureCameraPermissionRequired;

  /// Opens the phone settings of this app.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get captureOpenSettings;

  /// CaptureErrorKind.cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera is not available. Close other apps that use the camera, then try again.'**
  String get captureErrorCameraUnavailable;

  /// CaptureErrorKind.unexpected.
  ///
  /// In en, this message translates to:
  /// **'The camera stopped with an error. Try again.'**
  String get captureErrorUnexpected;

  /// No description provided for @captureResumeTitle.
  ///
  /// In en, this message translates to:
  /// **'Resume capture'**
  String get captureResumeTitle;

  /// A stored capture session cannot be resumed.
  ///
  /// In en, this message translates to:
  /// **'Unable to resume capture.\nStart a new capture.'**
  String get captureResumeFailed;

  /// No description provided for @captureResumeStartNew.
  ///
  /// In en, this message translates to:
  /// **'Start a new capture'**
  String get captureResumeStartNew;

  /// No description provided for @captureResumeOfferTitle.
  ///
  /// In en, this message translates to:
  /// **'Resume previous capture?'**
  String get captureResumeOfferTitle;

  /// No description provided for @captureResumeOfferBody.
  ///
  /// In en, this message translates to:
  /// **'You captured {frameCount} of {total} shots. Continue where you left off?'**
  String captureResumeOfferBody(int frameCount, int total);

  /// No description provided for @captureResumeDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get captureResumeDiscard;

  /// No description provided for @captureResumeContinue.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get captureResumeContinue;

  /// No description provided for @captureStayInPlace.
  ///
  /// In en, this message translates to:
  /// **'Stay in the same spot. Rotate only'**
  String get captureStayInPlace;

  /// No description provided for @captureRetakeMissingAngles.
  ///
  /// In en, this message translates to:
  /// **'Retake missing angles'**
  String get captureRetakeMissingAngles;

  /// Room or tour name when the user enters no name.
  ///
  /// In en, this message translates to:
  /// **'Untitled room'**
  String get captureUntitledRoom;

  /// No description provided for @captureInstructionIncomplete.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Capture incomplete. 1 angle needs to be retaken.} other{Capture incomplete. {count} angles need to be retaken.}}'**
  String captureInstructionIncomplete(int count);

  /// No description provided for @captureInstructionMoreAngles.
  ///
  /// In en, this message translates to:
  /// **'A few more angles are needed'**
  String get captureInstructionMoreAngles;

  /// No description provided for @captureInstructionMoreAnglesRotate.
  ///
  /// In en, this message translates to:
  /// **'A few more angles are needed — keep rotating'**
  String get captureInstructionMoreAnglesRotate;

  /// No description provided for @captureInstructionHoldStill.
  ///
  /// In en, this message translates to:
  /// **'Hold still…'**
  String get captureInstructionHoldStill;

  /// No description provided for @captureInstructionKeepSpot.
  ///
  /// In en, this message translates to:
  /// **'Keep the phone in the same spot'**
  String get captureInstructionKeepSpot;

  /// No description provided for @captureInstructionHold.
  ///
  /// In en, this message translates to:
  /// **'Hold…'**
  String get captureInstructionHold;

  /// No description provided for @captureInstructionUpright.
  ///
  /// In en, this message translates to:
  /// **'Hold the phone upright'**
  String get captureInstructionUpright;

  /// No description provided for @captureInstructionTurnRight.
  ///
  /// In en, this message translates to:
  /// **'Turn right'**
  String get captureInstructionTurnRight;

  /// No description provided for @captureInstructionTurnLeft.
  ///
  /// In en, this message translates to:
  /// **'Turn left'**
  String get captureInstructionTurnLeft;

  /// No description provided for @captureInstructionTiltUp.
  ///
  /// In en, this message translates to:
  /// **'Tilt up'**
  String get captureInstructionTiltUp;

  /// No description provided for @captureInstructionTiltDown.
  ///
  /// In en, this message translates to:
  /// **'Tilt down'**
  String get captureInstructionTiltDown;

  /// No description provided for @captureRejectTooBlurry.
  ///
  /// In en, this message translates to:
  /// **'Image unclear — hold the phone still and try again'**
  String get captureRejectTooBlurry;

  /// No description provided for @captureRejectTooDark.
  ///
  /// In en, this message translates to:
  /// **'Too dark — turn on a light, then try again'**
  String get captureRejectTooDark;

  /// No description provided for @captureRejectTooBright.
  ///
  /// In en, this message translates to:
  /// **'Too bright — point away from the window or light, then try again'**
  String get captureRejectTooBright;

  /// No description provided for @captureRejectUnstable.
  ///
  /// In en, this message translates to:
  /// **'Hold steady and try again'**
  String get captureRejectUnstable;

  /// No description provided for @captureRejectWrongOrientation.
  ///
  /// In en, this message translates to:
  /// **'Follow the guide and try again'**
  String get captureRejectWrongOrientation;

  /// No description provided for @captureRejectDuplicate.
  ///
  /// In en, this message translates to:
  /// **'That angle is already captured — follow the guide'**
  String get captureRejectDuplicate;

  /// No description provided for @capturePropertyLabel.
  ///
  /// In en, this message translates to:
  /// **'Linked property'**
  String get capturePropertyLabel;

  /// No description provided for @capturePropertyLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading properties…'**
  String get capturePropertyLoading;

  /// Property option: the tour links to no property.
  ///
  /// In en, this message translates to:
  /// **'Unlinked'**
  String get capturePropertyUnlinked;

  /// No description provided for @capturePropertyLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your properties. The tour stays unlinked.'**
  String get capturePropertyLoadFailed;

  /// No description provided for @captureReviewShotsCaptured.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shot captured} other{{count} shots captured}}'**
  String captureReviewShotsCaptured(int count);

  /// No description provided for @captureReviewIntro.
  ///
  /// In en, this message translates to:
  /// **'Name this room. Stitching starts right away and the share link is ready as soon as the upload finishes.'**
  String get captureReviewIntro;

  /// No description provided for @captureReviewSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 angle was skipped — the tour may have gaps.} other{{count} angles were skipped — the tour may have gaps.}}'**
  String captureReviewSkipped(int count);

  /// No description provided for @captureReviewLowQuality.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shot was low quality.} other{{count} shots were low quality.}}'**
  String captureReviewLowQuality(int count);

  /// No description provided for @captureReviewAllGood.
  ///
  /// In en, this message translates to:
  /// **'All {count} angles captured — looks good to stitch.'**
  String captureReviewAllGood(int count);

  /// No description provided for @captureReviewRetakeMissing.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Retake missing angle} other{Retake missing angles}}'**
  String captureReviewRetakeMissing(int count);

  /// Example room name in the name field.
  ///
  /// In en, this message translates to:
  /// **'Living room'**
  String get captureReviewNameHint;

  /// No description provided for @captureReviewSave.
  ///
  /// In en, this message translates to:
  /// **'Save scan'**
  String get captureReviewSave;

  /// No description provided for @captureReviewSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get captureReviewSaving;

  /// A deep link named a property that the user does not own.
  ///
  /// In en, this message translates to:
  /// **'This property is not in your list. The tour stays unlinked.'**
  String get captureReviewPropertyNotInList;

  /// Title of the capture mode picker. No option is preselected.
  ///
  /// In en, this message translates to:
  /// **'Choose a capture mode'**
  String get modePickerTitle;

  /// No description provided for @modePickerBody.
  ///
  /// In en, this message translates to:
  /// **'The app remembers your choice for the next capture.'**
  String get modePickerBody;

  /// Capture mode A: ARKit and the main lens.
  ///
  /// In en, this message translates to:
  /// **'Precise'**
  String get modePrecise;

  /// One-line explanation of the Precise mode.
  ///
  /// In en, this message translates to:
  /// **'Main lens with ARKit tracking. More photos, and a check that the phone stays in one spot.'**
  String get modePreciseExplanation;

  /// Capture mode B: ultra-wide lens and the motion sensors.
  ///
  /// In en, this message translates to:
  /// **'Quick'**
  String get modeQuick;

  /// One-line explanation of the Quick mode.
  ///
  /// In en, this message translates to:
  /// **'Ultra-wide lens with the motion sensors. Fewer photos, so it is faster.'**
  String get modeQuickExplanation;

  /// ModeBlockReason.needsIos16.
  ///
  /// In en, this message translates to:
  /// **'Needs iOS 16 or later.'**
  String get modeBlockNeedsIos16;

  /// ModeBlockReason.arkitUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This iPhone cannot take high-resolution ARKit photos.'**
  String get modeBlockArkitUnavailable;

  /// ModeBlockReason.noUltraWideCamera.
  ///
  /// In en, this message translates to:
  /// **'This iPhone has no ultra-wide camera.'**
  String get modeBlockNoUltraWideCamera;

  /// ModeBlockReason.noMotionSensors.
  ///
  /// In en, this message translates to:
  /// **'The motion sensors are not available.'**
  String get modeBlockNoMotionSensors;

  /// Opens the mode picker again before the first photo.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get modeChipChange;

  /// No description provided for @guidedStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting the camera…'**
  String get guidedStarting;

  /// GuidedPrompt.findTarget.
  ///
  /// In en, this message translates to:
  /// **'Turn to the dot'**
  String get guidedFindTarget;

  /// GuidedPrompt.holdStill.
  ///
  /// In en, this message translates to:
  /// **'Hold still…'**
  String get guidedHoldStill;

  /// GuidedPrompt.moveBack: more than 4 cm from the capture point; photos stop.
  ///
  /// In en, this message translates to:
  /// **'Move the phone back to the capture point'**
  String get guidedMoveBack;

  /// GuidedPrompt.pivotDrift: 2 to 4 cm from the capture point.
  ///
  /// In en, this message translates to:
  /// **'Keep the phone in the same spot'**
  String get guidedPivotDrift;

  /// GuidedPrompt.trackingLost.
  ///
  /// In en, this message translates to:
  /// **'Tracking is lost. Point at a part of the room with detail'**
  String get guidedTrackingLost;

  /// GuidedPrompt.trackingLimited.
  ///
  /// In en, this message translates to:
  /// **'Tracking is limited. Turn slowly'**
  String get guidedTrackingLimited;

  /// GuidedPrompt.stepBack.
  ///
  /// In en, this message translates to:
  /// **'Step back for the floor photo'**
  String get guidedStepBack;

  /// GuidedPrompt.captureFailed.
  ///
  /// In en, this message translates to:
  /// **'The photo failed. Hold still to try again'**
  String get guidedCaptureFailed;

  /// GuidedPrompt.needMoreShots.
  ///
  /// In en, this message translates to:
  /// **'More photos are needed. Shoot the skipped dots'**
  String get guidedNeedMoreShots;

  /// The exposure lock before the first photo failed.
  ///
  /// In en, this message translates to:
  /// **'Exposure is not locked'**
  String get guidedLockFailed;

  /// No description provided for @guidedExposureLocked.
  ///
  /// In en, this message translates to:
  /// **'Exposure locked'**
  String get guidedExposureLocked;

  /// The exposure is locked, but the 50 Hz antibanding snap was not applied.
  ///
  /// In en, this message translates to:
  /// **'Exposure locked. The 50 Hz flicker guard is not applied'**
  String get guidedAntibandingNotApplied;

  /// Tooltip of the manual shutter.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get guidedShutter;

  /// Ends the capture early (at least 4 photos).
  ///
  /// In en, this message translates to:
  /// **'Finish'**
  String get guidedFinish;

  /// No description provided for @guidedStepBackTitle.
  ///
  /// In en, this message translates to:
  /// **'Floor photo'**
  String get guidedStepBackTitle;

  /// No description provided for @guidedStepBackBody.
  ///
  /// In en, this message translates to:
  /// **'Take one step back. Hold the phone over the spot where you stood and point it at the floor.'**
  String get guidedStepBackBody;

  /// No description provided for @guidedStepBackReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get guidedStepBackReady;

  /// No description provided for @guidedReanchorTitle.
  ///
  /// In en, this message translates to:
  /// **'Line up again'**
  String get guidedReanchorTitle;

  /// No description provided for @guidedReanchorBody.
  ///
  /// In en, this message translates to:
  /// **'Stand where you stood before. Point the phone at the spot in this photo, hold still, then tap Continue.'**
  String get guidedReanchorBody;

  /// No description provided for @guidedReanchorContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get guidedReanchorContinue;

  /// The app went to the background during a capture.
  ///
  /// In en, this message translates to:
  /// **'Capture paused'**
  String get guidedPaused;

  /// No description provided for @guidedChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking your photos…'**
  String get guidedChecking;

  /// No description provided for @guidedResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Check the result'**
  String get guidedResultsTitle;

  /// No description provided for @guidedResultsCoverage.
  ///
  /// In en, this message translates to:
  /// **'{percent}% of the room is covered'**
  String guidedResultsCoverage(int percent);

  /// Photos that leave a gap or overlap no other photo (WeakReason coverage or isolated). The residual reason is advice: guidedResultsAdvice.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No weak photos} =1{1 weak photo} other{{count} weak photos}}'**
  String guidedResultsWeak(int count);

  /// No description provided for @guidedResultsSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo was skipped} other{{count} photos were skipped}}'**
  String guidedResultsSkipped(int count);

  /// No description provided for @guidedResultsHint.
  ///
  /// In en, this message translates to:
  /// **'Weak photos leave a gap or do not overlap the photos next to them. Re-shoot them while you are still in the room.'**
  String get guidedResultsHint;

  /// Photos that only the overlap residual flags (WeakReason residual). The check can be wrong, so this is advice, not a weak photo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo may not line up exactly with the photos next to it. You can re-shoot it while you are still in the room, or continue.} other{{count} photos may not line up exactly with the photos next to them. You can re-shoot them while you are still in the room, or continue.}}'**
  String guidedResultsAdvice(int count);

  /// No description provided for @guidedResultsReshoot.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Re-shoot 1 photo} other{Re-shoot {count} photos}}'**
  String guidedResultsReshoot(int count);

  /// No description provided for @guidedResultsUseAnyway.
  ///
  /// In en, this message translates to:
  /// **'Use anyway'**
  String get guidedResultsUseAnyway;

  /// Results with nothing to re-shoot: go to the name step.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get guidedResultsContinue;

  /// GuidedError.modeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This capture mode cannot run on this phone.'**
  String get guidedErrorModeUnavailable;

  /// GuidedError.permissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera and motion access are needed. Allow them in Settings.'**
  String get guidedErrorPermissionDenied;

  /// GuidedError.cameraFailed.
  ///
  /// In en, this message translates to:
  /// **'The camera could not start. Try again.'**
  String get guidedErrorCameraFailed;

  /// GuidedError.stitchFailed. The photos stay on the phone.
  ///
  /// In en, this message translates to:
  /// **'The photos could not be checked. Try again.'**
  String get guidedErrorStitchFailed;

  /// GuidedError.saveFailed.
  ///
  /// In en, this message translates to:
  /// **'The capture could not be saved. Try again.'**
  String get guidedErrorSaveFailed;

  /// Settings section for the signed-in account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccountSection;

  /// Settings tile and title of the account deletion screen.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDeleteTitle;

  /// Subtitle of the Delete account tile in Settings.
  ///
  /// In en, this message translates to:
  /// **'Delete your 360ghar account and the captures on this phone'**
  String get accountDeleteSubtitle;

  /// Heading of the list of what account deletion does.
  ///
  /// In en, this message translates to:
  /// **'When you delete your account:'**
  String get accountDeleteIntro;

  /// The backend deletes the shared 360ghar account. Do not promise anything about published tours.
  ///
  /// In en, this message translates to:
  /// **'Your 360ghar account is deleted. All 360ghar apps use this account.'**
  String get accountDeleteAllApps;

  /// No description provided for @accountDeleteSignIn.
  ///
  /// In en, this message translates to:
  /// **'You cannot sign in with this account again.'**
  String get accountDeleteSignIn;

  /// No description provided for @accountDeletePersonalDetails.
  ///
  /// In en, this message translates to:
  /// **'Your personal details are removed.'**
  String get accountDeletePersonalDetails;

  /// No description provided for @accountDeleteLocalCaptures.
  ///
  /// In en, this message translates to:
  /// **'The captures stored on this phone are deleted, also the ones that are not uploaded.'**
  String get accountDeleteLocalCaptures;

  /// No description provided for @accountDeleteCannotUndo.
  ///
  /// In en, this message translates to:
  /// **'You cannot undo this.'**
  String get accountDeleteCannotUndo;

  /// Destructive button. It opens the confirm dialog.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get accountDeleteButton;

  /// No description provided for @accountDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get accountDeleteConfirmTitle;

  /// No description provided for @accountDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Your 360ghar account and the captures on this phone are deleted. You cannot undo this.'**
  String get accountDeleteConfirmBody;

  /// No description provided for @accountDeleteCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get accountDeleteCancel;

  /// Confirms the account deletion.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get accountDeleteConfirmAction;

  /// No description provided for @accountDeleteProgress.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account…'**
  String get accountDeleteProgress;

  /// The server answered 503.
  ///
  /// In en, this message translates to:
  /// **'Account deletion is not available now. Try again in a moment.'**
  String get accountDeleteErrorUnavailable;

  /// No response arrived.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check your connection and try again.'**
  String get accountDeleteErrorOffline;

  /// Any other error.
  ///
  /// In en, this message translates to:
  /// **'Could not delete your account. Try again.'**
  String get accountDeleteErrorFailed;

  /// Shown with each deletion error.
  ///
  /// In en, this message translates to:
  /// **'Your account and the data on this phone did not change.'**
  String get accountDeleteErrorKept;

  /// No description provided for @accountDeleteRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get accountDeleteRetry;

  /// No description provided for @accountDeleteDone.
  ///
  /// In en, this message translates to:
  /// **'Your account is deleted.'**
  String get accountDeleteDone;

  /// Shown after the deletion if the app did not sign out.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get accountDeleteSignOut;

  /// Title of the dialog before the Android camera permission prompt.
  ///
  /// In en, this message translates to:
  /// **'Camera access'**
  String get permissionRationaleTitle;

  /// Equal to permission_camera_rationale in android/app/src/main/res/values*/strings.xml (permission_strings_test).
  ///
  /// In en, this message translates to:
  /// **'360 Tours uses the camera to take 360° photos of rooms for virtual tours.'**
  String get permissionCameraRationale;

  /// Equal to permission_photos_rationale in strings.xml.
  ///
  /// In en, this message translates to:
  /// **'360 Tours uses your photo library to add your 360° photos to a tour and to save panoramas.'**
  String get permissionPhotosRationale;

  /// Equal to permission_location_rationale in strings.xml.
  ///
  /// In en, this message translates to:
  /// **'360 Tours uses your location at the start of a capture to place the tour on the property map.'**
  String get permissionLocationRationale;

  /// Closes the rationale and opens the system permission prompt.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get permissionRationaleContinue;

  /// No description provided for @permissionRationaleNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get permissionRationaleNotNow;

  /// No description provided for @captureConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you capture'**
  String get captureConsentTitle;

  /// No description provided for @captureConsentRights.
  ///
  /// In en, this message translates to:
  /// **'I have permission to photograph this space, upload the photos and share the tour.'**
  String get captureConsentRights;

  /// No description provided for @captureConsentUpload.
  ///
  /// In en, this message translates to:
  /// **'Saving uploads the source photos and creates an unlisted share link for a new tour. The guided preview stays on this phone. Cloud stitching costs 5 credits per attempt. Retrying privacy processing is free.'**
  String get captureConsentUpload;

  /// No description provided for @captureStandardCamera.
  ///
  /// In en, this message translates to:
  /// **'Use standard camera'**
  String get captureStandardCamera;

  /// No description provided for @captureConsentPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Cloud processing blurs faces and number plates by default. GPS or EXIF data can make the location public.'**
  String get captureConsentPrivacy;

  /// No description provided for @captureConsentAccept.
  ///
  /// In en, this message translates to:
  /// **'I agree and want to continue'**
  String get captureConsentAccept;

  /// No description provided for @captureOwnerlessTitle.
  ///
  /// In en, this message translates to:
  /// **'Unfinished capture on this phone'**
  String get captureOwnerlessTitle;

  /// No description provided for @captureOwnerlessBody.
  ///
  /// In en, this message translates to:
  /// **'This older capture has no account information. It cannot be opened. Remove its local files or keep them on this phone.'**
  String get captureOwnerlessBody;

  /// No description provided for @captureOwnerlessRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from this phone'**
  String get captureOwnerlessRemove;

  /// No description provided for @captureOwnerlessKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep files'**
  String get captureOwnerlessKeep;

  /// No description provided for @captureOwnerlessError.
  ///
  /// In en, this message translates to:
  /// **'Could not check the files on this phone. Try again.'**
  String get captureOwnerlessError;

  /// No description provided for @capturePrivatePreview.
  ///
  /// In en, this message translates to:
  /// **'Private preview saved on this phone'**
  String get capturePrivatePreview;

  /// No description provided for @captureCameraInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The camera stopped. Your saved photos are safe.'**
  String get captureCameraInterrupted;

  /// No description provided for @capturePrivacyPending.
  ///
  /// In en, this message translates to:
  /// **'Sharing is paused until the guided rooms pass privacy processing.'**
  String get capturePrivacyPending;

  /// No description provided for @intakeTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload 360 photos'**
  String get intakeTitle;

  /// No description provided for @intakeConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you choose photos'**
  String get intakeConsentTitle;

  /// No description provided for @intakeRights.
  ///
  /// In en, this message translates to:
  /// **'I have permission to use these photos, upload the originals and share the tour.'**
  String get intakeRights;

  /// No description provided for @intakePrivacy.
  ///
  /// In en, this message translates to:
  /// **'If uploaded, original photos and their metadata go to the server. Faces and number plates are blurred by default. GPS or EXIF data can make the location public.'**
  String get intakePrivacy;

  /// No description provided for @intakeCost.
  ///
  /// In en, this message translates to:
  /// **'Checking photos on this phone is free. Automatic tour assembly costs 10 credits per attempt.'**
  String get intakeCost;

  /// No description provided for @intakeAccept.
  ///
  /// In en, this message translates to:
  /// **'I agree. Choose photos'**
  String get intakeAccept;

  /// No description provided for @intakeInstructions.
  ///
  /// In en, this message translates to:
  /// **'Choose one panorama per room. JPEG, PNG, WebP and HEIC files up to 200 MiB each are supported.'**
  String get intakeInstructions;

  /// No description provided for @intakeHandoff.
  ///
  /// In en, this message translates to:
  /// **'Upload creates an unlisted tour that anyone with the link can view. Leaving before upload removes the private copies from this phone.'**
  String get intakeHandoff;

  /// No description provided for @intakeTourName.
  ///
  /// In en, this message translates to:
  /// **'360° photo tour'**
  String get intakeTourName;

  /// No description provided for @intakeUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this upload. Check your phone’s storage and try again.'**
  String get intakeUploadFailed;

  /// No description provided for @intakePhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get intakePhotos;

  /// No description provided for @intakeFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get intakeFiles;

  /// No description provided for @intakeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get intakeRemove;

  /// Number of accepted panorama files
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Upload 1 photo} other{Upload {count} photos}}'**
  String intakeUpload(int count);

  /// No description provided for @intakeFull.
  ///
  /// In en, this message translates to:
  /// **'Full 360° photo'**
  String get intakeFull;

  /// No description provided for @intakePartial.
  ///
  /// In en, this message translates to:
  /// **'Partial panorama'**
  String get intakePartial;

  /// No description provided for @intakeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Check on upload'**
  String get intakeUnknown;

  /// No description provided for @intakeInsta360.
  ///
  /// In en, this message translates to:
  /// **'Export as 360 photo from the Insta360 app first'**
  String get intakeInsta360;

  /// No description provided for @intakeNotPanorama.
  ///
  /// In en, this message translates to:
  /// **'Not a panorama'**
  String get intakeNotPanorama;

  /// No description provided for @intakeTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file or image dimensions are too large'**
  String get intakeTooLarge;

  /// No description provided for @intakeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Choose a JPEG, PNG, WebP or HEIC photo'**
  String get intakeUnsupported;

  /// No description provided for @intakeReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the selected photo. Try again.'**
  String get intakeReadFailed;

  /// No description provided for @intakeClosed.
  ///
  /// In en, this message translates to:
  /// **'Your account changed. Choose photos again.'**
  String get intakeClosed;

  /// No description provided for @cloudFrames.
  ///
  /// In en, this message translates to:
  /// **'Uploading frames {sent}/{total}'**
  String cloudFrames(int sent, int total);

  /// No description provided for @cloudPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing private upload'**
  String get cloudPreparing;

  /// No description provided for @cloudStitching.
  ///
  /// In en, this message translates to:
  /// **'Stitching the panorama'**
  String get cloudStitching;

  /// No description provided for @cloudFinishing.
  ///
  /// In en, this message translates to:
  /// **'Checking privacy and preparing the tour'**
  String get cloudFinishing;

  /// No description provided for @cloudReady.
  ///
  /// In en, this message translates to:
  /// **'Refined panorama ready'**
  String get cloudReady;

  /// No description provided for @cloudView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get cloudView;

  /// No description provided for @cloudRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry refinement'**
  String get cloudRetry;

  /// No description provided for @cloudConfirmRetry.
  ///
  /// In en, this message translates to:
  /// **'Check and retry'**
  String get cloudConfirmRetry;

  /// No description provided for @cloudUseCurrent.
  ///
  /// In en, this message translates to:
  /// **'Use current panorama'**
  String get cloudUseCurrent;

  /// No description provided for @cloudPaid.
  ///
  /// In en, this message translates to:
  /// **'We’ll check the previous attempt first. A new stitch costs 5 credits.'**
  String get cloudPaid;

  /// No description provided for @cloudFree.
  ///
  /// In en, this message translates to:
  /// **'The panorama is stitched. Retrying privacy processing is free.'**
  String get cloudFree;

  /// No description provided for @cloudQuality.
  ///
  /// In en, this message translates to:
  /// **'The photos did not align well enough for a clear panorama.'**
  String get cloudQuality;

  /// No description provided for @cloudNotStitchable.
  ///
  /// In en, this message translates to:
  /// **'These photos cannot be stitched. Capture the room again.'**
  String get cloudNotStitchable;

  /// No description provided for @cloudQuota.
  ///
  /// In en, this message translates to:
  /// **'There aren’t enough credits to refine this panorama.'**
  String get cloudQuota;

  /// No description provided for @cloudStorage.
  ///
  /// In en, this message translates to:
  /// **'Upload storage is unavailable. Try again later.'**
  String get cloudStorage;

  /// No description provided for @cloudTimeout.
  ///
  /// In en, this message translates to:
  /// **'Processing is taking longer than expected. Check again.'**
  String get cloudTimeout;

  /// No description provided for @cloudLog.
  ///
  /// In en, this message translates to:
  /// **'Capture details are unreadable. This preview stays on your phone.'**
  String get cloudLog;

  /// No description provided for @cloudModeration.
  ///
  /// In en, this message translates to:
  /// **'Sharing is paused for review. Your preview is still private.'**
  String get cloudModeration;

  /// No description provided for @cloudPrivacy.
  ///
  /// In en, this message translates to:
  /// **'The privacy check could not finish.'**
  String get cloudPrivacy;

  /// No description provided for @cloudChanged.
  ///
  /// In en, this message translates to:
  /// **'This tour changed elsewhere. Your edits are safe.'**
  String get cloudChanged;

  /// No description provided for @cloudFailure.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t finish refining this panorama.'**
  String get cloudFailure;

  /// No description provided for @cloudSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in again to resume this upload.'**
  String get cloudSignIn;

  /// No description provided for @cloudActionFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this change. Try again.'**
  String get cloudActionFailed;

  /// No description provided for @cloudPrivateHint.
  ///
  /// In en, this message translates to:
  /// **'You can view and share this tour once it is published.'**
  String get cloudPrivateHint;

  /// No description provided for @cloudViewTour.
  ///
  /// In en, this message translates to:
  /// **'View 360°'**
  String get cloudViewTour;

  /// No description provided for @cloudShareLink.
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get cloudShareLink;

  /// No description provided for @cloudRooms.
  ///
  /// In en, this message translates to:
  /// **'Rooms & hotspots'**
  String get cloudRooms;

  /// No description provided for @cloudFloorPlan.
  ///
  /// In en, this message translates to:
  /// **'Floor plan'**
  String get cloudFloorPlan;

  /// No description provided for @cloudAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Analytics'**
  String get cloudAnalytics;

  /// No description provided for @cloudDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete scan'**
  String get cloudDelete;

  /// No description provided for @intakeUploaded.
  ///
  /// In en, this message translates to:
  /// **'Photos uploaded {sent}/{total}'**
  String intakeUploaded(int sent, int total);

  /// No description provided for @intakeReadyCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 scene ready} other{{count} scenes ready}}'**
  String intakeReadyCount(int count);

  /// No description provided for @intakeIssue.
  ///
  /// In en, this message translates to:
  /// **'Photo {index} — {reason}'**
  String intakeIssue(int index, String reason);

  /// No description provided for @intakeAssembling.
  ///
  /// In en, this message translates to:
  /// **'Assembling your tour'**
  String get intakeAssembling;

  /// No description provided for @intakeAssemblySkipped.
  ///
  /// In en, this message translates to:
  /// **'Automatic assembly couldn’t finish. You can share the ready scenes.'**
  String get intakeAssemblySkipped;

  /// No description provided for @intakeAssemblyQuota.
  ///
  /// In en, this message translates to:
  /// **'Not enough credits for assembly. You can share the ready scenes.'**
  String get intakeAssemblyQuota;

  /// No description provided for @intakePublishing.
  ///
  /// In en, this message translates to:
  /// **'Creating your share link'**
  String get intakePublishing;

  /// No description provided for @intakePublished.
  ///
  /// In en, this message translates to:
  /// **'Tour ready to share'**
  String get intakePublished;

  /// No description provided for @intakeChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking photos and preparing scenes'**
  String get intakeChecking;

  /// No description provided for @intakeNoScenes.
  ///
  /// In en, this message translates to:
  /// **'None of these photos could be used. Choose other panoramas.'**
  String get intakeNoScenes;

  /// No description provided for @intakeProblem.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t complete the upload. Your private copies are on this phone.'**
  String get intakeProblem;

  /// No description provided for @intakeBadFile.
  ///
  /// In en, this message translates to:
  /// **'The private copy is unavailable or has changed.'**
  String get intakeBadFile;

  /// No description provided for @intakeRejected.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t prepare this photo.'**
  String get intakeRejected;

  /// No description provided for @intakeCancelled.
  ///
  /// In en, this message translates to:
  /// **'Upload stopped. Delete this scan to remove the private copies.'**
  String get intakeCancelled;

  /// No description provided for @intakeStop.
  ///
  /// In en, this message translates to:
  /// **'Stop upload'**
  String get intakeStop;

  /// No description provided for @intakeStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping upload'**
  String get intakeStopping;

  /// No description provided for @intakeRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry upload'**
  String get intakeRetry;

  /// No description provided for @cloudDeletePending.
  ///
  /// In en, this message translates to:
  /// **'Deletion is not confirmed. The link can still work. Check your connection and try again.'**
  String get cloudDeletePending;

  /// No description provided for @cloudDeleteRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry deletion'**
  String get cloudDeleteRetry;

  /// No description provided for @cloudRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this scan?'**
  String get cloudRemoveTitle;

  /// No description provided for @cloudRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the local copies and requests removal of the tour and share link.'**
  String get cloudRemoveBody;

  /// No description provided for @cloudRemoveAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get cloudRemoveAction;

  /// No description provided for @cloudNoAccess.
  ///
  /// In en, this message translates to:
  /// **'Scan unavailable'**
  String get cloudNoAccess;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'hi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'hi':
      return AppLocalizationsHi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
