part of 'upload_queue.dart';

const _followLimit = Duration(hours: 2);

void _validateTarget(AiJobDto job, String tourId, String sceneId) {
  if (job.tourId != tourId || job.sceneId != sceneId) {
    throw const _PipelineFailure('BAD_RESPONSE');
  }
}

extension _CaptureFollow on UploadQueue {
  /// Verify the actual delivery before minting or reusing a mixed-tour link.
  Future<void> _verifyShare(ScanAsset asset) =>
      forApiOwner(asset.ownerId, () async {
        if (asset.type != AssetType.pano360) {
          if (await releasedWorld(asset) == null) {
            throw StateError('World release unavailable');
          }
          return;
        }
        Future<void> checkOwner() async {
          final current = await _getAsset(asset.id);
          if (!_owns(asset.ownerId) ||
              current == null ||
              current.ownerId != asset.ownerId ||
              current.remoteTourId != asset.remoteTourId ||
              current.remoteSceneId != asset.remoteSceneId ||
              current.panoramaUrl != asset.panoramaUrl ||
              current.shareCode != asset.shareCode ||
              current.deletePending) {
            throw StateError('Tour changed during sharing');
          }
        }

        await checkOwner();
        final jobs = await _store.readAll(UploadQueue._collection);
        final main = jobs
            .where((j) => j['assetId'] == asset.id && isAssetJob(j))
            .singleOrNull;
        final privateMain =
            main != null &&
            (main['privatePano'] == true || main['csKey'] != null);
        final gallery = main?['kind'] == 'intake';
        if (asset.galleryUpload && !gallery) {
          throw StateError('Missing gallery receipt');
        }
        if (main != null && main['step'] != 'done') {
          throw StateError('Tour processing is incomplete');
        }
        if (await _roomPrivacyPending(asset, null)) {
          throw StateError('Room processing is incomplete');
        }
        final TourDetailDto detail;
        if (gallery) {
          if (main!['ownerId'] != asset.ownerId ||
              main['tourId'] != asset.remoteTourId) {
            throw StateError('Gallery owner or tour changed');
          }
          final items = _galleryItems(main);
          if (!items.any(
            (i) =>
                i['status'] == 'ready' &&
                i['sceneId'] == asset.remoteSceneId &&
                i['webUrl'] == asset.panoramaUrl,
          )) {
            throw StateError('Gallery receipt changed');
          }
          try {
            detail = await _verifiedGallery(main, items);
          } on _PipelineFailure {
            throw StateError('Gallery changed');
          } on _Stopped {
            throw StateError('Gallery owner changed');
          }
        } else {
          detail = await _api.getTour(asset.remoteTourId!);
        }
        if (detail.tour.restricted) {
          throw StateError('Tour sharing is unavailable during moderation.');
        }
        if (detail.tour.id != asset.remoteTourId ||
            (asset.shareCode != null &&
                !const {
                  TourVisibility.public,
                  TourVisibility.unlisted,
                }.contains(detail.tour.visibility)) ||
            (detail.tour.status == TourStatus.draft &&
                detail.tour.shortCode != null) ||
            (asset.shareCode != null &&
                (detail.tour.status != TourStatus.published ||
                    detail.tour.shortCode != asset.shareCode))) {
          throw StateError('Tour visibility changed');
        }
        if (privateMain &&
            (main['ownerId'] != asset.ownerId ||
                main['tourId'] != asset.remoteTourId ||
                main['sceneId'] != asset.remoteSceneId ||
                main['webUrl'] != asset.panoramaUrl ||
                !detail.scenes.any(
                  (s) =>
                      s.tourId == asset.remoteTourId &&
                      s.id == asset.remoteSceneId &&
                      s.isProcessed &&
                      s.processingError == null &&
                      s.originalKey != null &&
                      s.originalKey == main['originalKey'] &&
                      s.imageUrl.isNotEmpty &&
                      s.imageUrl == asset.panoramaUrl,
                ))) {
          throw StateError('Main panorama changed');
        }
        try {
          if (await _roomPrivacyPending(asset, detail)) {
            throw StateError('Room processing is incomplete');
          }
        } on _PipelineFailure {
          throw StateError('Room panorama changed');
        }
        await checkOwner();
      });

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
    if (job['privatePano'] == true &&
        state.jobType != AIJobType.panoPreprocess) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    final retry = job.remove('retryFollow') == true;
    if (!state.isTerminal) return _waitPrivate(job);
    final result = snapshot.pipeline;
    if (state.status != AIJobStatus.completed ||
        (!image && result?.passed == false)) {
      if (job['privatePano'] == true && state.status == AIJobStatus.failed) {
        job['processorFailed'] = true;
      }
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
      if (result.privacyChecked == false ||
          (job['privatePano'] == true && result.privacyChecked != true)) {
        if (job['privatePano'] == true) job['processorFailed'] = true;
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
    if (rooms == null || rooms.isEmpty) return false;
    final jobs = await _store.readAll(UploadQueue._collection);
    for (final room in rooms) {
      final guided = isGuidedPreviewPath(room.panoramaPath);
      if (!guided &&
          !jobs.any(
            (j) =>
                j['assetId'] == asset.id &&
                j['roomId'] == room.id &&
                (j['privatePano'] == true || j['step'] != 'done'),
          )) {
        continue;
      }
      final proof = jobs
          .where(
            (j) =>
                j['id'] == 'room-${room.id}' &&
                j['roomId'] == room.id &&
                j['ownerId'] == asset.ownerId &&
                j['assetId'] == asset.id &&
                j['tourId'] == asset.remoteTourId &&
                (guided ? j['csKey'] != null : j['privatePano'] == true) &&
                j['originalKey'] is String &&
                (j['originalKey'] as String).isNotEmpty &&
                room.assetId == asset.id &&
                room.remoteSceneId != null &&
                room.remoteSceneId != asset.remoteSceneId &&
                room.panoramaUrl != null &&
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
                detail.tour.id == asset.remoteTourId &&
                s.tourId == detail.tour.id &&
                s.id != detail.mainSceneId &&
                s.isProcessed &&
                s.processingError == null &&
                s.imageUrl.isNotEmpty &&
                s.imageUrl == room.panoramaUrl &&
                proof['originalKey'] == s.originalKey,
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
        (job['roomId'] != null &&
            (scene.id == asset.remoteSceneId ||
                scene.id == detail.mainSceneId)) ||
        (job['roomId'] == null &&
            job['shareDraft'] == true &&
            detail.mainSceneId != scene.id) ||
        !scene.isProcessed ||
        scene.processingError != null ||
        scene.imageUrl.isEmpty ||
        scene.imageUrl != job['webUrl'] ||
        job['originalKey'] is! String ||
        (job['originalKey'] as String).trim().isEmpty ||
        scene.originalKey != job['originalKey']) {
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
      if (tour.restricted) {
        throw const _PipelineFailure('TOUR_UNDER_MODERATION');
      }
      if (job['shareDraft'] == true && tour.status != TourStatus.published) {
        if (tour.status != TourStatus.draft || tour.shortCode != null) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        if (await _roomPrivacyPending(asset, detail)) {
          // Added rooms require a main scene. Release that dependency after
          // verifying the image, keeping publication on hold until all pass.
          if (asset.remoteSceneId == scene.id) return _Step.idle;
          if (job['privatePano'] == true) {
            job
              ..['afterPrivacy'] = job['step']
              ..['step'] = 'awaitingPrivacyProcessing';
          }
          await _active(job);
          await _saveIfAlive(
            asset.id,
            (a) => a.copyWith(
              remoteSceneId: scene.id,
              panoramaUrl: scene.imageUrl,
            ),
          );
          if (job['privatePano'] == true) await _checkpoint(job);
          return _Step.progressed;
        }
        if (tour.visibility == TourVisibility.public) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        await _active(job);
        if (job['step'] == 'csVerify' && job['privatePano'] != true) {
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
        if (tour.restricted ||
            tour.id != id ||
            tour.status != TourStatus.published ||
            tour.visibility != TourVisibility.unlisted) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
      }
      await _active(job);
      if (job['privatePano'] == true &&
          tour.status == TourStatus.published &&
          spatialAiEnabled) {
        await _enqueueSpatialJob(asset);
        job['spatialEnqueued'] = true;
      }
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
