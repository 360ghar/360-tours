import '../models/models.dart';
import 'capture_paths.dart';

/// Guided rooms written by older builds carry no captureLogDir. Their
/// preview path identifies them even if a crash removed the session log.
bool isGuidedPreviewPath(String? path) =>
    path?.replaceAll('\\', '/').endsWith('/stitch/panorama.jpg') ?? false;

/// A pre-upgrade room request may have succeeded before its scene ID was
/// saved. A local preview alone cannot prove the remote tour is safe.
bool containsGuidedRoom(Iterable<Room> rooms) =>
    rooms.any((room) => isGuidedPreviewPath(room.panoramaPath));

extension GuidedPreview on ScanAsset {
  bool get isGuidedCapture =>
      captureLogDir != null || isGuidedPreviewPath(panoramaPath);

  bool get hasPrivatePreview =>
      deletePending ||
      (isGuidedCapture || galleryUpload || isIntakePath(panoramaPath ?? '')) &&
      !published;
}
