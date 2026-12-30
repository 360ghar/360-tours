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
  String get settingsProcessingDeviceFirst => 'फ़ोन पर सुधारें';

  @override
  String get settingsProcessingDeviceFirstHint =>
      'सामान्य कैमरे की फ़ोटो के जोड़ सुधारने के लिए OpenCV आज़माएँ।';

  @override
  String get settingsProcessingCloudFirst => 'जल्दी जोड़ें';

  @override
  String get settingsProcessingCloudFirstHint =>
      'सामान्य कैमरे की फ़ोटो जल्दी जोड़ने के लिए OpenCV छोड़ें। जोड़ दिख सकते हैं।';

  @override
  String get settingsCaptureHardwareSection => 'कैप्चर हार्डवेयर';

  @override
  String get cloudWorldLoading => 'टूर लोड हो रहा है…';

  @override
  String get permissionLocationTitle => 'लोकेशन की अनुमति';

  @override
  String get cloudWorldCheckRooms =>
      'मॉडल बनाने से पहले कमरों के आकार और दिशा की जाँच करें।';

  @override
  String get cloudWorldConfirming =>
      'जाँचे गए फ़्लोर प्लान की पुष्टि हो रही है…';

  @override
  String get cloudWorldBuilding => 'आपका मॉडल बन रहा है…';

  @override
  String get cloudWorldParsing => 'कमरों के माप पढ़े जा रहे हैं…';

  @override
  String get cloudWorldChanged =>
      'फ़्लोर प्लान बदल गया है। ब्राउज़र में नया प्लान देखें।';

  @override
  String get cloudWorldIncomplete =>
      'इम्पोर्ट रुक गया। मूल फ़ाइल से दोबारा इम्पोर्ट करें।';

  @override
  String get cloudWorldFailed =>
      'मॉडल पूरा नहीं हुआ। आपका ड्राफ़्ट निजी रहेगा।';

  @override
  String get cloudWorldPreparing => 'निजी अपलोड की तैयारी हो रही है…';

  @override
  String get cloudWorldIllustrated => 'AI से बना कल्पित चित्रण';

  @override
  String get cloudWorldReviewAgain => 'मौजूदा प्लान फिर से देखें।';

  @override
  String get cloudWorldConfirmPlan => 'प्लान की पुष्टि करके मॉडल बनाएँ';

  @override
  String get cloudWorldMapCredit => '© OpenStreetMap के योगदानकर्ता';

  @override
  String get intakeCancelProblem =>
      'अपलोड रुक नहीं पाया। इसे रोकने के लिए फिर कोशिश करें।';

  @override
  String get intakeRetryStop => 'फिर से रोकें';

  @override
  String get cloudShareUnavailable => 'इस डिवाइस पर शेयर नहीं कर सकते।';

  @override
  String get cloudWorldReady =>
      'मॉडल तैयार है। ब्राउज़र में उसी खाते से साइन इन करके इसकी समीक्षा करें और इसे प्रकाशित करें। प्रकाशित होने के बाद आप इसे यहाँ देख और शेयर कर सकेंगे।';

  @override
  String get cloudWorldReview => 'ब्राउज़र में समीक्षा करें';

  @override
  String get cloudWorldEdit => 'वॉकथ्रू एडिट करें';

  @override
  String get cloudWorldView => 'प्रकाशित टूर देखें';

  @override
  String get cloudWorldShare => 'प्रकाशित टूर शेयर करें';

  @override
  String get cloudWorldBrowserError => 'ब्राउज़र नहीं खुला। फिर से कोशिश करें।';

  @override
  String get cloudWorldUnreleased =>
      'टूर देखने या शेयर करने से पहले इसे एडिटर में प्रकाशित करें।';

  @override
  String get cloudWorldOffline =>
      'प्रकाशन की पुष्टि नहीं हुई। अपना कनेक्शन जाँचकर फिर से कोशिश करें।';

  @override
  String get capturePhoneFilesGuide =>
      'Files से MOV या MP4 चुनें (2–600 सेकंड, अधिकतम 4 GiB)। iPhone में Photos से Share → Save to Files चुनें। मूल वीडियो में मौजूद आवाज़ और मेटाडेटा भी अपलोड होंगे, लेकिन कैमरा ट्रैकिंग के बिना। ट्रैकिंग के लिए ऐप में ARKit से रिकॉर्ड करें।';

  @override
  String get captureWalkShortcut => 'वॉकथ्रू रिकॉर्ड करें';

  @override
  String get captureWalkGuide =>
      'फ़ोन को आड़ा रखकर धीरे-धीरे चलते हुए छोटा वीडियो बनाएँ। कई कदम चलें और चलते हुए धीरे से मुड़ें। आसपास की चीज़ें फ़्रेम में रखें और खाली दीवारों से बचें। फिर भी मॉडल बनना तय नहीं है। कैमरे की स्थिति और दिशा रिकॉर्ड होती हैं, आवाज़ नहीं।';

  @override
  String get captureWalkLimited =>
      'मॉडल बनाने के लिए इस वीडियो में बहुत कम हलचल या मोड़ हैं। कुछ भी अपलोड नहीं हुआ। जाने से पहले मूल वीडियो सेव करें या इसे हटाकर धीरे-धीरे मुड़ते हुए लंबा वीडियो बनाएँ।';

  @override
  String get captureWalkExport => 'बिना धुंधला किया वीडियो एक्सपोर्ट करें';

  @override
  String get captureWalkExportFailed =>
      'वीडियो एक्सपोर्ट नहीं हुआ। जाने से पहले फिर से कोशिश करें।';

  @override
  String get captureLidarConsent => 'मुझे इस जगह को स्कैन करने की अनुमति है।';

  @override
  String get captureLidarPrivacy =>
      'लोगों और निजी दस्तावेज़ों को कैमरे से दूर रखें। जब तक आप स्कैन को शेयर या अपलोड नहीं करते, यह इसी डिवाइस पर रहेगा।';

  @override
  String get captureLidarMissingGeometry =>
      'इस स्कैन में कमरे की पूरी जानकारी नहीं है। आप 3D स्कैन शेयर कर सकते हैं। टूर बनाने के लिए RoomPlan के नए संस्करण में पूरे फ़र्श और दीवारों को फिर स्कैन करें।';

  @override
  String get cloudRoomPlanInvalidInput =>
      'फ़र्श की रूपरेखा, दीवारों और उनसे जुड़े दरवाज़ों और खिड़कियों वाली RoomPlan JSON फ़ाइल चुनें या पूरे कमरे को फिर स्कैन करें।';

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
  String get captureStandardCamera => 'सामान्य कैमरा इस्तेमाल करें';

  @override
  String get captureConsentPrivacy =>
      'क्लाउड प्रोसेसिंग में चेहरे और नंबर प्लेट अपने आप धुंधले होते हैं। GPS या EXIF डेटा से जगह की जानकारी सार्वजनिक हो सकती है।';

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

  @override
  String cloudFrames(int sent, int total) {
    return '$total में से $sent फ़्रेम अपलोड हुए';
  }

  @override
  String get cloudPreparing => 'निजी अपलोड तैयार हो रहा है';

  @override
  String get cloudStitching => 'पैनोरमा जोड़ा जा रहा है';

  @override
  String get cloudFinishing =>
      'गोपनीयता की जाँच हो रही है और टूर तैयार हो रहा है';

  @override
  String get cloudReady => 'बेहतर पैनोरमा तैयार है';

  @override
  String get cloudView => 'देखें';

  @override
  String get cloudRetry => 'फिर से सुधारें';

  @override
  String get cloudConfirmRetry => 'जाँचकर फिर कोशिश करें';

  @override
  String get cloudUseCurrent => 'मौजूदा पैनोरमा इस्तेमाल करें';

  @override
  String get cloudPaid =>
      'पहले पिछले प्रयास की जाँच होगी। पैनोरमा फिर से जोड़ने पर 5 क्रेडिट लगेंगे।';

  @override
  String get cloudFree =>
      'पैनोरमा जुड़ गया है। गोपनीयता की जाँच दोबारा करने पर कोई क्रेडिट नहीं लगेगा।';

  @override
  String get cloudQuality =>
      'साफ़ पैनोरमा बनाने के लिए फ़ोटो ठीक से मेल नहीं खाए।';

  @override
  String get cloudNotStitchable =>
      'इन फ़ोटो को जोड़ा नहीं जा सकता। कमरे की फ़ोटो दोबारा लें।';

  @override
  String get cloudQuota =>
      'इस पैनोरमा को बेहतर बनाने के लिए पर्याप्त क्रेडिट नहीं हैं।';

  @override
  String get cloudStorage =>
      'अपलोड के लिए स्टोरेज उपलब्ध नहीं है। कुछ देर बाद फिर कोशिश करें।';

  @override
  String get cloudTimeout =>
      'प्रोसेसिंग में ज़्यादा समय लग रहा है। फिर जाँचें।';

  @override
  String get cloudLog =>
      'कैप्चर की जानकारी पढ़ी नहीं जा सकी। यह प्रीव्यू आपके फ़ोन पर रहेगा।';

  @override
  String get cloudModeration =>
      'समीक्षा पूरी होने तक साझा करना बंद है। आपका प्रीव्यू अभी निजी है।';

  @override
  String get cloudPrivacy => 'गोपनीयता की जाँच पूरी नहीं हो सकी।';

  @override
  String get cloudChanged =>
      'यह टूर किसी और जगह बदला गया है। आपके बदलाव सुरक्षित हैं।';

  @override
  String get cloudFailure => 'पैनोरमा को बेहतर बनाने का काम पूरा नहीं हो सका।';

  @override
  String get cloudSignIn => 'अपलोड जारी रखने के लिए फिर साइन इन करें।';

  @override
  String get cloudActionFailed => 'बदलाव सेव नहीं हो सका। फिर कोशिश करें।';

  @override
  String get cloudPrivateHint =>
      'टूर प्रकाशित होने पर आप इसे देख और शेयर कर सकेंगे।';

  @override
  String get cloudViewTour => '360° में देखें';

  @override
  String get cloudShareLink => 'लिंक शेयर करें';

  @override
  String get cloudRooms => 'कमरे और हॉटस्पॉट';

  @override
  String get cloudFloorPlan => 'फ़्लोर प्लान';

  @override
  String get cloudAnalytics => 'आँकड़े';

  @override
  String get cloudDelete => 'स्कैन हटाएँ';

  @override
  String intakeUploaded(int sent, int total) {
    return '$total में से $sent फ़ोटो अपलोड हुए';
  }

  @override
  String intakeReadyCount(int count) {
    return '$count दृश्य तैयार हैं';
  }

  @override
  String intakeIssue(int index, String reason) {
    return 'फ़ोटो $index — $reason';
  }

  @override
  String get intakeAssembling => 'आपका टूर तैयार हो रहा है';

  @override
  String get intakeAssemblySkipped =>
      'टूर अपने आप तैयार नहीं हो सका। तैयार दृश्य शेयर किए जा सकते हैं।';

  @override
  String get intakeAssemblyQuota =>
      'टूर तैयार करने के लिए पर्याप्त क्रेडिट नहीं हैं। तैयार दृश्य शेयर किए जा सकते हैं।';

  @override
  String get intakePublishing => 'शेयर लिंक बन रहा है';

  @override
  String get intakePublished => 'टूर शेयर करने के लिए तैयार है';

  @override
  String get intakeChecking =>
      'फ़ोटो की जाँच हो रही है और दृश्य तैयार हो रहे हैं';

  @override
  String get intakeNoScenes =>
      'इनमें से कोई फ़ोटो इस्तेमाल नहीं हो सका। दूसरे पैनोरमा चुनें।';

  @override
  String get intakeProblem =>
      'अपलोड पूरा नहीं हो सका। आपकी निजी प्रतियाँ इसी फ़ोन पर हैं।';

  @override
  String get intakeBadFile => 'निजी प्रति उपलब्ध नहीं है या बदल गई है।';

  @override
  String get intakeRejected => 'यह फ़ोटो तैयार नहीं हो सका।';

  @override
  String get intakeCancelled =>
      'अपलोड रोक दिया गया है। निजी प्रतियाँ हटाने के लिए स्कैन हटाएँ।';

  @override
  String get intakeStop => 'अपलोड रोकें';

  @override
  String get intakeStopping => 'अपलोड रोका जा रहा है';

  @override
  String get intakeRetry => 'फिर से अपलोड करें';

  @override
  String get cloudDeletePending =>
      'टूर हटने की पुष्टि नहीं हुई है। लिंक अब भी काम कर सकता है। कनेक्शन जाँचें और फिर कोशिश करें।';

  @override
  String get cloudDeleteRetry => 'फिर से हटाएँ';

  @override
  String get cloudRemoveTitle => 'यह स्कैन हटाएँ?';

  @override
  String get cloudRemoveBody =>
      'इससे फ़ोन की प्रतियाँ हट जाएँगी और टूर व शेयर लिंक हटाने का अनुरोध भेजा जाएगा।';

  @override
  String get cloudRemoveAction => 'हटाएँ';

  @override
  String get cloudNoAccess => 'स्कैन उपलब्ध नहीं है';
}
