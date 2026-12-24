part of 'upload_queue.dart';

extension _Pipelines on UploadQueue {
  Future<_Step> _saveProgress(Map<String, dynamic> job) async {
    job['attempts'] = 0;
    job.remove('nextRetryAt');
    job.remove('authHolds');
    await _store.upsert(UploadQueue._collection, job);
    return _Step.progressed;
  }

  Future<_Step> _pollLater(Map<String, dynamic> job, Duration delay) async {
    job['lastError'] = null;
    await _saveProgress(job);
    Timer(delay, pump);
    return _Step.errored;
  }

  /// True while the asset's own job has not finished: its main scene may not
  /// exist yet.
  Future<bool> _mainSceneInFlight(String assetId) async {
    final jobs = await _store.readAll(UploadQueue._collection);
    return jobs.any(
      (j) => j['assetId'] == assetId && isAssetJob(j) && j['step'] != 'done',
    );
  }

  /// Upgrade every legacy step, including a persisted signature or frame
  /// upload. Keep identities, never credentials or public source URLs.
  Future<_Step> _startPanorama(WireObject old, ScanAsset asset) async {
    Room? room;
    if (old['kind'] == 'room') {
      if (_saveRoom == null || _getRooms == null) return _Step.idle;
      room = (await _getRooms(asset.id))
          .where((r) => r.id == old['roomId'] && r.assetId == asset.id)
          .firstOrNull;
      if (room == null || isIntakePath(room.panoramaPath ?? '')) {
        return _Step.idle;
      }
      if (isGuidedPreviewPath(room.panoramaPath)) {
        await _holdPreview(asset, old, room: room);
        return _Step.idle;
      }
      if (asset.remoteTourId == null ||
          (asset.remoteSceneId == null && await _mainSceneInFlight(asset.id))) {
        return _Step.idle;
      }
    }
    final tour = old['tourId'] ?? asset.remoteTourId;
    final scene =
        old['sceneId'] ??
        (room == null ? asset.remoteSceneId : room.remoteSceneId);
    final hold =
        room == null &&
        asset.remoteSceneId != null &&
        scene != null &&
        await _roomPrivacyPending(asset, null);
    if (!_owns(asset.ownerId)) return _Step.idle;
    try {
      await _store.update(UploadQueue._collection, old.identifier('id'), (
        current,
      ) {
        if (!_matches(current, old) || current?['step'] != old['step']) {
          throw const _Stopped();
        }
        return {
          'id': old['id'],
          'kind': room == null ? 'asset' : 'room',
          'ownerId': asset.ownerId,
          'assetId': asset.id,
          'roomId': ?room?.id,
          'flowId': const Uuid().v4(),
          'privatePano': true,
          'revision': 0,
          'tourId': tour,
          'sceneId': scene,
          'attempts': 0,
          'title': room?.name ?? asset.name,
          'propertyId': asset.propertyId,
          'shareDraft':
              room == null && !asset.published && asset.shareCode == null,
          'step': hold
              ? 'awaitingPrivacyProcessing'
              : scene != null
              ? 'pRecover'
              : tour == null
              ? 'createTour'
              : 'pUpload',
          if (hold) 'afterPrivacy': 'pRecover',
          if (old['sceneRequested'] == true && scene == null)
            'uncertainCreate': true,
          'originalKey': ?old['originalKey'],
        };
      });
    } on _Stopped {
      return _Step.idle;
    }
    return _Step.progressed;
  }

