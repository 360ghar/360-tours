import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A picker grant can be a content URI. No absolute source path or broad
/// storage permission is required. The stream is consumed exactly once.
class PickedFile {
  const PickedFile({
    required this.name,
    required this.openRead,
    this.sizeBytes,
  });

  final String name;
  final int? sizeBytes;
  final Stream<List<int>> Function() openRead;
}

abstract interface class IntakePicker {
  Future<List<PickedFile>> pickPhotos();
  Future<List<PickedFile>> pickFiles();
}

final intakePickerProvider = Provider<IntakePicker>(
  (_) => const SystemIntakePicker(),
);

class SystemIntakePicker implements IntakePicker {
  const SystemIntakePicker();

  @override
  Future<List<PickedFile>> pickPhotos() => _pick(FileType.image);

  @override
  Future<List<PickedFile>> pickFiles() => _pick(FileType.custom);

  Future<List<PickedFile>> _pick(FileType type) async {
    final files = await FilePicker.pickFiles(
      type: type,
      allowedExtensions: type == FileType.custom
          ? const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'insp', 'insv']
          : null,
      // Preserve EXIF and GPano in the provider's original representation.
      compressionQuality: 0,
      darwinOptions: const DarwinOptions(
        assetRepresentationMode: DarwinAssetRepresentationMode.current,
      ),
    );
    return [
      for (final file in files)
        PickedFile(
          name: file.name,
          sizeBytes: file.lengthSync(),
          openRead: file.readAsByteStream,
        ),
    ];
  }
}
