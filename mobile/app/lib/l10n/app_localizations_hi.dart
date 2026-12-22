// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get settingsTitle => 'सेटिंग्स';

  @override
  String get settingsLanguageSection => 'भाषा';

  @override
  String get settingsLanguageSystem => 'सिस्टम डिफ़ॉल्ट';

  @override
  String get settingsLanguageSaveFailed =>
      'भाषा सेव नहीं हो सकी। फिर से कोशिश करें।';

  @override
  String get settingsProcessingSection => 'प्रोसेसिंग';

  @override
  String get settingsProcessingSaveFailed =>
      'पसंद सेव नहीं हो सकी। फिर से कोशिश करें।';

  @override
  String get settingsProcessingDeviceFirst => 'पहले फ़ोन पर';

  @override
  String get settingsProcessingDeviceFirstHint =>
      'फ़ोटो फ़ोन पर ही जोड़ी जाती हैं; ऐसा न हो पाने पर ही क्लाउड मदद करता है।';

  @override
  String get settingsProcessingCloudFirst => 'पहले क्लाउड';

  @override
  String get settingsProcessingCloudFirstHint =>
      'मूल फ़ोटो जोड़ने के लिए सर्वर पर भेजें। पुराने फ़ोन के लिए बेहतर; इंटरनेट कनेक्शन चाहिए।';

  @override
  String get settingsCaptureHardwareSection => 'कैप्चर हार्डवेयर';

  @override
  String get settingsLidarTitle => 'LiDAR रूम स्कैन';

  @override
  String get settingsLidarSubtitle => 'iPhone Pro मॉडल';

  @override
  String get settingsInsta360Title => 'Insta360 कैमरा';

  @override
  String get settingsInsta360Searching => 'इस नेटवर्क पर कैमरा खोजा जा रहा है…';

  @override
  String get settingsInsta360NoneFound =>
      'कोई कैमरा नहीं मिला। कैमरे के WiFi से जुड़ें और फिर से खोलें।';

  @override
  String settingsInsta360Detected(String name) {
    return '$name मिला। SDK लिंक होना बाकी है (प्लगिन README देखें)।';
  }

  @override
  String get settingsCaptureLabTitle => 'कैप्चर लैब';

  @override
  String get settingsCaptureLabSubtitle =>
      'स्टिच टेस्ट के लिए कैप्चर लॉग रिकॉर्ड करें';

  @override
  String get captureCancel => 'रद्द करें';

  @override
  String get captureBack => 'वापस';

  @override
  String get captureRetry => 'फिर से कोशिश करें';

  @override
  String get captureSkip => 'छोड़ें';

  @override
  String get capturePreparing => 'कैमरा और सेंसर तैयार हो रहे हैं…';

  @override
  String get captureCameraPermissionRequired =>
      'कमरा स्कैन करने के लिए कैमरे की अनुमति ज़रूरी है।';

  @override
  String get captureOpenSettings => 'सेटिंग्स खोलें';

  @override
  String get captureErrorCameraUnavailable =>
      'कैमरा उपलब्ध नहीं है। कैमरा इस्तेमाल करने वाले दूसरे ऐप बंद करें, फिर से कोशिश करें।';

  @override
  String get captureErrorUnexpected =>
      'कैमरा एक गड़बड़ी के कारण रुक गया। फिर से कोशिश करें।';

  @override
  String get captureResumeTitle => 'कैप्चर फिर से शुरू करें';

  @override
  String get captureResumeFailed =>
      'कैप्चर फिर से शुरू नहीं हो सका।\nनया कैप्चर शुरू करें।';

  @override
  String get captureResumeStartNew => 'नया कैप्चर शुरू करें';

  @override
  String get captureResumeOfferTitle => 'पिछला कैप्चर जारी रखें?';

  @override
  String captureResumeOfferBody(int frameCount, int total) {
    return 'आपने $total में से $frameCount फ़ोटो ली हैं। जहाँ छोड़ा था, वहीं से जारी रखें?';
  }

  @override
  String get captureResumeDiscard => 'हटाएँ';

  @override
  String get captureResumeContinue => 'जारी रखें';

  @override
  String get captureStayInPlace => 'एक ही जगह पर रहें। सिर्फ़ घूमें';

  @override
  String get captureRetakeMissingAngles => 'छूटे हुए कोण फिर से लें';

  @override
  String get captureUntitledRoom => 'बिना नाम का कमरा';

  @override
  String captureInstructionIncomplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'कैप्चर अधूरा है। $count कोण फिर से लेने हैं।',
      one: 'कैप्चर अधूरा है। 1 कोण फिर से लेना है।',
    );
    return '$_temp0';
  }

  @override
  String get captureInstructionMoreAngles => 'कुछ और कोण चाहिए';

  @override
  String get captureInstructionMoreAnglesRotate =>
      'कुछ और कोण चाहिए — घूमते रहें';

  @override
  String get captureInstructionHoldStill => 'स्थिर रखें…';

  @override
  String get captureInstructionKeepSpot => 'फ़ोन को एक ही जगह पर रखें';

  @override
  String get captureInstructionHold => 'रुकें…';

  @override
  String get captureInstructionUpright => 'फ़ोन को सीधा पकड़ें';

  @override
  String get captureInstructionTurnRight => 'दाएँ घूमें';

  @override
  String get captureInstructionTurnLeft => 'बाएँ घूमें';

  @override
  String get captureInstructionTiltUp => 'ऊपर झुकाएँ';

  @override
  String get captureInstructionTiltDown => 'नीचे झुकाएँ';

  @override
  String get captureRejectTooBlurry =>
      'फ़ोटो साफ़ नहीं है — फ़ोन स्थिर रखें और फिर से कोशिश करें';

  @override
  String get captureRejectTooDark =>
      'बहुत अँधेरा है — लाइट जलाएँ, फिर से कोशिश करें';

  @override
  String get captureRejectTooBright =>
      'बहुत ज़्यादा रोशनी है — खिड़की या लाइट से हटकर रखें, फिर से कोशिश करें';

  @override
  String get captureRejectUnstable => 'फ़ोन स्थिर रखें और फिर से कोशिश करें';

  @override
  String get captureRejectWrongOrientation =>
      'गाइड का पालन करें और फिर से कोशिश करें';

  @override
  String get captureRejectDuplicate =>
      'यह कोण पहले ही ले लिया गया है — गाइड का पालन करें';

  @override
  String get capturePropertyLabel => 'जुड़ी हुई प्रॉपर्टी';

  @override
  String get capturePropertyLoading => 'प्रॉपर्टी लोड हो रही हैं…';

  @override
  String get capturePropertyUnlinked => 'किसी से नहीं जुड़ी';

  @override
  String get capturePropertyLoadFailed =>
      'आपकी प्रॉपर्टी लोड नहीं हो सकीं। टूर किसी प्रॉपर्टी से नहीं जुड़ेगा।';

  @override
  String captureReviewShotsCaptured(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ोटो ली गईं',
      one: '1 फ़ोटो ली गई',
    );
    return '$_temp0';
  }

  @override
  String get captureReviewIntro =>
      'इस कमरे का नाम दें। फ़ोटो जोड़ने का काम तुरंत शुरू होता है, और अपलोड पूरा होते ही शेयर लिंक तैयार हो जाता है।';

  @override
  String captureReviewSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count कोण छोड़े गए — टूर में खाली जगह रह सकती है।',
      one: '1 कोण छोड़ा गया — टूर में खाली जगह रह सकती है।',
    );
    return '$_temp0';
  }

  @override
  String captureReviewLowQuality(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ोटो की क्वालिटी कम थी।',
      one: '1 फ़ोटो की क्वालिटी कम थी।',
    );
    return '$_temp0';
  }

  @override
  String captureReviewAllGood(int count) {
    return 'सभी $count कोण ले लिए गए — जोड़ने के लिए तैयार।';
  }

  @override
  String captureReviewRetakeMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'छूटे हुए कोण फिर से लें',
      one: 'छूटा हुआ कोण फिर से लें',
    );
    return '$_temp0';
  }

  @override
  String get captureReviewNameHint => 'लिविंग रूम';

  @override
  String get captureReviewSave => 'स्कैन सेव करें';

  @override
  String get captureReviewSaving => 'सेव हो रहा है…';

  @override
  String get captureReviewPropertyNotInList =>
      'यह प्रॉपर्टी आपकी सूची में नहीं है। टूर किसी प्रॉपर्टी से नहीं जुड़ेगा।';

  @override
  String get modePickerTitle => 'कैप्चर मोड चुनें';

  @override
  String get modePickerBody => 'ऐप अगले कैप्चर के लिए आपकी पसंद याद रखता है।';

  @override
  String get modePrecise => 'सटीक';

  @override
  String get modePreciseExplanation =>
      'ARKit ट्रैकिंग के साथ मुख्य लेंस। ज़्यादा फ़ोटो, और जाँच कि फ़ोन एक ही जगह पर रहे।';

  @override
  String get modeQuick => 'तेज़';

  @override
  String get modeQuickExplanation =>
      'मोशन सेंसर के साथ अल्ट्रा-वाइड लेंस। कम फ़ोटो, इसलिए ज़्यादा तेज़।';

  @override
  String get modeBlockNeedsIos16 => 'iOS 16 या उसके बाद का वर्शन चाहिए।';

  @override
  String get modeBlockArkitUnavailable =>
      'यह iPhone हाई-रिज़ॉल्यूशन ARKit फ़ोटो नहीं ले सकता।';

  @override
  String get modeBlockNoUltraWideCamera =>
      'इस iPhone में अल्ट्रा-वाइड कैमरा नहीं है।';

  @override
  String get modeBlockNoMotionSensors => 'मोशन सेंसर उपलब्ध नहीं हैं।';

  @override
  String get modeChipChange => 'बदलें';

  @override
  String get guidedStarting => 'कैमरा शुरू हो रहा है…';

  @override
  String get guidedFindTarget => 'बिंदु की ओर घूमें';

  @override
  String get guidedHoldStill => 'स्थिर रखें…';

  @override
  String get guidedMoveBack => 'फ़ोन को वापस कैप्चर पॉइंट पर लाएँ';

  @override
  String get guidedPivotDrift => 'फ़ोन को एक ही जगह पर रखें';

  @override
  String get guidedTrackingLost =>
      'ट्रैकिंग नहीं हो रही। कमरे के किसी ऐसे हिस्से की ओर करें जिसमें डिटेल हो';

  @override
  String get guidedTrackingLimited => 'ट्रैकिंग सीमित है। धीरे घूमें';

  @override
  String get guidedStepBack => 'फ़र्श की फ़ोटो के लिए एक कदम पीछे हटें';

  @override
  String get guidedCaptureFailed =>
      'फ़ोटो नहीं ली जा सकी। फिर से कोशिश के लिए स्थिर रखें';

  @override
  String get guidedNeedMoreShots =>
      'और फ़ोटो चाहिए। छोड़े गए बिंदुओं की फ़ोटो लें';

  @override
  String get guidedLockFailed => 'एक्सपोज़र लॉक नहीं हुआ';

  @override
  String get guidedExposureLocked => 'एक्सपोज़र लॉक हो गया';

  @override
  String get guidedAntibandingNotApplied =>
      'एक्सपोज़र लॉक हो गया। 50 Hz फ़्लिकर सुरक्षा लागू नहीं हुई';

  @override
  String get guidedShutter => 'फ़ोटो लें';

  @override
  String get guidedFinish => 'पूरा करें';

  @override
  String get guidedStepBackTitle => 'फ़र्श की फ़ोटो';

  @override
  String get guidedStepBackBody =>
      'एक कदम पीछे हटें। फ़ोन को उस जगह के ऊपर रखें जहाँ आप खड़े थे, और उसे फ़र्श की ओर करें।';

  @override
  String get guidedStepBackReady => 'तैयार';

  @override
  String get guidedReanchorTitle => 'फिर से मिलाएँ';

  @override
  String get guidedReanchorBody =>
      'जहाँ पहले खड़े थे, वहीं खड़े हों। फ़ोन को इस फ़ोटो वाली जगह की ओर करें, स्थिर रखें, फिर जारी रखें पर टैप करें।';

  @override
  String get guidedReanchorContinue => 'जारी रखें';

  @override
  String get guidedPaused => 'कैप्चर रुका हुआ है';

  @override
  String get guidedChecking => 'आपकी फ़ोटो जाँची जा रही हैं…';

  @override
  String get guidedResultsTitle => 'नतीजा देखें';

  @override
  String guidedResultsCoverage(int percent) {
    return 'कमरे का $percent% हिस्सा कवर हुआ';
  }

  @override
  String guidedResultsWeak(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count कमज़ोर फ़ोटो',
      one: '1 कमज़ोर फ़ोटो',
      zero: 'कोई कमज़ोर फ़ोटो नहीं',
    );
    return '$_temp0';
  }

  @override
  String guidedResultsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ोटो छोड़ी गईं',
      one: '1 फ़ोटो छोड़ी गई',
    );
    return '$_temp0';
  }

  @override
  String get guidedResultsHint =>
      'कमज़ोर फ़ोटो से कमरे में खाली जगह रह जाती है, या वे पास की फ़ोटो से नहीं जुड़तीं। कमरे में रहते हुए ही इन्हें फिर से लें।';

  @override
  String guidedResultsAdvice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count फ़ोटो शायद पास की फ़ोटो से ठीक से न मिलें। कमरे में रहते हुए इन्हें फिर से ले सकते हैं, या जारी रखें।',
      one: '1 फ़ोटो शायद पास की फ़ोटो से ठीक से न मिले। कमरे में रहते हुए इसे फिर से ले सकते हैं, या जारी रखें।',
    );
    return '$_temp0';
  }

  @override
  String guidedResultsReshoot(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फ़ोटो फिर से लें',
      one: '1 फ़ोटो फिर से लें',
    );
    return '$_temp0';
  }

  @override
  String get guidedResultsUseAnyway => 'फिर भी इस्तेमाल करें';

  @override
  String get guidedResultsContinue => 'जारी रखें';

  @override
  String get guidedErrorModeUnavailable =>
      'यह कैप्चर मोड इस फ़ोन पर नहीं चल सकता।';

  @override
  String get guidedErrorPermissionDenied =>
      'कैमरा और मोशन की अनुमति चाहिए। इन्हें सेटिंग्स में चालू करें।';

  @override
  String get guidedErrorCameraFailed =>
      'कैमरा शुरू नहीं हो सका। फिर से कोशिश करें।';

  @override
  String get guidedErrorStitchFailed =>
      'फ़ोटो जाँची नहीं जा सकीं। फिर से कोशिश करें।';

  @override
  String get guidedErrorSaveFailed =>
      'कैप्चर सेव नहीं हो सका। फिर से कोशिश करें।';

  @override
  String get settingsAccountSection => 'खाता';

  @override
  String get accountDeleteTitle => 'खाता हटाएँ';

  @override
  String get accountDeleteSubtitle =>
      'अपना 360ghar खाता और इस फ़ोन के कैप्चर हटाएँ';

  @override
  String get accountDeleteIntro => 'खाता हटाने पर:';

  @override
  String get accountDeleteAllApps =>
      'आपका 360ghar खाता हट जाता है। सभी 360ghar ऐप यही खाता इस्तेमाल करते हैं।';

  @override
  String get accountDeleteSignIn =>
      'आप इस खाते से फिर से साइन इन नहीं कर सकते।';

  @override
  String get accountDeletePersonalDetails =>
      'आपकी निजी जानकारी हटा दी जाती है।';

  @override
  String get accountDeleteLocalCaptures =>
      'इस फ़ोन में सेव कैप्चर हट जाते हैं, वे भी जो अपलोड नहीं हुए हैं।';

  @override
  String get accountDeleteCannotUndo => 'इसे वापस नहीं किया जा सकता।';

  @override
  String get accountDeleteButton => 'मेरा खाता हटाएँ';

  @override
  String get accountDeleteConfirmTitle => 'अपना खाता हटाएँ?';

  @override
  String get accountDeleteConfirmBody =>
      'आपका 360ghar खाता और इस फ़ोन के कैप्चर हट जाएँगे। इसे वापस नहीं किया जा सकता।';

  @override
  String get accountDeleteCancel => 'रद्द करें';

  @override
  String get accountDeleteConfirmAction => 'हटाएँ';

  @override
  String get accountDeleteProgress => 'आपका खाता हटाया जा रहा है…';

  @override
  String get accountDeleteErrorUnavailable =>
      'खाता हटाना अभी उपलब्ध नहीं है। थोड़ी देर में फिर से कोशिश करें।';

  @override
  String get accountDeleteErrorOffline =>
      'सर्वर से संपर्क नहीं हो सका। अपना कनेक्शन जाँचें और फिर से कोशिश करें।';

  @override
  String get accountDeleteErrorFailed =>
      'आपका खाता नहीं हटाया जा सका। फिर से कोशिश करें।';

  @override
  String get accountDeleteErrorKept =>
      'आपके खाते और इस फ़ोन के डेटा में कोई बदलाव नहीं हुआ।';

  @override
  String get accountDeleteRetry => 'फिर से कोशिश करें';

  @override
  String get accountDeleteDone => 'आपका खाता हटा दिया गया है।';

  @override
  String get accountDeleteSignOut => 'साइन आउट करें';

  @override
  String get permissionRationaleTitle => 'कैमरा की अनुमति';

  @override
  String get permissionCameraRationale =>
      '360 Tours वर्चुअल टूर के लिए कमरों की 360° फ़ोटो लेने के लिए कैमरे का इस्तेमाल करता है।';

  @override
  String get permissionPhotosRationale =>
      '360 Tours आपकी 360° फ़ोटो को टूर में जोड़ने और पैनोरमा सेव करने के लिए आपकी फ़ोटो लाइब्रेरी का इस्तेमाल करता है।';

  @override
  String get permissionLocationRationale =>
      '360 Tours कैप्चर की शुरुआत में आपकी लोकेशन का इस्तेमाल करता है, ताकि टूर को प्रॉपर्टी के नक्शे पर दिखाया जा सके।';

  @override
  String get permissionRationaleContinue => 'जारी रखें';

  @override
  String get permissionRationaleNotNow => 'अभी नहीं';

  @override
  String get captureConsentTitle => 'फ़ोटो लेने से पहले';

  @override
  String get captureConsentRights =>
      'मुझे इस जगह की फ़ोटो लेने, उन्हें अपलोड करने और टूर शेयर करने की अनुमति है।';

  @override
  String get captureConsentUpload =>
      'सेव करने पर मूल फ़ोटो अपलोड होंगी और नए टूर के लिए एक ऐसा लिंक बनेगा जिससे टूर देखा जा सकेगा। टूर सार्वजनिक सूची में नहीं दिखेगा। गाइडेड प्रीव्यू इस फ़ोन पर रहेगा। क्लाउड पर फ़ोटो जोड़ने के हर प्रयास में 5 क्रेडिट लगेंगे। गोपनीयता जाँच दोबारा करने पर कोई शुल्क नहीं लगेगा।';

  @override
  String get captureConsentPrivacy =>
      'क्लाउड प्रोसेसिंग में चेहरे और नंबर प्लेट अपने आप धुंधले होते हैं। सामान्य कैमरे से ली गई फ़ोटो बिना धुंधली किए प्रकाशित हो सकती हैं। GPS या EXIF डेटा से जगह की जानकारी सार्वजनिक हो सकती है।';

  @override
  String get captureConsentAccept => 'मैं सहमत हूँ और आगे बढ़ना चाहता हूँ';

  @override
  String get captureOwnerlessTitle => 'इस फ़ोन पर अधूरा कैप्चर';

  @override
  String get captureOwnerlessBody =>
      'इस पुराने कैप्चर में खाते की जानकारी नहीं है। इसे खोला नहीं जा सकता। इसकी स्थानीय फ़ाइलें हटाएँ या इस फ़ोन पर रखें।';

  @override
  String get captureOwnerlessRemove => 'इस फ़ोन से हटाएँ';

  @override
  String get captureOwnerlessKeep => 'फ़ाइलें रखें';

  @override
  String get captureOwnerlessError =>
      'इस फ़ोन की फ़ाइलें जाँची नहीं जा सकीं। फिर से कोशिश करें।';

  @override
  String get capturePrivatePreview => 'निजी प्रीव्यू इस फ़ोन पर सेव है';

  @override
  String get captureCameraInterrupted =>
      'कैमरा रुक गया है। आपकी सेव की गई फ़ोटो सुरक्षित हैं।';

  @override
  String get capturePrivacyPending =>
      'गाइडेड कमरों की गोपनीयता जाँच पूरी होने तक शेयर करना रुका है।';

  @override
  String get intakeTitle => '360 फ़ोटो अपलोड करें';

  @override
  String get intakeConsentTitle => 'फ़ोटो चुनने से पहले';

  @override
  String get intakeRights =>
      'मुझे इन फ़ोटो का उपयोग करने, मूल फ़ोटो अपलोड करने और टूर शेयर करने की अनुमति है।';

  @override
  String get intakePrivacy =>
      'अपलोड करने पर मूल फ़ोटो और उनका मेटाडेटा सर्वर पर जाता है। चेहरों और नंबर प्लेट को डिफ़ॉल्ट रूप से धुंधला किया जाता है। GPS या EXIF डेटा से लोकेशन सार्वजनिक हो सकती है।';

  @override
  String get intakeCost =>
      'फ़ोन पर फ़ोटो की जाँच मुफ़्त है। अपने आप टूर बनाने के हर प्रयास में 10 क्रेडिट लगते हैं।';

  @override
  String get intakeAccept => 'मैं सहमत हूँ। फ़ोटो चुनें';

  @override
  String get intakeInstructions =>
      'हर कमरे के लिए एक पैनोरमा चुनें। हर JPEG, PNG, WebP या HEIC फ़ाइल 200 MiB तक की हो सकती है।';

  @override
  String get intakeHandoff =>
      'अपलोड करने पर ऐसा टूर बनेगा जो सार्वजनिक सूची में नहीं दिखेगा। लिंक वाला कोई भी व्यक्ति इसे देख सकेगा। अपलोड से पहले यहाँ से जाने पर फ़ोन से निजी प्रतियाँ हट जाएँगी।';

  @override
  String get intakeTourName => '360° फ़ोटो टूर';

  @override
  String get intakeUploadFailed =>
      'अपलोड सेव नहीं हो सका। फ़ोन में खाली जगह जाँचकर फिर कोशिश करें।';

  @override
  String get intakePhotos => 'फ़ोटो';

  @override
  String get intakeFiles => 'फ़ाइलें';

  @override
  String get intakeRemove => 'फ़ोटो हटाएँ';

  @override
  String intakeUpload(int count) {
    return '$count फ़ोटो अपलोड करें';
  }

  @override
  String get intakeFull => 'पूरा 360° फ़ोटो';

  @override
  String get intakePartial => 'आंशिक पैनोरमा';

  @override
  String get intakeUnknown => 'अपलोड पर जाँच होगी';

  @override
  String get intakeInsta360 =>
      'पहले Insta360 ऐप से 360 फ़ोटो के रूप में एक्सपोर्ट करें';

  @override
  String get intakeNotPanorama => 'यह पैनोरमा नहीं है';

  @override
  String get intakeTooLarge => 'फ़ाइल का आकार या फ़ोटो के आयाम बहुत बड़े हैं';

  @override
  String get intakeUnsupported => 'JPEG, PNG, WebP या HEIC फ़ोटो चुनें';

  @override
  String get intakeReadFailed => 'चुनी हुई फ़ोटो नहीं पढ़ सके। फिर कोशिश करें।';

  @override
  String get intakeClosed => 'आपका खाता बदल गया है। फ़ोटो फिर से चुनें।';
}
