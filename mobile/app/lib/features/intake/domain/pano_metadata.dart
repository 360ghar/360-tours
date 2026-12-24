part of 'pano_probe.dart';

/// Original panorama dimensions can differ from a resized export. Crop
/// offsets are measured on the original canvas, in pixels.
class GPano {
  const GPano({
    required this.projection,
    required this.hasCrop,
    this.fullW,
    this.fullH,
    this.croppedW,
    this.croppedH,
    this.left,
    this.top,
  });

  final String projection;
  final bool hasCrop;
  final int? fullW, fullH, croppedW, croppedH, left, top;
}

const _namespace = 'http://ns.google.com/photos/1.0/panorama/';
const _cropFields = [
  'FullPanoWidthPixels',
  'FullPanoHeightPixels',
  'CroppedAreaImageWidthPixels',
  'CroppedAreaImageHeightPixels',
  'CroppedAreaLeftPixels',
  'CroppedAreaTopPixels',
];

GPano? _readXmp(Uint8List bytes, int start, int end) {
  final fields = <String, String>{};
  try {
    final text = utf8.decode(Uint8List.sublistView(bytes, start, end)).trim();
    // Never allow DTDs, entity declarations or embedded binary data.
    if (text.contains('<!') || text.contains('\x00')) return null;
    final events = parseEvents(
      text,
      validateNesting: true,
      validateDocument: true,
      validateNamespace: true,
      withNamespace: true,
      withParent: true,
    );
    var depth = 0, count = 0;
    for (final event in events) {
      if (++count > 4096) return null;
      if (event is XmlStartElementEvent) {
        if (!event.isSelfClosing && ++depth > 40) return null;
        if (event.attributes.length > 512) return null;
        for (final attr in event.attributes) {
          if (attr.namespaceUri == _namespace) {
            fields[attr.localName] = attr.value.trim();
          }
        }
      } else if (event is XmlEndElementEvent) {
        depth--;
      } else if (event is XmlTextEvent) {
        final parent = event.parent;
        if (parent != null && parent.namespaceUri == _namespace) {
          fields[parent.localName] = event.value.trim();
        }
      }
    }
  } on Exception {
    return null;
  } on ArgumentError {
    return null;
  }
  if (fields.isEmpty) return null;
  int? pixel(int index) {
    final value = fields[_cropFields[index]];
    return value != null && RegExp(r'^[0-9]{1,8}$').hasMatch(value)
        ? int.tryParse(value)
        : null;
  }

  return GPano(
    projection: (fields['ProjectionType'] ?? 'equirectangular').toLowerCase(),
    hasCrop: _cropFields.any(fields.containsKey),
    fullW: pixel(0),
    fullH: pixel(1),
    croppedW: pixel(2),
    croppedH: pixel(3),
    left: pixel(4),
    top: pixel(5),
  );
}

/// Read only IFD0 orientation. Do not follow other offsets or decode a
/// thumbnail. The intake service classifies the stored grid before EXIF.
int? _orientation(Uint8List bytes, int start, int end) {
  if (end - start < 8) return null;
  final data = ByteData.sublistView(bytes, start, end);
  final order = switch (data.getUint16(0)) {
    0x4949 => Endian.little,
    0x4d4d => Endian.big,
    _ => null,
  };
  if (order == null || data.getUint16(2, order) != 42) return null;
  final offset = data.getUint32(4, order);
  if (offset < 8 || offset + 2 > data.lengthInBytes) return null;
  final count = data.getUint16(offset, order);
  if (offset + 2 + count * 12 > data.lengthInBytes) return null;
  for (var row = 0; row < count; row++) {
    final pos = offset + 2 + row * 12;
    if (data.getUint16(pos, order) == 0x112 &&
        data.getUint16(pos + 2, order) == 3 &&
        data.getUint32(pos + 4, order) == 1) {
      final value = data.getUint16(pos + 8, order);
      return value >= 1 && value <= 8 ? value : null;
    }
  }
  return null;
}
