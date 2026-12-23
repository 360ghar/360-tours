import 'dart:io';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/models/api_dtos.dart';
import '../../../core/models/capture_session_dtos.dart';
import '../../../core/models/models.dart';
import '../../../core/models/wire_enums.dart';
import '../../../core/repositories/repositories.dart';
import '../../../core/storage/capture_paths.dart';
import '../../../core/storage/intake_manifest.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/upload/upload_step_rules.dart';

part 'pending_delete.dart';

typedef EnqueueUpload = Future<void> Function(ScanAsset asset);
typedef RemoteDelete = Future<void> Function(ScanAsset asset);
typedef RemoteDeleteScene = Future<void> Function(String sceneId);
typedef EnqueueRoomUpload = Future<void> Function(ScanAsset asset, Room room);

/// Upload-queue record for a room job, surfaced so the UI can show real
/// per-room progress/failure instead of an eternal "Uploading…". Until the
/// Room model carries its own status field (W3e), the queue record is the
/// source of truth for failed rooms.
class RoomUploadJob {
  const RoomUploadJob({
    required this.roomId,
    required this.step,
    this.lastError,
    this.retryPaid = false,
    this.retryImage = false,
  });

  final String roomId;
  final bool retryPaid, retryImage;

  /// Queue step: 'presign'…'done' or 'failed'.
  final String step;
  final String? lastError;

  bool get failed => step == 'failed';
  bool get done => step == 'done';

  /// The queue parked this job because the session expired. Not a failure —
  /// it resumes after sign-in — but it must be visible, or the row reads
  /// "Uploading…" indefinitely with no way out.
  bool get waitingForAuth => step == 'waiting-auth';

  factory RoomUploadJob.fromJson(Map<String, dynamic> json) => RoomUploadJob(
    roomId: json['roomId'] as String? ?? '',
    step: json['step'] as String? ?? '',
    lastError: json['lastError'] as String?,
    retryPaid:
        json['csKey'] != null &&
        json['lastStep'] == 'csFollow' &&
        json['csNextJobId'] == null,
    retryImage: json['csKey'] != null && json['csNextJobId'] != null,
  );
}

/// Local-first asset repository over [LocalStore]. Uploads are delegated to
/// the upload queue. Keep the record until the server confirms deletion.
///
/// [capturesRoot] (`<docs>/captures`) lets [deleteAsset] delete capture
/// session folders. A folder is deleted only when it is a direct child of
/// that root ([isDirectChildOf]); without a root no folder is deleted and the
/// orphan sweep removes it later (`ws1-m1-1-capture-ux.md`, Decision Log
/// "folder deletes use an explicit root").
class LocalAssetRepository implements AssetRepository {
  LocalAssetRepository(
    this._store, {
    this._enqueue,
    this._enqueueRoom,
    this._currentOwnerId,
    this._waitForUpload,
    this._remoteDelete,
    this._remoteDeleteScene,
    this._readRoomTour,
    this._cancelRoomCapture,
    this._readRoomCapture,
    this._roomRemoved,
    this._capturesRoot,
  });

  static const _assets = 'assets';
  static const _rooms = 'rooms';
  // Collection owned by UploadQueue; cleaned here so a deleted asset's
  // in-flight job does not linger and read now-deleted files.
  static const _uploadQueue = 'upload_queue';

  final LocalStore _store;
  final EnqueueUpload? _enqueue;
  final EnqueueRoomUpload? _enqueueRoom;
  final String? Function()? _currentOwnerId;
  final Future<void> Function()? _waitForUpload;
  final _deleting = <(String, String?), Future<void>>{};
  final RemoteDelete? _remoteDelete;
  final RemoteDeleteScene? _remoteDeleteScene;
  final Future<TourDetailDto> Function(String)? _readRoomTour;
  final Future<CaptureSessionDto> Function(String)? _cancelRoomCapture,
      _readRoomCapture;
  final Directory? _capturesRoot;
  final void Function()? _roomRemoved;

  /// Assets of [ownerId] only. The owner is checked on the raw record before
  /// anything is parsed, so another account's data is never read. A record that
  /// cannot be parsed is quarantined and the rest of the list still loads.
  @override
  Stream<List<ScanAsset>> watchAssets(String ownerId) =>
      _store.watch(_assets).asyncMap((items) => _ownedAssets(items, ownerId));

