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
}
