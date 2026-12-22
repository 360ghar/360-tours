import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/intake/domain/intake_rules.dart';
import 'package:tours360/features/intake/domain/pano_probe.dart';

import 'support/pano_samples.dart';

PanoProbe probe(Uint8List bytes, {String name = 'photo.jpg', int? size}) =>
    probePano(bytes, fileName: name, sizeBytes: size ?? bytes.length);

void main() {
  test('a JPEG carries GPano crop geometry and stored-pixel dimensions', () {
    final p = probe(jpeg(4000, 2000, packet: xmp(), orientation: 6));
    expect(p.format, PanoFormat.jpeg);
    expect((p.width, p.height, p.exifOrientation), (4000, 2000, 6));
    final gp = p.gpano!;
    expect(gp.projection, 'equirectangular');
    expect(
      (gp.fullW, gp.fullH, gp.croppedW, gp.croppedH, gp.left, gp.top),
      (4000, 2000, 4000, 2000, 0, 0),
    );
    expect(classify(p), IntakeVerdict.full);
    expect(
      classify(probe(jpeg(2000, 4000, orientation: 8, big: true))),
      IntakeVerdict.rejectNotPanorama,
    );
  });

  test('resized seam-crossing crop supports XMP child elements and alternate prefix', () {
    final packet = xmp(
      cropW: 2400,
      cropH: 1600,
      left: 3500,
      top: 300,
      children: true,
      prefix: 'p',
    );
    final p = probe(jpeg(1200, 800, packet: packet, big: true, orientation: 8));
    expect(p.exifOrientation, 8);
    expect(p.gpano!.left, 3500);
    expect(classify(p), IntakeVerdict.partial);
  });

  test('PNG IHDR and uncompressed iTXt retain GPano and TIFF', () {
    final p = probe(
      png(1500, 1000, packet: xmp(cropW: 3000, cropH: 2000), orientation: 3),
      name: 'p.png',
    );
    expect(p.format, PanoFormat.png);
    expect((p.width, p.height, p.exifOrientation), (1500, 1000, 3));
    expect(classify(p), IntakeVerdict.partial);
  });
  for (final type in ['VP8 ', 'VP8L', 'VP8X']) {
    test('WebP $type dimensions plus padded chunks and metadata', () {
      final p = probe(
        webp(
          1501,
          1000,
          type,
          packet: xmp(cropW: 3000, cropH: 2000),
          orientation: 8,
        ),
        name: 'p.webp',
      );
      expect(p.format, PanoFormat.webp);
      expect((p.width, p.height, p.exifOrientation), (1501, 1000, 8));
      expect(classify(p), IntakeVerdict.partial);
    });
  }

  test('GPano beyond the prefix defers a crop instead of rejecting it', () {
    final small = webp(
      1500,
      1000,
      'VP8X',
      packet: xmp(cropW: 3000, cropH: 2000),
    );
    final large = Uint8List.fromList([
      ...small.take(30),
      ...ascii.encode('VP8 '),
      0,
      0,
      4,
      0,
      ...Uint8List(kPanoProbeBytes),
      ...small.skip(30),
    ]);
    large[20] = 0x04; // VP8X announces XMP after the compressed pixels.
    ByteData.sublistView(large).setUint32(4, large.length - 8, Endian.little);
    final shot = probe(large, name: 'valid-crop.webp');
    expect(shot.width, 1500);
    expect(shot.gpano, isNull);
    expect(classify(shot), IntakeVerdict.unknown);

    final photo = jpeg(1500, 1000);
    final jpegPrefix = Uint8List.fromList([
      ...photo.take(photo.length - 2),
      255,
      225,
      2,
      0,
      ...ascii.encode('http://ns.adobe.com/xap/1.0/\x00'),
    ]);
    expect(classify(probe(jpegPrefix, size: 999)), IntakeVerdict.unknown);
    final pngFile = png(1500, 1000, packet: xmp(cropW: 3000, cropH: 2000));
    final pngPrefix = Uint8List.sublistView(pngFile, 0, 100);
    expect(
      classify(probe(pngPrefix, size: pngFile.length)),
      IntakeVerdict.unknown,
    );
  });

  test('aspect, original size, pixel budget and extension table', () {
    for (final (w, h, verdict) in [
      (4000, 2000, IntakeVerdict.full),
      (2500, 1000, IntakeVerdict.partial),
      (1500, 1000, IntakeVerdict.rejectNotPanorama),
      (1979, 1000, IntakeVerdict.rejectNotPanorama),
      (1980, 1000, IntakeVerdict.full),
      (2020, 1000, IntakeVerdict.full),
      (2021, 1000, IntakeVerdict.partial),
      (16384, 8192, IntakeVerdict.full),
      (16385, 8192, IntakeVerdict.rejectTooLarge),
      (16400, 8120, IntakeVerdict.rejectTooLarge),
      (20000, 2000, IntakeVerdict.partial),
    ]) {
      expect(classify(probe(jpeg(w, h))), verdict, reason: '$w × $h');
    }
    final good = jpeg(20, 10);
    expect(classify(probe(good, size: 200 * 1024 * 1024)), IntakeVerdict.full);
    expect(
      classify(probe(good, size: 200 * 1024 * 1024 + 1)),
      IntakeVerdict.rejectTooLarge,
    );
    expect(classify(probe(good, name: 'A.INSP')), IntakeVerdict.rejectInsta360);
    expect(
      classify(probe(good, name: 'b.iNsV  ')),
      IntakeVerdict.rejectInsta360,
    );
    expect(
      classify(
        probe(Uint8List.fromList(ascii.encode('GIF89a')), name: 'a.gif'),
      ),
      IntakeVerdict.rejectUnsupported,
    );
    expect(
      classify(probe(Uint8List.fromList([255, 216, 255]))),
      IntakeVerdict.unknown,
    );
    final heic = probe(
      Uint8List.fromList([0, 0, 0, 20, ...ascii.encode('ftypheic')]),
      name: 'p.heic',
    );
    expect(heic.format, PanoFormat.heic);
    expect(classify(heic), IntakeVerdict.unknown);
    expect(
      classify(probe(Uint8List(8), name: 'x.heif')),
      IntakeVerdict.unknown,
    );
  });

  test('invalid projection or crop cannot override geometric checks', () {
    for (final packet in [
      xmp(projection: 'cylindrical'),
      xmp(fullW: 3000),
      xmp(cropH: 0),
      xmp(cropW: 4500),
      xmp(left: 4000),
      xmp(top: 1),
      xmp().replaceFirst('GPano:CroppedAreaTopPixels="0"', ''),
      xmp().replaceFirst(
        'GPano:CroppedAreaTopPixels="0"',
        'GPano:CroppedAreaTopPixels="-1"',
      ),
      xmp(cropW: 2000, cropH: 1200),
    ]) {
      expect(
        classify(probe(jpeg(4000, 2000, packet: packet))),
        IntakeVerdict.rejectNotPanorama,
      );
    }
    expect(
      classify(probe(jpeg(4000, 2000, packet: xmp(cropW: 3980, cropH: 1990)))),
      IntakeVerdict.full,
    );
  });

  test(
    'ignore foreign, malformed and entity-bearing XMP without expanding it',
    () {
      for (final packet in [
        xmp().replaceAll('ns.google.com', 'fake.invalid'),
        '<!DOCTYPE x [<!ENTITY x "abc">]>${xmp()}',
        xmp().substring(0, 140),
        xmp().replaceFirst('GPano:ProjectionType', '\x00GPano:ProjectionType'),
      ]) {
        final p = probe(jpeg(4000, 2000, packet: packet));
        expect(p.gpano, isNull);
        expect(classify(p), IntakeVerdict.full);
      }
    },
  );

  test(
    'prefixes, forged length fields and random short inputs never throw',
    () {
      for (final bytes in [
        jpeg(20, 10, packet: xmp(), orientation: 1),
        png(20, 10),
        webp(20, 10, 'VP8X'),
      ]) {
        for (var i = 0; i < bytes.length; i++) {
          classify(probe(Uint8List.sublistView(bytes, 0, i)));
        }
      }
      final rng = Random(42);
      for (var i = 0; i < 500; i++) {
        final bytes = Uint8List.fromList(
          List.generate(rng.nextInt(100), (_) => rng.nextInt(256)),
        );
        classify(probe(bytes));
      }
      final bad = webp(20, 10, 'VP8X')..fillRange(16, 20, 255);
      expect(classify(probe(bad)), IntakeVerdict.unknown);
      expect(kPanoProbeBytes, 256 * 1024);
      final beyond = Uint8List.fromList([
        255,
        216,
        for (var i = 0; i < 5; i++) ...[
          255,
          238,
          255,
          255,
          ...Uint8List(65533),
        ],
        ...jpeg(20, 10).skip(2),
      ]);
      expect(classify(probe(beyond)), IntakeVerdict.unknown);
    },
  );
}
