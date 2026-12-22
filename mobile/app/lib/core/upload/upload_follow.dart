part of 'upload_queue.dart';

const _followLimit = Duration(hours: 2);

void _validateTarget(AiJobDto job, String tourId, String sceneId) {
  if (job.tourId != tourId || job.sceneId != sceneId) {
    throw const _PipelineFailure('BAD_RESPONSE');
  }
}

extension _CaptureFollow on UploadQueue {
  Future<void> _checkReplacement(WireObject job) async {
    await _active(job);
    final tour = await _api.getTour(job.identifier('tourId'));
    final target = tour.scenes.where((s) => s.id == job['sceneId']).firstOrNull;
    if (target == null ||
        target.tourId != job['tourId'] ||
        tour.tour.id != job['tourId'] ||
        target.imageUrl != (job['expectedImage'] ?? '')) {
      throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
    }
  }

  Future<_Step> _followCapture(WireObject job) async {
    final started = DateTime.fromMillisecondsSinceEpoch(
      job.field<int>('csStartedAt'),
    );
    if (DateTime.now().difference(started) > _followLimit) {
      throw const _PipelineFailure('TIMEOUT');
    }
    final next = job.optional<String>('csNextJobId');
    final id = next ?? job.identifier('csJobId');
    await _active(job);
    final snapshot = await _api.getAiJob(id);
    final state = snapshot.job;
    _validateTarget(state, job['tourId'], job['sceneId']);
    final image = next != null;
    if (state.id != id ||
        (image
            ? !const {
                AIJobType.panoPreprocess,
                AIJobType.panoDerive,
              }.contains(state.jobType)
            : state.jobType != AIJobType.panoStitchV3)) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    final retry = job.remove('retryFollow') == true;
    if (!state.isTerminal) return _waitPrivate(job);
    final result = snapshot.pipeline;
    if (state.status != AIJobStatus.completed ||
        (!image && result?.passed == false)) {
      final code = _jobCode(
        state.errorMessage,
        result?.passed == false ? 'STITCH_QUALITY_FAILED' : 'PROCESSING_FAILED',
      );
      if (!retry ||
          code == 'SCENE_IMAGE_REPLACED' ||
          state.status == AIJobStatus.cancelled) {
        throw _PipelineFailure(code);
      }
      await _checkReplacement(job);
      if (image) {
        // Stitch already succeeded. The zero-cost retry reads its private
        // original and never opens another paid capture session.
        job['step'] = 'csRetryImage';
      } else {
        job
          ..['step'] = 'csCreate'
          ..['csKey'] = const Uuid().v4()
          ..['csAttempt'] = job.field<int>('csAttempt') + 1
          ..['csReuseKeys'] = true
          ..remove('csSessionId')
          ..remove('csJobId')
          ..remove('csNextJobId')
          ..remove('csStartedAt');
        for (final item in job.field<List>('csFrames')) {
          (item as WireObject).remove('registered');
        }
      }
      return _progressPrivate(job);
    }
    if (result == null || result.sceneId != job['sceneId']) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    if (!image) {
      if (result.passed != true ||
          (result.nextJobId ?? '').isEmpty ||
          !const {
            AIJobType.panoPreprocess,
            AIJobType.panoDerive,
          }.contains(result.nextJobType)) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      job
        ..['csNextJobId'] = result.nextJobId
        ..['originalKey'] = result.originalKey
        ..['pollCount'] = 0;
    } else {
      if (result.privacyChecked == false) {
        throw const _PipelineFailure('PRIVACY_UNAVAILABLE');
      }
      if ((result.webUrl ?? '').isEmpty) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      job
        ..['webUrl'] = result.webUrl
        ..['step'] = 'csVerify';
    }
    return _progressPrivate(job);
  }

