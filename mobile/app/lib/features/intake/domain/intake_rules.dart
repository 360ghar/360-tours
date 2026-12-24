import 'dart:math' as math;

import 'pano_probe.dart';

const kMaxPanoramaBytes = 200 * 1024 * 1024;
const _maxWidth = 16384;

enum IntakeVerdict {
  full,
  partial,
  unknown,
  rejectInsta360,
  rejectNotPanorama,
  rejectTooLarge,
  rejectUnsupported;

  bool get accepted => this == full || this == partial || this == unknown;
}

/// Mirror tour_media/intake.py. The server still validates the original,
/// including dual-fisheye detection, before a scene can be used.
IntakeVerdict classify(PanoProbe p) {
  final name = p.fileName.trimRight().toLowerCase();
  if (name.endsWith('.insp') || name.endsWith('.insv')) {
    return IntakeVerdict.rejectInsta360;
  }
  if (p.sizeBytes > kMaxPanoramaBytes) return IntakeVerdict.rejectTooLarge;
  if (p.format == PanoFormat.unsupported) {
    return IntakeVerdict.rejectUnsupported;
  }
  if (p.format == PanoFormat.unknown) {
    return const {
          'jpg',
          'jpeg',
          'png',
          'webp',
          'heic',
          'heif',
        }.contains(name.split('.').last)
        ? IntakeVerdict.unknown
        : IntakeVerdict.rejectUnsupported;
  }
  if (p.format == PanoFormat.heic) return IntakeVerdict.unknown;
  final w = p.width, h = p.height;
  if (w == null || h == null) return IntakeVerdict.unknown;
  if (w <= 0 || h <= 0) return IntakeVerdict.rejectNotPanorama;
  // Avoid integer overflow on a forged 32-bit PNG dimension.
  if (w > (_maxWidth * (_maxWidth ~/ 2)) ~/ h) {
    return IntakeVerdict.rejectTooLarge;
  }
  final gp = p.gpano;
  if (gp == null && p.metadataPending) return IntakeVerdict.unknown;
  if (gp != null && gp.projection != 'equirectangular') {
    return IntakeVerdict.rejectNotPanorama;
  }
  if (gp != null && gp.hasCrop) {
    final fw = gp.fullW,
        fh = gp.fullH,
        cw = gp.croppedW,
        ch = gp.croppedH,
        left = gp.left,
        top = gp.top;
    if (fw == null ||
        fh == null ||
        cw == null ||
        ch == null ||
        left == null ||
        top == null ||
        fw <= 0 ||
        fh <= 0 ||
        cw <= 0 ||
        ch <= 0 ||
        !_fullAspect(fw, fh) ||
        cw > fw ||
        ch > fh ||
        left < 0 ||
        left >= fw ||
        top < 0 ||
        top > fh - ch ||
        (w * ch - h * cw).abs() > 0.01 * math.max(w * ch, h * cw)) {
      return IntakeVerdict.rejectNotPanorama;
    }
    // A valid crop can cross the horizontal seam.
    if (cw * 100 < fw * 99 || ch * 100 < fh * 99) return IntakeVerdict.partial;
  } else if (100 * w > 202 * h) {
    return IntakeVerdict.partial;
  }
  if (!_fullAspect(w, h)) return IntakeVerdict.rejectNotPanorama;
  return w > _maxWidth ? IntakeVerdict.rejectTooLarge : IntakeVerdict.full;
}

bool _fullAspect(int width, int height) =>
    (100 * width - 200 * height).abs() <= 2 * height;
