import 'dart:io';

import '../../../core/models/models.dart';
import '../../../core/repositories/repositories.dart';
import '../../../core/upload/upload_queue.dart';
import '../data/capture_session_store.dart';
import '../data/map_anchor_store.dart';
import '../domain/guided_session.dart';
import '../domain/stitching/preview_stitcher.dart';
import 'guided_frames.dart';

/// The new-tour asset of a finished guided capture (ExecPlan
/// `ws1-m1-1-capture-ux.md`, C1).
///
/// Status `stitching`: the status `StitchPipeline.stitchAndUpload` writes
/// after a device stitch. The queue holds guided previews privately and
/// `sweepStuckUploads` recovers the job after a kill. The frame lists are in
/// target order and parallel. [ScanAsset.captureLogDir] marks the asset as
/// guided: it never gets the legacy cloud stitch.
ScanAsset guidedAsset({
  required String id,
  required String ownerId,
  required String name,
  required DateTime createdAt,
  required GuidedSessionRecord record,
  required GuidedFrames frames,
  required PreviewStitchResult stitch,
  required Set<int> skippedTargets,
  int? propertyId,
}) {
  final ordered = frames.inTargetOrder();
  final lowQualityCount = ordered.where((f) => f.lowQuality).length;
  return ScanAsset(
    id: id,
    ownerId: ownerId,
    name: name,
    status: AssetStatus.stitching,
    createdAt: createdAt,
    panoramaPath: stitch.panoramaPath,
    thumbnailPath: stitch.thumbnailPath,
    framePaths: [for (final f in ordered) f.framePath],
    frameOrientations: [
      for (final f in ordered)
        FrameOrientation(
          yaw: f.appYawPitch.yawDeg,
          pitch: f.appYawPitch.pitchDeg,
        ),
    ],
    frameTargetIndices: [for (final f in ordered) f.targetIndex],
    frameLowQuality: [for (final f in ordered) f.lowQuality],
    captureHFovDeg: record.plan.profile.hFovDeg,
    captureVFovDeg: record.plan.profile.vFovDeg,
    captureCoveragePercent: stitch.report.coverageFraction * 100,
    captureExposureScore: stitch.exposureScore,
    captureSharpnessScore: stitch.sharpnessScore,
    captureFrameCount: ordered.length,
    capturePlanTargetCount: record.plan.length,
    captureSkippedCount: skippedTargets.length,
    captureLowQualityCount: lowQualityCount,
    propertyId: propertyId,
    captureLogDir: record.sessionDir,
  );
}

/// Saves a finished guided capture and queues its upload, then clears the
/// guided record. Returns the id of the asset (the new tour, or the parent
/// of the new room).
///
/// The new asset (or room) takes the id [GuidedSessionRecord.sessionId], so
/// a retry after a failed save upserts the same record and never writes a
/// second asset over the same session folder.
///
/// - New tour ([GuidedSessionRecord.intoAssetId] null): [guidedAsset] →
///   `saveAssetMerged` → `enqueueUpload`. A retry keeps the saved asset and
///   sets only the name (the screen retries with the same name and
///   property).
/// - Room: `Room(panoramaPath)` → `saveRoomMerged` →
///   `UploadQueue.enqueueRoom`. A parent asset that no longer exists throws
///   [StateError] before anything is saved. A retry keeps the saved room's
///   `remoteSceneId`, `status` and `lastError`, so a finished upload does
///   not run again.
///
/// The merge reads the stored record and writes in one locked step, so an
/// upload step that writes the same record during the save is kept; the
/// queue gets the merged record.
///
/// The record is cleared last. A kill before the clear leaves a record
/// whose folder an asset owns; C2 detects that case.
Future<String> saveGuidedCapture({
  required AssetRepository assets,
  required UploadQueue queue,
  required CaptureSessionStore sessions,
  required Directory capturesRoot,
  required GuidedSessionRecord record,
  required GuidedFrames frames,
  required PreviewStitchResult stitch,
  required Set<int> skippedTargets,
  required String name,
  required String ownerId,
  int? propertyId,
  DateTime? now,
}) async {
  if (ownerId.isEmpty || record.ownerId != ownerId) {
    throw StateError('Capture owner changed');
  }
  CaptureSidecars(
    capturesRoot,
    record.sessionDir,
  ).writeCloudMeta(record, frames.device.platform);
  final intoAssetId = record.intoAssetId;
  final String assetId;
  if (intoAssetId != null) {
    final parent = await assets.getAsset(intoAssetId);
    if (parent == null || parent.ownerId != ownerId) {
      throw StateError('guided save: asset $intoAssetId does not exist');
    }
    // A retry merges into the room the first save wrote, in one step: its
    // upload can end before or during the retry, and a room with no
    // `remoteSceneId` uploads a second scene (review PR104-R4, PR104-R6).
    final room = await assets.saveRoomMerged(
      Room(
        id: record.sessionId,
        assetId: intoAssetId,
        name: name,
        panoramaPath: stitch.panoramaPath,
      ),
      (saved) {
        if (saved.assetId != intoAssetId) {
          throw StateError('Room parent changed');
        }
        return saved.copyWith(name: name, panoramaPath: stitch.panoramaPath);
      },
    );
    await queue.enqueueRoom(parent, room);
    assetId = intoAssetId;
  } else {
    // A retry merges into the asset the first save wrote, in one step, and
    // keeps its upload fields (`remoteTourId`, `remoteSceneId`, `status`):
    // a finished job goes on at `publish`, which does not write them again
    // (review PR104-R4, PR104-R5).
    final asset = await assets.saveAssetMerged(
      guidedAsset(
        id: record.sessionId,
        ownerId: ownerId,
        name: name,
        createdAt: now ?? DateTime.now(),
        record: record,
        frames: frames,
        stitch: stitch,
        skippedTargets: skippedTargets,
        propertyId: propertyId,
      ),
      (saved) {
        if (saved.ownerId != ownerId ||
            saved.captureLogDir != record.sessionDir) {
          throw StateError('Capture changed');
        }
        return saved.copyWith(name: name);
      },
    );
    await assets.enqueueUpload(asset);
    assetId = asset.id;
  }
  await sessions.clearGuided();
  return assetId;
}
