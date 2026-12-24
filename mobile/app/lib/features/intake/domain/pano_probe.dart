import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml_events.dart';

part 'pano_metadata.dart';

/// Match the intake service's bounded header probe. Never decode pixels.
const kPanoProbeBytes = 256 * 1024;

enum PanoFormat {
  jpeg('jpg'),
  png('png'),
  webp('webp'),
  heic('heic'),
  unsupported(''),
  unknown('');

  const PanoFormat(this.extension);
  final String extension;
}

class PanoProbe {
  const PanoProbe({
    required this.fileName,
    required this.sizeBytes,
    required this.format,
    this.width,
    this.height,
    this.gpano,
    this.exifOrientation,
    this.metadataPending = false,
  });

  final String fileName;
  final int sizeBytes;
  final PanoFormat format;
  final int? width, height, exifOrientation;
  final GPano? gpano;

  /// A container declares metadata whose bytes lie beyond the prefix.
  /// The full original may describe a valid crop, even at a narrow aspect.
  final bool metadataPending;
}

PanoProbe probePano(
  Uint8List head, {
  required String fileName,
  required int sizeBytes,
}) {
  final prefix = head.length > kPanoProbeBytes
      ? Uint8List.sublistView(head, 0, kPanoProbeBytes)
      : head;
  final header = _Header(prefix);
  final format = header.read();
  return PanoProbe(
    fileName: fileName,
    sizeBytes: sizeBytes,
    format: format,
    width: header.width,
    height: header.height,
    gpano: header.gpano,
    exifOrientation: header.orientation,
    metadataPending: header.metadataPending,
  );
}

class _Header {
  _Header(this.bytes) : data = ByteData.sublistView(bytes);
  final Uint8List bytes;
  final ByteData data;
  int? width, height, orientation;
  GPano? gpano;
  bool metadataPending = false;
  int get length => bytes.length;

  bool _is(int start, String value) {
    if (start + value.length > length) return false;
    for (var i = 0; i < value.length; i++) {
      if (bytes[start + i] != value.codeUnitAt(i)) return false;
    }
    return true;
  }

  PanoFormat read() {
    if (_is(0, '\xff\xd8')) {
      _jpeg();
      return PanoFormat.jpeg;
    }
    if (_is(0, '\x89PNG\r\n\x1a\n')) {
      _png();
      return PanoFormat.png;
    }
    if (_is(0, 'RIFF') && _is(8, 'WEBP')) {
      _webp();
      return PanoFormat.webp;
    }
    if (_is(4, 'ftyp') && length >= 12) {
      final brand = String.fromCharCodes(bytes, 8, 12);
      if (const {
        'heic',
        'heix',
        'hevc',
        'hevx',
        'heim',
        'heis',
        'mif1',
        'msf1',
      }.contains(brand)) {
        return PanoFormat.heic;
      }
      return PanoFormat.unsupported;
    }
    if (_is(0, 'GIF8') ||
        _is(0, 'BM') ||
        _is(0, '%PDF') ||
        _is(0, 'II*\x00') ||
        _is(0, 'MM\x00*')) {
      return PanoFormat.unsupported;
    }
    return PanoFormat.unknown;
  }