  /// A prior release could create an unprocessed scene. Neither a saved
  /// room ID nor the local preview alone is a receipt for this web image.
  Future<bool> _roomPrivacyPending(
    ScanAsset asset,
    TourDetailDto? detail,
  ) async {
    final rooms = await _getRooms?.call(asset.id);
    if (rooms == null || !containsGuidedRoom(rooms)) return false;
    final jobs = await _store.readAll(UploadQueue._collection);
    for (final room in rooms.where(
      (r) => isGuidedPreviewPath(r.panoramaPath),
    )) {
      final proof = jobs
          .where(
            (j) =>
                j['id'] == 'room-${room.id}' &&
                j['roomId'] == room.id &&
                j['ownerId'] == asset.ownerId &&
                j['assetId'] == asset.id &&
                j['tourId'] == asset.remoteTourId &&
                j['csKey'] != null &&
                j['step'] == 'done' &&
                j['sceneId'] == room.remoteSceneId &&
                j['webUrl'] == room.panoramaUrl,
          )
          .firstOrNull;
      if (proof == null) return true;
      if (detail != null &&
          !detail.scenes.any(
            (s) =>
                s.id == room.remoteSceneId &&
                s.tourId == detail.tour.id &&
                s.isProcessed &&
                s.processingError == null &&
                s.imageUrl.isNotEmpty &&
                s.imageUrl == room.panoramaUrl &&
                (proof['originalKey'] == null ||
                    proof['originalKey'] == s.originalKey),
          )) {
        throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
      }
    }
    return false;
  }

  Future<_Step> _finishCapture(WireObject job, ScanAsset asset) async {
    final id = job.identifier('tourId');
    if (job['roomId'] == null &&
        job['shareDraft'] == true &&
        asset.remoteSceneId == job['sceneId'] &&
        await _roomPrivacyPending(asset, null)) {
      return _Step.idle;
    }
    await _active(job);
    final detail = await _api.getTour(id);
    final scene = detail.scenes
        .where((s) => s.id == job['sceneId'])
        .firstOrNull;
    if (detail.tour.id != id ||
        scene == null ||
        scene.tourId != id ||
        !scene.isProcessed ||
        scene.processingError != null ||
        scene.imageUrl.isEmpty ||
        scene.imageUrl != job['webUrl'] ||
        (job['originalKey'] != null &&
            scene.originalKey != job['originalKey'])) {
      throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
    }
    await _active(job);
    if (job['roomId'] != null) {
      await _updateRoom(
        job,
        (r) => r.copyWith(
          remoteSceneId: scene.id,
          panoramaUrl: scene.imageUrl,
          status: 'ready',
          lastError: null,
        ),
      );
    } else {
      var tour = detail.tour;
      if (job['shareDraft'] == true && tour.status != TourStatus.published) {
        if (tour.status != TourStatus.draft || tour.shortCode != null) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        if (await _roomPrivacyPending(asset, detail)) {
          // Added rooms require a main scene. Release that dependency after
          // verifying the image, keeping publication on hold until all pass.
          if (asset.remoteSceneId == scene.id) return _Step.idle;
          await _active(job);
          await _saveIfAlive(
            asset.id,
            (a) => a.copyWith(
              remoteSceneId: scene.id,
              panoramaUrl: scene.imageUrl,
            ),
          );
          return _Step.progressed;
        }
        if (tour.visibility == TourVisibility.public) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        await _active(job);
        if (job['step'] == 'csVerify') {
          final updated = await _api.setUnlisted(id);
          if (updated.id != id ||
              updated.visibility != TourVisibility.unlisted) {
            throw const _PipelineFailure('VISIBILITY_CHANGED');
          }
          job['step'] = 'csPublish';
          return _progressPrivate(job);
        }
        if (tour.visibility != TourVisibility.unlisted) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        tour = await _api.publishTour(id);
        if (tour.id != id ||
            tour.status != TourStatus.published ||
            tour.visibility != TourVisibility.unlisted) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
      }
      await _active(job);
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(
          status: AssetStatus.ready,
          remoteTourId: id,
          remoteSceneId: scene.id,
          panoramaUrl: scene.imageUrl,
          cloudStitchPending: false,
          cloudStitchFailed: false,
          published: tour.status == TourStatus.published,
          shareCode: tour.shortCode,
        ),
      );
    }
    job
      ..['step'] = 'done'
      ..remove('csErrorCode');
    return _progressPrivate(job);
  }
}
