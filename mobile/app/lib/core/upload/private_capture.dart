part of 'upload_queue.dart';

/// Preserve the sources for capture-session upload. The legacy pipeline
/// would send the unprocessed local preview as the tour panorama, even
/// after a restart at confirm, createScene or publish.
extension _PrivateCapture on UploadQueue {
  Future<void> _holdPreview(
    ScanAsset asset,
    Map<String, dynamic>? old, {
    Room? room,
  }) async {
    if (old != null && !_jobOwner(old)) return;
    final owner = _currentOwnerId;
    if (owner != null && owner() != asset.ownerId) return;
    final oldSignature = old?['presigned'];
    final held = <String, dynamic>{
      'id': room == null ? asset.id : 'room-${room.id}',
      'assetId': asset.id,
      'ownerId': asset.ownerId,
      'kind': room == null ? 'asset' : 'room',
      if (room != null) 'roomId': room.id,
      'step': 'awaitingCaptureSession',
      'tourId': asset.remoteTourId ?? old?['tourId'],
      'sceneId':
          (room == null ? asset.remoteSceneId : room.remoteSceneId) ??
          old?['sceneId'],
      'cloudStitch': false,
      'attempts': 0,
      // Old requests may be outstanding at upgrade. Retain IDs to
      // reconcile those attempts and never carry a signed URL forward.
      if (old != null) ...{
        'legacyStep': old['legacyStep'] ?? old['lastStep'] ?? old['step'],
        for (final key in [
          'stitchJobId',
          'stitchStartedAt',
          'uploadId',
          'legacyUploadId',
        ])
          if (old[key] != null) key: old[key],
        if (oldSignature is Map && oldSignature['uploadId'] is String)
          'legacyUploadId': oldSignature['uploadId'],
      },
    };
    if (room == null &&
        asset.hasPrivatePreview &&
        asset.status != AssetStatus.ready) {
      await _saveIfAlive(
        asset.id,
        (current) =>
            current.ownerId == asset.ownerId && current.hasPrivatePreview
            ? current.copyWith(
                status: AssetStatus.ready,
                cloudStitchPending: false,
              )
            : current,
      );
    }
    await _store.upsert(UploadQueue._collection, held);
  }
}