  Future<List<ScanAsset>> _ownedAssets(
    List<Map<String, dynamic>> items,
    String ownerId,
  ) async {
    final out = <ScanAsset>[];
    for (final raw in List.of(items)) {
      final owner = raw['ownerId'];
      if (owner is String && owner.isNotEmpty && owner != ownerId) continue;
      final asset = await _parseAsset(raw);
      if (asset != null && asset.ownerId == ownerId) out.add(asset);
    }
    return out..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<ScanAsset?> _parseAsset(Map<String, dynamic> raw) async {
    try {
      return ScanAsset.fromJson(raw);
    } on Object catch (e) {
      await _store.quarantineRecord(_assets, raw, e);
      return null;
    }
  }

  Future<Room?> _parseRoom(Map<String, dynamic> raw) async {
    try {
      return Room.fromJson(raw);
    } on Object catch (e) {
      await _store.quarantineRecord(_rooms, raw, e);
      return null;
    }
  }

  @override
  Future<ScanAsset?> getAsset(String id) async {
    final items = await _store.readAll(_assets);
    final json = items.where((e) => e['id'] == id).firstOrNull;
    return json == null ? null : _parseAsset(json);
  }

  @override
  Future<void> saveAsset(ScanAsset asset) async {
    await saveAssetMerged(asset, (_) => asset);
  }

  /// One locked read and write ([LocalStore.update]). A stored record that
  /// cannot be parsed is replaced, as [saveAsset] does.
  @override
  Future<ScanAsset> saveAssetMerged(
    ScanAsset asset,
    ScanAsset Function(ScanAsset stored) merge, {
    bool requireExisting = false,
  }) async {
    late ScanAsset written;
    await _store.update(_assets, asset.id, (raw) {
      final stored = _parsedOrNull(raw, ScanAsset.fromJson);
      if (requireExisting &&
          (stored == null || stored.ownerId != asset.ownerId)) {
        throw StateError('Capture removed');
      }
      written = stored == null ? asset : merge(stored);
      // A late upload callback cannot release a delete or lose its tour ID.
      if (stored != null && stored.deletePending) {
        if (written.ownerId != stored.ownerId) {
          throw StateError('Capture removed');
        }
        written = stored.copyWith(
          remoteTourId: stored.remoteTourId ?? written.remoteTourId,
        );
      }
      return written.toJson();
    });
    return written;
  }

  static T? _parsedOrNull<T>(
    Map<String, dynamic>? raw,
    T Function(Map<String, dynamic>) parse,
  ) {
    if (raw == null) return null;
    try {
      return parse(raw);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> deleteAsset(String id) => _remove(id, _currentOwnerId?.call());

  /// Account deletion can identify owned assets from their raw records,
  /// even when a malformed record cannot be decoded as a ScanAsset.
  Future<void> deleteOwnedUploadJobs(
    String ownerId,
    Set<String> assetIds,
  ) async {
    if (ownerId.trim().isEmpty || assetIds.isEmpty) return;
    await _store.deleteWhere(
      _uploadQueue,
      (row) => row['ownerId'] == ownerId && assetIds.contains(row['assetId']),
    );
  }

  Future<void> _deleteLocal(String id, ScanAsset? asset) async {
    await _store.delete(_assets, id);
    // Drop this asset's upload jobs BEFORE deleting local files, so the queue
    // stops reading them. A job mid-read may already be in flight, but no
    // future pump will pick it up again.
    if (asset != null) await deleteOwnedUploadJobs(asset.ownerId, {id});
    // Drop this asset's rooms too; keep their panorama paths for the file
    // cleanup below.
    final rooms = await _store.readAll(_rooms);
    final roomPanoramas = <String>[];
    for (final r in rooms.where((e) => e['assetId'] == id).toList()) {
      final pano = r['panoramaPath'];
      if (pano is String) roomPanoramas.add(pano);
      await _store.delete(_rooms, r['id'] as String);
    }
    // Best-effort local file cleanup; never block the UI on it. A guided
    // room's panorama is `<capturesRoot>/<session>/stitch/panorama.jpg`:
    // its whole session folder goes.
    for (final pano in roomPanoramas) {
      await _deleteRoomFiles(pano);
    }
    if (asset == null) return;
    final root = _capturesRoot;
    if (asset.galleryUpload) {
      if (root != null) IntakeManifest.remove(root, asset.id, asset.ownerId);
    } else {
      for (final path in [
        asset.panoramaPath,
        asset.thumbnailPath,
        ...asset.framePaths,
      ]) {
        if (path != null) await _deleteFile(path);
      }
      final logDir = asset.captureLogDir;
      if (logDir != null) await _deleteSessionFolder(logDir);
    }
  }

  Future<void> _deleteFile(String path) async {
    if (isIntakePath(path)) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // already gone
    }
  }

  /// Deletes [path] recursively only when it is a direct child of the
  /// captures root (never the root, never outside it).
  Future<void> _deleteSessionFolder(String path) async {
    final root = _capturesRoot;
    if (root == null ||
        isIntakePath(path) ||
        !isDirectChildOf(path, root) ||
        !isSafeCapturePath(path, root)) {
      return;
    }
    try {
      await Directory(path).delete(recursive: true);
    } on FileSystemException {
      // already gone; the orphan sweep retries later
    }
  }

  @override
  Future<List<Room>> getRooms(String assetId) async =>
      _roomsOf(await _store.readAll(_rooms), assetId);

  @override
  Stream<List<Room>> watchRooms(String assetId) =>
      _store.watch(_rooms).asyncMap((items) => _roomsOf(items, assetId));

  Future<List<Room>> _roomsOf(
    List<Map<String, dynamic>> items,
    String assetId,
  ) async {
    final out = <Room>[];
    for (final raw in items.where((e) => e['assetId'] == assetId).toList()) {
      final room = await _parseRoom(raw);
      if (room != null) out.add(room);
    }
    return out;
  }

  @override
  Future<void> saveRoom(Room room) => _store.upsert(_rooms, room.toJson());

  /// As [saveAssetMerged].
  @override
  Future<Room> saveRoomMerged(
    Room room,
    Room Function(Room stored) merge, {
    bool requireExisting = false,
  }) async {
    late Room written;
    await _store.update(_rooms, room.id, (raw) {
      final stored = _parsedOrNull(raw, Room.fromJson);
      if (requireExisting &&
          (stored == null || stored.assetId != room.assetId)) {
        throw StateError('Room removed');
      }
      written = stored == null ? room : merge(stored);
      return written.toJson();
    });
    return written;
  }

  /// Deletes the scene on the server first, then the local room. A failed
  /// remote delete throws (the room stays, so the user is not told it is gone
  /// while the tour still shows it). A 404 means the scene is already gone.
  /// The server removes the hotspots that pointed at the scene; the hotspot
  /// editor reads the list fresh each time it opens.
  @override
  Future<void> deleteRoom(String assetId, String roomId) async {
    final rooms = await getRooms(assetId);
    final room = rooms.where((r) => r.id == roomId).firstOrNull;
    if (room == null) return;
    var sceneId = room.remoteSceneId;
    final deleteScene = _remoteDeleteScene;
    final parent = await getAsset(assetId);
    void checkOwner() {
      if (_currentOwnerId != null &&
          (parent == null ||
              parent.ownerId.isEmpty ||
              _currentOwnerId() != parent.ownerId)) {
        throw StateError('Room owner changed');
      }
    }

    checkOwner();
    final cancel = _cancelRoomCapture;
    final job = (await _store.readAll(_uploadQueue))
        .where((j) => j['id'] == 'room-$roomId')
        .singleOrNull;
    var cancelled = false;
    Future<bool> verifyTarget(String target) async {
      if (target == parent?.remoteSceneId) {
        throw StateError('Cannot delete the main room');
      }
      final read = _readRoomTour;
      final tourId = parent?.remoteTourId;
      if (parent == null || tourId == null || read == null) {
        throw StateError('Cannot verify the parent tour');
      }
      final detail = await forApiOwner(parent.ownerId, () => read(tourId));
      final current = detail.scenes.where((s) => s.id == target).singleOrNull;
      if (detail.tour.id != tourId ||
          detail.mainSceneId == null ||
          detail.mainSceneId == target ||
          (current == null && !cancelled) ||
          (current != null &&
              (current.tourId != tourId ||
                  (job?['originalKey'] != null &&
                      current.originalKey != job?['originalKey']) ||
                  (room.panoramaUrl != null &&
                      current.imageUrl != room.panoramaUrl)))) {
        throw StateError('Remote room identity changed');
      }
      checkOwner();
      return current != null;
    }

    if (parent != null &&
        job != null &&
        (cancel != null || deleteScene != null)) {
      if ((job['ownerId'] != parent.ownerId ||
          (sceneId != null &&
              job['sceneId'] != null &&
              job['sceneId'] != sceneId) ||
          job['assetId'] != assetId ||
          job['roomId'] != roomId ||
          (job['tourId'] != null && job['tourId'] != parent.remoteTourId))) {
        throw StateError('Room identity changed');
      }
      if (job['step'] != 'done' &&
          cancel != null &&
          job['csSessionId'] is String) {
        final session = job['csSessionId'] as String;
        final known = sceneId ?? job['sceneId'] as String?;
        if (known != null) await verifyTarget(known);
        final record = await forApiOwner(parent.ownerId, () async {
          try {
            return await cancel(session);
          } on ApiException catch (e) {
            final read = _readRoomCapture;
            if (e.statusCode != 400 || read == null) rethrow;
            checkOwner();
            final detail = await read(session);
            if (!const {
              CaptureSessionStatus.ready,
              CaptureSessionStatus.failed,
            }.contains(detail.status)) {
              rethrow;
            }
            return detail;
          }
        });
        cancelled = record.status == CaptureSessionStatus.cancelled;
        final group = record.processing?.items.singleOrNull;
        if (record.id != session ||
            record.tourId != parent.remoteTourId ||
            job['tourId'] != record.tourId ||
            (group == null &&
                (record.status != CaptureSessionStatus.cancelled ||
                    record.processing?.items.isNotEmpty == true ||
                    job['sceneId'] != null)) ||
            (group != null &&
                (group.roomId != roomId ||
                    group.roomId != job['roomKey'] ||
                    group.waypointId != 'w0' ||
                    group.sceneId.isEmpty ||
                    (job['sceneId'] != null &&
                        group.sceneId != job['sceneId']) ||
                    (sceneId != null && sceneId != group.sceneId) ||
                    parent.remoteSceneId == null ||
                    group.sceneId == parent.remoteSceneId))) {
          throw StateError('Cannot verify the room scene');
        }
        sceneId ??= group?.sceneId;
      } else if (job['privatePano'] == true) {
        if (job['derivePosted'] == true) {
          throw StateError('Room attachment is still being reconciled');
        }
        sceneId ??= job['sceneId'] as String?;
      }
    }
    checkOwner();
    if (sceneId != null && sceneId == parent?.remoteSceneId) {
      throw StateError('Cannot delete the main room');
    }
    final target = sceneId;
    if (target != null && deleteScene != null) {
      final exists = await verifyTarget(target);
      try {
        // Cancelling a pending session may have already removed its scene.
        if (exists && parent != null) {
          await forApiOwner(parent.ownerId, () => deleteScene(target));
        }
      } on ApiException catch (e) {
        if (e.statusCode != 404) rethrow;
      }
    }
    checkOwner();
    await _store.delete(_rooms, roomId);
    await _store.delete(_uploadQueue, 'room-$roomId');
    _roomRemoved?.call();
    final pano = room.panoramaPath;
    if (pano != null) await _deleteRoomFiles(pano);
  }

  /// Deletes a room panorama. A guided room's panorama is
  /// `<capturesRoot>/<session>/stitch/panorama.jpg`: its whole session
  /// folder (frames, previews, session.json) goes too.
  Future<void> _deleteRoomFiles(String pano) async {
    await _deleteFile(pano);
    final stitchDir = File(pano).parent;
    if (stitchDir.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ==
        'stitch') {
      await _deleteSessionFolder(stitchDir.parent.path);
    }
  }

  @override
  Future<void> enqueueUpload(ScanAsset asset) async {
    if (_enqueue == null) return;
    await _enqueue(asset);
  }

  // ---- Room upload jobs ----------------------------------------------------

  /// Watch queue records for this asset's room jobs. A room whose record
  /// reaches `failed` is terminally failed (the queue gives up after 8
  /// attempts) — surfaces the forever-"Uploading…" state as a real failure.
  Stream<List<RoomUploadJob>> watchRoomUploadJobs(String assetId) => _store
      .watch(_uploadQueue)
      .map(
        (jobs) => jobs
            .where((j) => j['kind'] == 'room' && j['assetId'] == assetId)
            .map(RoomUploadJob.fromJson)
            .toList(),
      );

  /// Re-enqueue a standard room. Guided retries require explicit consent.
  /// A standard room resumes its upload with a fresh `presign`
  /// (the existing tour is reused — the room job never recreates it) and
  /// re-pumps the queue. Safe to call for rooms that are not failed (the
  /// queue upserts the same job id and keeps a single record).
  ///
  /// Returns false when nothing was queued: a room that failed before it had a
  /// stitched panorama has nothing to upload, so the caller must tell the user
  /// to delete it and capture it again.
  Future<bool> retryRoomUpload(String assetId, String roomId) async {
    final enqueueRoom = _enqueueRoom;
    if (enqueueRoom == null) return false;
    final asset = await getAsset(assetId);
    if (asset == null) return false;
    final rooms = await getRooms(assetId);
    final room = rooms.where((r) => r.id == roomId).firstOrNull;
    if (room == null || room.panoramaPath == null) return false;
    await enqueueRoom(asset, room);
    return true;
  }
}
