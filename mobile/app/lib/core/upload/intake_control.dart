part of 'upload_queue.dart';

extension _IntakeControl on UploadQueue {
  Future<void> _acceptGallery(ScanAsset asset, List<IntakeSource> items) async {
    final root = _capturesRoot;
    if (root == null || !_owns(asset.ownerId)) {
      throw StateError('Gallery closed');
    }
    final previous = IntakeManifest.recover(
      root,
      asset.ownerId,
    ).where((m) => m.id == asset.id).firstOrNull;
    final manifest = previous ?? IntakeManifest.claim(root, asset, items);
    await _adoptGallery(manifest);
    pump();
  }

  Future<void> _recoverGallery(String owner) async {
    final root = _capturesRoot;
    if (root == null || !_owns(owner)) return;
    for (final manifest in IntakeManifest.recover(root, owner)) {
      if (!_owns(owner)) return;
      try {
        await _adoptGallery(manifest);
      } on Object {
        // Keep the marker for a later startup. A bad folder must not strand
        // unrelated captures or cause a fallback to the legacy uploader.
        continue;
      }
    }
  }

  Future<void> _adoptGallery(IntakeManifest manifest) async {
    final asset = manifest.asset;
    if (!_owns(asset.ownerId)) return;
    final row = await _store.update('assets', asset.id, (current) {
      if (!_owns(asset.ownerId)) throw const _Stopped();
      if (current != null &&
          (current['ownerId'] != asset.ownerId ||
              current['galleryUpload'] != true ||
              current['panoramaPath'] != asset.panoramaPath)) {
        throw StateError('Gallery identity changed');
      }
      return current ?? asset.toJson();
    });
    if (!_owns(asset.ownerId)) return;
    final id = 'intake-${asset.id}';
    await _store.update(UploadQueue._collection, id, (old) {
      if (!_owns(asset.ownerId)) throw const _Stopped();
      if (old != null &&
          (old['ownerId'] != asset.ownerId ||
              old['assetId'] != asset.id ||
              old['flowId'] != manifest.flow ||
              old['kind'] != 'intake')) {
        throw StateError('Gallery operation changed');
      }
      return old ??
          {
            'id': id,
            'ownerId': asset.ownerId,
            'kind': 'intake',
            'assetId': asset.id,
            'step': 'createTour',
            'flowId': manifest.flow,
            'title': row['name'],
            'assemblyKey': manifest.assembly,
            'revision': 0,
            'items': manifest.items,
          };
    });
    manifest.finish();
  }

  Future<void> _retryGallery(WireObject saved) async {
    final id = saved.identifier('id');
    if (!_retrying.add(id)) return;
    try {
      final job = _copyJob(saved);
      final cancelling = job['cancelRequested'] == true;
      if (job['step'] != 'failed' ||
          (cancelling
              ? job['errorCode'] == 'CANCELLED'
              : const {
                  'NO_READY_SCENES',
                  'SCENE_IMAGE_REPLACED',
                  'VISIBILITY_CHANGED',
                  'FILE_CHANGED',
                }.contains(job['errorCode']))) {
        return;
      }
      await _active(job);
      job
        // Retry the failed abort only. Never return to uploading after cancellation.
        ..['step'] = cancelling ? 'inCancel' : resumeStep(job)
        ..['attempts'] = 0
        ..remove('authHolds')
        ..remove('nextPollAt')
        ..remove('nextRetryAt')
        ..remove('errorCode');
      job['startedAt'] = DateTime.now().millisecondsSinceEpoch;
      await _checkpoint(job);
      await _saveIfAlive(
        job['assetId'],
        (a) => a.copyWith(status: AssetStatus.uploading),
      );
    } on _Stopped {
      return;
    } finally {
      _retrying.remove(id);
    }
  }

  /// Invalidate the in-flight revision before any more sharing or assembly.
  /// A completion whose response may have been lost is reconciled first.
  Future<void> _cancelGallery(String assetId) async {
    final id = 'intake-$assetId';
    final asset = await _getAsset(assetId);
    if (asset == null ||
        !_owns(asset.ownerId) ||
        !asset.galleryUpload ||
        asset.published) {
      return;
    }
    final WireObject cancelled;
    try {
      cancelled = await _store.update(UploadQueue._collection, id, (row) {
        if (row == null ||
            row['assetId'] != asset.id ||
            row['kind'] != 'intake' ||
            row['ownerId'] != asset.ownerId ||
            !_jobOwner(row) ||
            row['step'] == 'done' ||
            row['cancelRequested'] == true) {
          throw const _Stopped();
        }
        return _copyJob(row)
          ..['revision'] = row.field<int>('revision') + 1
          ..['cancelRequested'] = true
          ..['step'] = 'inCancel'
          ..['attempts'] = 0
          ..remove('nextPollAt')
          ..remove('nextRetryAt');
      });
    } on _Stopped {
      return;
    }
    _tickets.removeWhere((key, _) => key.$1 == cancelled['flowId']);
    pump();
  }

  Future<_Step> _stopGallery(WireObject job, ScanAsset asset) async {
    for (final item in _galleryItems(job)) {
      if (item['key'] == null ||
          item['uploaded'] == true ||
          item['aborted'] == true) {
        continue;
      }
      final tour = job.identifier('tourId'), key = item.identifier('key');
      final parts = item.optional<String>('uploadId');
      if (parts == null || item['put'] == true) {
        try {
          await _active(job);
          final stored = await _api.completeUpload(
            tour,
            key: key,
            multipartUploadId: parts,
            parts: _parts(item),
          );
          if (stored.key != key ||
              stored.kind != TourUploadKind.panoOriginal ||
              stored.sizeBytes != item['sizeBytes']) {
            throw const _PipelineFailure('UPLOAD_MISMATCH');
          }
          item['uploaded'] = true;
          return await _progressPrivate(job);
        } on ApiException catch (e) {
          if (e.code != 'UPLOAD_NOT_IN_STORAGE' &&
              e.code != 'UPLOAD_NOT_FOUND') {
            rethrow;
          }
        }
      }
      try {
        await _active(job);
        await _api.abortUpload(tour, key: key, multipartUploadId: parts);
      } on ApiException catch (e) {
        if (e.statusCode != 404 && e.code != 'UPLOAD_IN_USE') rethrow;
      }
      item['aborted'] = true;
      return _progressPrivate(job);
    }
    return _failGallery(job, asset, 'CANCELLED');
  }

  Future<_Step> _failGallery(
    WireObject job,
    ScanAsset asset,
    String code,
  ) async {
    await _active(job);
    await _saveIfAlive(asset.id, (a) => a.copyWith(status: AssetStatus.failed));
    job
      ..['errorCode'] = code
      ..['lastStep'] = job['step']
      ..['step'] = 'failed';
    return _progressPrivate(job);
  }

  List<WireObject> _galleryItems(WireObject job) =>
      job.field<List>('items').cast<WireObject>();
}
