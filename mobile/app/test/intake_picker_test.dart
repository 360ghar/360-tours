import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';

import 'support/pano_samples.dart';

/// A grant with no filesystem path and no whole-file read.
final class _ContentFile extends PlatformFile {
  _ContentFile(this.name, this.data);
  @override
  final String name;
  final Uint8List data;
  @override
  Uri get uri => Uri.parse('content://example.invalid/picked');
  @override
  Never get xFile => throw UnsupportedError('no file path');
  @override
  int? lengthSync() => null;
  @override
  Future<int?> length() async => null;
  @override
  Future<Uint8List> readAsBytes() => throw UnsupportedError('use stream');
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(data);
}

class _Platform extends FilePickerPlatform {
  FileType? type;
  int? quality;
  DarwinOptions? options;
  List<String>? allowed;
  final source = jpeg(4000, 2000, packet: xmp(), orientation: 6);
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    this.type = type;
    quality = compressionQuality;
    options = darwinOptions;
    allowed = allowedExtensions;
    return [_ContentFile('one.jpg', source), _ContentFile('two.jpg', source)];
  }
}

void main() {
  test('picker requests originals through both adapters and streams content grants', () async {
    final original = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = original);
    final host = _Platform();
    FilePickerPlatform.instance = host;
    const picker = SystemIntakePicker();
    final photos = await picker.pickPhotos();
    expect(host.type, FileType.image);
    expect(host.allowed, isNull);
    expect(host.quality, 0);
    expect(
      host.options!.assetRepresentationMode,
      DarwinAssetRepresentationMode.current,
    );
    expect(photos.map((p) => p.name), ['one.jpg', 'two.jpg']);
    expect(photos.first.sizeBytes, isNull);
    expect(await photos.first.openRead().single, host.source);
    final files = await picker.pickFiles();
    expect(host.type, FileType.custom);
    expect(
      host.allowed,
      unorderedEquals([
        'jpg',
        'jpeg',
        'png',
        'webp',
        'heic',
        'heif',
        'insp',
        'insv',
      ]),
    );
    expect(host.quality, 0);
    expect(await files.last.openRead().single, host.source);
  });
}
