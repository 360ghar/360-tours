import 'dart:convert';
import 'dart:typed_data';

/// Tiny header fixtures. The pixel stream is deliberately absent.
List<int> _be(int n, int bytes) => [
  for (int i = bytes - 1; i >= 0; i--) (n >> (i * 8)) & 255,
];
List<int> _le(int n, int bytes) => _be(n, bytes).reversed.toList();

String xmp({
  int fullW = 4000,
  int fullH = 2000,
  int cropW = 4000,
  int cropH = 2000,
  int left = 0,
  int top = 0,
  String projection = 'equirectangular',
  bool children = false,
  String prefix = 'GPano',
}) {
  final fields = {
    'ProjectionType': projection,
    'FullPanoWidthPixels': fullW,
    'FullPanoHeightPixels': fullH,
    'CroppedAreaImageWidthPixels': cropW,
    'CroppedAreaImageHeightPixels': cropH,
    'CroppedAreaLeftPixels': left,
    'CroppedAreaTopPixels': top,
  };
  final body = fields.entries
      .map(
        (e) => children
            ? '<$prefix:${e.key}>${e.value}</$prefix:${e.key}>'
            : '$prefix:${e.key}="${e.value}"',
      )
      .join(' ');
  return '<x:xmpmeta xmlns:x="adobe:ns:meta/" xmlns:$prefix="http://ns.google.com/photos/1.0/panorama/">'
      '${children ? '<properties>$body</properties>' : '<properties $body/>'}</x:xmpmeta>';
}

List<int> tiffOrientation(int n, {bool big = false}) {
  List<int> bytes(int n, int len) => big ? _be(n, len) : _le(n, len);
  return [
    ...ascii.encode(big ? 'MM' : 'II'),
    ...bytes(42, 2),
    ...bytes(8, 4),
    ...bytes(1, 2),
    ...bytes(0x112, 2),
    ...bytes(3, 2),
    ...bytes(1, 4),
    ...bytes(n, 2),
    0,
    0,
    0,
    0,
    0,
    0,
  ];
}

Uint8List jpeg(
  int w,
  int h, {
  String? packet,
  int? orientation,
  bool big = false,
}) {
  List<int> segment(int marker, List<int> content) => [
    255,
    marker,
    ..._be(content.length + 2, 2),
    ...content,
  ];
  return Uint8List.fromList([
    255,
    216,
    if (orientation != null)
      ...segment(0xe1, [
        ...ascii.encode('Exif\x00\x00'),
        ...tiffOrientation(orientation, big: big),
      ]),
    if (packet != null)
      ...segment(0xe1, [
        ...ascii.encode('http://ns.adobe.com/xap/1.0/\x00'),
        ...utf8.encode(packet),
      ]),
    ...segment(0xc2, [8, ..._be(h, 2), ..._be(w, 2), 1, 1, 17, 0]),
    255,
    217,
  ]);
}

Uint8List png(int w, int h, {String? packet, int? orientation}) {
  List<int> chunk(String type, List<int> content) => [
    ..._be(content.length, 4),
    ...ascii.encode(type),
    ...content,
    0,
    0,
    0,
    0,
  ];
  return Uint8List.fromList([
    137,
    80,
    78,
    71,
    13,
    10,
    26,
    10,
    ...chunk('IHDR', [..._be(w, 4), ..._be(h, 4), 8, 2, 0, 0, 0]),
    if (orientation != null) ...chunk('eXIf', tiffOrientation(orientation)),
    if (packet != null)
      ...chunk('iTXt', [
        ...ascii.encode('XML:com.adobe.xmp'),
        0,
        0,
        0,
        0,
        0,
        ...utf8.encode(packet),
      ]),
    ...chunk('IEND', []),
  ]);
}

Uint8List webp(int w, int h, String type, {String? packet, int? orientation}) {
  List<int> chunk(String type, List<int> content) => [
    ...ascii.encode(type),
    ..._le(content.length, 4),
    ...content,
    if (content.length.isOdd) 0,
  ];
  final dims = switch (type) {
    'VP8X' => [0, 0, 0, 0, ..._le(w - 1, 3), ..._le(h - 1, 3)],
    'VP8L' => [0x2f, ..._le((w - 1) | ((h - 1) << 14), 4)],
    _ => [0, 0, 0, 0x9d, 1, 0x2a, ..._le(w, 2), ..._le(h, 2)],
  };
  final body = [
    ...ascii.encode('WEBP'),
    ...chunk(type, dims),
    if (orientation != null)
      ...chunk('EXIF', tiffOrientation(orientation, big: true)),
    if (packet != null) ...chunk('XMP ', utf8.encode(packet)),
  ];
  return Uint8List.fromList([
    ...ascii.encode('RIFF'),
    ..._le(body.length, 4),
    ...body,
  ]);
}
