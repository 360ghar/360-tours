import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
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
  /// **'On-device first'**
  String get settingsProcessingDeviceFirst;

  /// No description provided for @settingsProcessingDeviceFirstHint.
  ///
  /// In en, this message translates to:
  /// **'Stitch on the phone; the cloud only steps in when that fails.'**
  String get settingsProcessingDeviceFirstHint;

  /// No description provided for @settingsProcessingCloudFirst.
  ///
  /// In en, this message translates to:
  /// **'Cloud first'**
  String get settingsProcessingCloudFirst;

  /// No description provided for @settingsProcessingCloudFirstHint.
  ///
  /// In en, this message translates to:
  /// **'Ship raw frames to the backend stitcher. Better on older phones; needs a connection.'**
  String get settingsProcessingCloudFirstHint;

  /// No description provided for @settingsCaptureHardwareSection.
  ///
  /// In en, this message translates to:
  /// **'Capture hardware'**
  String get settingsCaptureHardwareSection;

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