  Future<_Step> _panoramaStep(WireObject job, ScanAsset asset) async {
    final room = await _room(job);
    final path = room == null ? asset.panoramaPath : room.panoramaPath;
    final scene = room == null ? asset.remoteSceneId : room.remoteSceneId;
    if ((asset.remoteTourId != null && asset.remoteTourId != job['tourId']) ||
        (scene != null && scene != job['sceneId']) ||
        (room == null && (asset.isGuidedCapture || asset.galleryUpload)) ||
        isGuidedPreviewPath(path) ||
        isIntakePath(path ?? '') ||
        job['uncertainCreate'] == true) {
      throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
    }
    if (room == null && asset.remoteTourId == null && job['tourId'] != null) {
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(remoteTourId: job.identifier('tourId')),
      );
      return _Step.progressed;
    }
    switch (job['step']) {
      case 'createTour':
        final tour = await _api.createTour(
          title: job.identifier('title'),
          propertyId: job.optional<int>('propertyId'),
          idempotencyKey: 'tour-${asset.id}',
        );
        if (tour.status != TourStatus.draft ||
            tour.visibility != TourVisibility.unlisted ||
            tour.shortCode != null) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        job
          ..['tourId'] = tour.id
          ..['step'] = 'pUpload';
      case 'pUpload':
        if (path == null || !File(path).existsSync()) {
          throw const _PipelineFailure('FILE_CHANGED');
        }
        final file = File(path);
        job['source'] ??= <String, dynamic>{
          'fileName': 'panorama.jpg',
          'sizeBytes': file.lengthSync(),
          'title': job['title'],
        };
        final item = job.field<WireObject>('source');
        await _transfer(
          job,
          item,
          file: file,
          kind: TourUploadKind.panoOriginal,
          filename: item.identifier('fileName'),
          contentType: 'image/jpeg',
          size: item.field<int>('sizeBytes'),
        );
        if (item['uploaded'] == true) job['step'] = 'pCreate';
      case 'pCreate':
        final item = job.field<WireObject>('source')..remove('errorCode');
        await _createScenes(job, [item]);
        if (item['errorCode'] case final String error) {
          throw _PipelineFailure(error);
        }
        job
          ..['sceneId'] = item.identifier('sceneId')
          ..['originalKey'] = item.identifier('key')
          ..['csNextJobId'] = item.identifier('jobId')
          ..['csStartedAt'] = DateTime.now().millisecondsSinceEpoch
          ..['step'] = 'csFollow';
      case 'awaitingPrivacyProcessing':
        if (await _roomPrivacyPending(asset, null)) return _Step.idle;
        job['step'] = job.identifier('afterPrivacy');
      case 'pRecover' || 'pRetry':
        final id = job.identifier('tourId');
        final detail = await _api.getTour(id);
        final target = detail.scenes
            .where((s) => s.id == job['sceneId'])
            .singleOrNull;
        if (detail.tour.id != id ||
            target == null ||
            target.tourId != id ||
            (target.originalKey ?? '').isEmpty ||
            (room == null &&
                detail.mainSceneId != null &&
                detail.mainSceneId != target.id) ||
            (job['originalKey'] != null &&
                target.originalKey != job['originalKey']) ||
            (room != null &&
                (target.id == asset.remoteSceneId ||
                    target.id == detail.mainSceneId))) {
          throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
        }
        await _active(job);
        final next = (await _api.preprocessScene(target.id)).job;
        _validateTarget(next, id, target.id);
        // The empty options body requests blur. A plain derive cannot
        // prove privacy, even if the server already has an active job.
        if (next.jobType != AIJobType.panoPreprocess) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
        job
          ..['originalKey'] = target.originalKey
          ..['csNextJobId'] = next.id
          ..['csStartedAt'] = DateTime.now().millisecondsSinceEpoch
          ..['step'] = 'csFollow'
          ..['pollCount'] = 0;
      case 'csFollow':
        return _followCapture(job);
      case 'csVerify' || 'csPublish':
        return _finishCapture(job, asset);
      default:
        throw const _PipelineFailure('BAD_RESPONSE');
    }
    return _progressPrivate(job);
  }

  Future<_Step> _failPanorama(
    WireObject job,
    ScanAsset asset,
    String reason,
  ) async {
    final message = reason == 'SESSION_EXPIRED'
        ? 'Session expired — please sign in again'
        : reason == 'FILE_CHANGED'
        ? 'The panorama file is missing or changed. Please re-capture.'
        : 'Panorama processing failed ($reason).';
    if (job['roomId'] != null) {
      await _updateRoom(
        job,
        (r) => r.copyWith(status: 'failed', lastError: message),
      );
    } else {
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(status: AssetStatus.failed),
      );
    }
    job
      ..['lastError'] = message
      ..['lastStep'] = job['step']
      ..['step'] = 'failed'
      ..remove('nextRetryAt');
    await _checkpoint(job);
    return _Step.progressed;
  }
}
