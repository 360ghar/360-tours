import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/models/models.dart';
import '../../../core/repositories/repositories.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/upload/upload_queue.dart';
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

/// Cloud re-stitching needs saved frames. Recent folders may still be in use.
Future<void> sweepOrphanedCaptures({
  required LocalStore store,
  Directory? docsDir,
  Duration maxAge = const Duration(hours: 24),
}) async {
  final root = docsDir ?? await getApplicationDocumentsDirectory();
  final captures = Directory('${root.path}/captures');
  if (!await captures.exists()) return;
  // A collection file set aside as corrupt may still hold records that name
  // these folders, and nothing can read it yet: delete nothing until it is
  // restored or removed.
  await for (final e in root.list()) {
    final name = e.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
    if (e is File &&
        (name.startsWith('assets.json.corrupt-') ||
            name.startsWith('rooms.json.corrupt-'))) {
      return;
    }
  }
  // Records the app set aside (unreadable now, restorable later) still own
  // their files, like live ones.
  Iterable<Map<String, dynamic>> held(List<Map<String, dynamic>> entries) => [
    for (final entry in entries)
      if (entry['record'] is Map)
        Map<String, dynamic>.from(entry['record'] as Map),
  ];
  final assetRecords = [
    ...await store.readAll('assets'),
    ...held(await store.readAll('assets_quarantine')),
  ];
  final roomRecords = [
    ...await store.readAll('rooms'),
    ...held(await store.readAll('rooms_quarantine')),
  ];
  final referenced = <String>{
    for (final a in assetRecords) ...[
      if (a['panoramaPath'] is String) a['panoramaPath'] as String,
      if (a['thumbnailPath'] is String) a['thumbnailPath'] as String,
      // Read defensively: a quarantined record may hold anything, and one bad
      // record must not stop the cleanup.
      if (a['framePaths'] case final List frames)
        for (final f in frames)
          if (f is String) f,
    ],
    for (final r in roomRecords)
      if (r['panoramaPath'] is String) r['panoramaPath'] as String,
  };
  final now = DateTime.now();
  await for (final entry in captures.list()) {
    if (entry is! Directory) continue;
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
      final dirPath = '${entry.path}/';
      if (referenced.any((p) => p.startsWith(dirPath))) continue;
      await entry.delete(recursive: true);
      debugPrint('sweepOrphanedCaptures: deleted $dirPath');
    } catch (e) {
      debugPrint('sweepOrphanedCaptures: skipped ${entry.path}: $e');
    }
  }
}