  void _jpeg() {
    var i = 2;
    while (i < length && bytes[i] == 0xff) {
      while (i < length && bytes[i] == 0xff) {
        i++;
      }
      if (i >= length) return;
      final tag = bytes[i++];
      if (tag == 0xd9 || tag == 0xda || tag == 0) return;
      if (tag == 1 || (tag >= 0xd0 && tag <= 0xd8)) continue;
      if (i + 2 > length) return;
      final size = data.getUint16(i);
      if (size < 2) return;
      if (i + size > length) {
        if (tag == 0xe1) metadataPending = true;
        return;
      }
      final start = i + 2, end = i + size;
      if (tag == 0xe1) {
        const id = 'http://ns.adobe.com/xap/1.0/\x00';
        if (size >= 8 && _is(start, 'Exif\x00\x00')) {
          orientation ??= _orientation(bytes, start + 6, end);
        } else if (size >= id.length + 2 && _is(start, id)) {
          gpano ??= _readXmp(bytes, start + id.length, end);
        } else if (_is(start, '<')) {
          gpano ??= _readXmp(bytes, start, end);
        }
      } else if (tag >= 0xc0 &&
          tag <= 0xcf &&
          tag != 0xc4 &&
          tag != 0xc8 &&
          tag != 0xcc &&
          size >= 8) {
        height ??= data.getUint16(start + 1);
        width ??= data.getUint16(start + 3);
      }
      i = end;
    }
  }

  void _png() {
    var i = 8;
    while (i + 12 <= length) {
      final size = data.getUint32(i);
      final start = i + 8, end = start + size;
      if (_is(i + 4, 'IDAT') || _is(i + 4, 'IEND')) return;
      if (end + 4 > length) {
        if (_is(i + 4, 'iTXt')) metadataPending = true;
        return;
      }
      if (i == 8 && _is(i + 4, 'IHDR') && size == 13) {
        width = data.getUint32(start);
        height = data.getUint32(start + 4);
      } else if (_is(i + 4, 'iTXt')) {
        const key = 'XML:com.adobe.xmp\x00\x00\x00';
        if (size >= key.length + 2 && _is(start, key)) {
          // Skip null-terminated language and translated keyword. Ignore
          // compressed metadata to keep memory bounded.
          var p = start + key.length;
          for (var field = 0; field < 2; field++) {
            while (p < end && bytes[p] != 0) {
              p++;
            }
            p++;
          }
          if (p < end) gpano ??= _readXmp(bytes, p, end);
        }
      } else if (_is(i + 4, 'eXIf')) {
        orientation ??= _orientation(bytes, start, end);
      }
      i = end + 4;
    }
  }

  int _le24(int i) => data.getUint16(i, Endian.little) + (bytes[i + 2] << 16);

  void _webp() {
    final limit = data.getUint32(4, Endian.little) + 8;
    var i = 12;
    while (i + 8 <= length && i + 8 <= limit) {
      final size = data.getUint32(i + 4, Endian.little);
      final start = i + 8, end = start + size;
      if (end > limit) return;
      // The compressed pixels in a VP8/VP8L chunk routinely extend past
      // the probe. Dimensions live in the first ten (or five) bytes.
      if (_is(i, 'VP8X') && size >= 10 && start + 10 <= length) {
        // VP8X flag bit 2 announces XMP after the compressed image data.
        metadataPending = (bytes[start] & 0x04) != 0 && limit > length;
        width ??= _le24(start + 4) + 1;
        height ??= _le24(start + 7) + 1;
      } else if (_is(i, 'VP8L') &&
          size >= 5 &&
          start + 5 <= length &&
          bytes[start] == 0x2f) {
        final bits = data.getUint32(start + 1, Endian.little);
        width ??= (bits & 0x3fff) + 1;
        height ??= ((bits >> 14) & 0x3fff) + 1;
      } else if (_is(i, 'VP8 ') &&
          size >= 10 &&
          start + 10 <= length &&
          _is(start + 3, '\x9d\x01\x2a')) {
        width ??= data.getUint16(start + 6, Endian.little) & 0x3fff;
        height ??= data.getUint16(start + 8, Endian.little) & 0x3fff;
      } else if (_is(i, 'XMP ')) {
        metadataPending = end > length;
        if (!metadataPending) gpano ??= _readXmp(bytes, start, end);
      } else if (end <= length && _is(i, 'EXIF')) {
        final prefix = size >= 6 && _is(start, 'Exif\x00\x00') ? 6 : 0;
        orientation ??= _orientation(bytes, start + prefix, end);
      }
      i = end + (size & 1);
    }
  }
}
