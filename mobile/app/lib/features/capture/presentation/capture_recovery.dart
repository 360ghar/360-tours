import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/models/models.dart';
import '../../../core/repositories/repositories.dart';
import '../../../core/storage/capture_paths.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/upload/upload_queue.dart';
import '../data/capture_references.dart';
import '../data/capture_session_store.dart';
import '../domain/stitching/stitcher_service.dart';

/// Retry only when the original frames still exist and no panorama was saved.
/// Returns a displayable error, or null on success.
///
/// A guided asset ([ScanAsset.captureLogDir] set) is refused at once and
/// nothing changes: the legacy ladder would stitch its sensor-native frames
/// with informational orientations. It is saved only after its preview
/// stitch passed, so it always has a panorama (`ws1-m1-1-capture-ux.md`,
/// Decision Log "no stitch retry for guided assets"). No screen calls this
/// function yet (`tech-debt-tracker.md` TD-025).
Future<String?> retryStitch({
  required ScanAsset asset,
  required AssetRepository assets,
  required UploadQueue queue,
  String? outDir,
  bool preferDevice = true,
  StitcherService stitcher = const StitcherService(),
}) async {
  if (asset.captureLogDir != null) {
    return 'A guided capture cannot be stitched again — delete this scan '
        'and re-capture';
  }
  if (asset.framePaths.isEmpty) {
    return 'No captured frames to stitch — delete this scan and re-capture';
  }
  try {
    final dir =
        outDir ??
        '${(await getApplicationDocumentsDirectory()).path}/'
            'stitch_retry/${DateTime.now().millisecondsSinceEpoch}';
    await Directory(dir).create(recursive: true);
    final result = await stitcher.stitch(
      framePaths: asset.framePaths,
      orientations: asset.frameOrientations,
      outDir: dir,
      preferDevice: preferDevice,
    );
    final stitched = asset.copyWith(
      status: result.naive
          ? AssetStatus.pendingCloudStitch
          : AssetStatus.stitching,
      panoramaPath: result.panoramaPath,
      thumbnailPath: result.thumbnailPath,
    );
    await assets.saveAsset(stitched);
    await assets.enqueueUpload(stitched);
    return null;
  } catch (e) {
    await assets.saveAsset(asset.copyWith(status: AssetStatus.failed));
    return 'Stitching failed: $e — try re-capturing';
  }
}

/// Deletes capture session folders that no saved record owns, older than
/// [maxAge] (recent folders may still be in use). A folder is owned when a
/// record names it or a file under it ([referencedCapturePaths]: frames for
/// the cloud re-stitch, panoramas, a guided asset's `captureLogDir`), when
/// it is the folder of the guided session record (`active_guided`), or when
/// it holds a frame of the legacy session record (`active`), which the
/// capture screen can still offer to resume.
Future<void> sweepOrphanedCaptures({
  required LocalStore store,
  Directory? docsDir,
  Duration maxAge = const Duration(hours: 24),
}) async {
  final root = docsDir ?? await getApplicationDocumentsDirectory();
  final captures = Directory('${root.path}/captures');
  if (!isSafeCapturePath(captures.path, root) || !await captures.exists()) {
    return;
  }
  // A collection file set aside as corrupt may still hold records that name
  // these folders, and nothing can read it yet: delete nothing until it is
  // restored or removed.
  if (hasSetAsideCollections(root)) return;
  final referenced = await referencedCapturePaths(store);
  final sessions = CaptureSessionStore(store);
  referenced.addAll(await sessions.heldPaths());
  final now = DateTime.now();
  await for (final entry in captures.list(followLinks: false)) {
    // Only the owner manifest can authorize removing gallery originals.
    if (entry is! Directory || isIntakePath(entry.path)) continue;
    try {
      // Session dirs are named with their creation epoch-ms, which is more
      // reliable than mtime (writing frames bumps the dir mtime). Fall back
      // to mtime for dirs with non-timestamp names.
      final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
      final nameTs = name != null ? int.tryParse(name) : null;
      final created = nameTs != null
          ? DateTime.fromMillisecondsSinceEpoch(nameTs)
          : entry.statSync().modified;
      if (now.difference(created) < maxAge) continue;
      if (!isSafeCapturePath(captures.path, root) ||
          !isSafeCapturePath(entry.path, captures) ||
          isFolderOwned(entry.path, referenced)) {
        continue;
      }
      await entry.delete(recursive: true);
      debugPrint('sweepOrphanedCaptures: deleted ${entry.path}/');
    } catch (e) {
      debugPrint('sweepOrphanedCaptures: skipped ${entry.path}: $e');
    }
  }
}
