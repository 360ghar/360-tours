import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/presentation/capture_state.dart';
import 'package:tours360/features/capture/presentation/widgets/capture_error_text.dart';
import 'package:tours360/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final hi = lookupAppLocalizations(const Locale('hi'));

  test('each CaptureErrorKind maps to its English text', () {
    expect(
      captureErrorText(en, CaptureErrorKind.cameraUnavailable),
      'The camera is not available. Close other apps that use the camera, '
      'then try again.',
    );
    expect(
      captureErrorText(en, CaptureErrorKind.unexpected),
      'The camera stopped with an error. Try again.',
    );
  });

  test('each CaptureErrorKind maps to its Hindi text', () {
    expect(
      captureErrorText(hi, CaptureErrorKind.cameraUnavailable),
      'कैमरा उपलब्ध नहीं है। कैमरा इस्तेमाल करने वाले दूसरे ऐप बंद करें, '
      'फिर से कोशिश करें।',
    );
    expect(
      captureErrorText(hi, CaptureErrorKind.unexpected),
      'कैमरा एक गड़बड़ी के कारण रुक गया। फिर से कोशिश करें।',
    );
  });

  test('every kind has its own text in both languages', () {
    for (final l in [en, hi]) {
      final texts = CaptureErrorKind.values
          .map((k) => captureErrorText(l, k))
          .toSet();
      expect(texts, hasLength(CaptureErrorKind.values.length));
      expect(texts.every((t) => t.isNotEmpty), isTrue);
    }
  });

  test('the resume failure has English and Hindi text', () {
    expect(
      en.captureResumeFailed,
      'Unable to resume capture.\nStart a new capture.',
    );
    expect(
      hi.captureResumeFailed,
      'कैप्चर फिर से शुरू नहीं हो सका।\nनया कैप्चर शुरू करें।',
    );
  });

  test('the default room name is localized, not set by the controller', () {
    expect(en.captureUntitledRoom, 'Untitled room');
    expect(hi.captureUntitledRoom, 'बिना नाम का कमरा');
  });

  group('CaptureState error fields', () {
    test('hold a kind and a log-only detail, and reset to null', () {
      const start = CaptureState();
      expect(start.errorKind, isNull);
      expect(start.resumeFailed, isFalse);

      final failed = start.copyWith(
        phase: CapturePhase.error,
        errorKind: CaptureErrorKind.cameraUnavailable,
        errorDetail: 'AVFoundation -11800',
        resumeFailed: true,
      );
      expect(failed.errorKind, CaptureErrorKind.cameraUnavailable);
      expect(failed.errorDetail, 'AVFoundation -11800');
      expect(failed.resumeFailed, isTrue);

      final cleared = failed.copyWith(
        errorKind: null,
        errorDetail: null,
        resumeFailed: false,
      );
      expect(cleared.errorKind, isNull);
      expect(cleared.errorDetail, isNull);
      expect(cleared.resumeFailed, isFalse);
      // Fields that copyWith does not name keep their value.
      expect(cleared.phase, CapturePhase.error);
    });
  });
}
