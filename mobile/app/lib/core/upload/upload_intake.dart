part of 'upload_queue.dart';

extension _IntakePipeline on UploadQueue {
  Future<_Step> _intakeStep(WireObject job, ScanAsset asset) async {
    if (!asset.galleryUpload ||
        asset.captureLogDir != null ||
        (asset.remoteTourId != null && asset.remoteTourId != job['tourId'])) {
      throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
    }
    final items = _galleryItems(job);
    if (items.isEmpty) throw const _PipelineFailure('NO_READY_SCENES');
    switch (job['step']) {
      case 'createTour':
        await _active(job);
        final tour = await _api.createUploadTour(
          title: job.identifier('title'),
          idempotencyKey: job.identifier('flowId'),
        );
        if (tour.status != TourStatus.draft ||
            tour.visibility != TourVisibility.unlisted ||
            tour.shortCode != null ||
            (tour.sourceMode != null &&
                tour.sourceMode != TourSourceMode.upload)) {
          throw const _PipelineFailure('VISIBILITY_CHANGED');
        }
        job
          ..['tourId'] = tour.id
          ..['step'] = 'inUpload';
      case 'inUpload':
        if (asset.remoteTourId == null) {
          await _active(job);
          await _saveIfAlive(
            asset.id,
            (a) => a.copyWith(remoteTourId: job.identifier('tourId')),
          );
        }
        final pending = items
            .where((i) => i['uploaded'] != true && i['errorCode'] == null)
            .firstOrNull;
        if (pending == null) {
          job['step'] = 'inDerive';
        } else {
          await _uploadOriginal(job, pending);
        }
      case 'inDerive':
        final batch = items
            .where(
              (i) =>
                  i['uploaded'] == true &&
                  i['sceneId'] == null &&
                  i['errorCode'] == null,
            )
            .take(50)
            .toList();
        if (batch.isEmpty) {
          job
            ..['step'] = 'inFollow'
            ..['pollCount'] = 0
            ..['startedAt'] = DateTime.now().millisecondsSinceEpoch;
        } else {
          await _createScenes(job, batch);
        }
      case 'inFollow':
        return _followGallery(job, items);
      case 'inVerify':
        final detail = await _verifiedGallery(job, items);
        final first = items
            .where((item) => item['status'] == 'ready')
            .firstOrNull;
        if (first == null) throw const _PipelineFailure('NO_READY_SCENES');
        await _active(job);
        await _saveIfAlive(
          asset.id,
          (a) => a.copyWith(
            remoteSceneId: first['sceneId'],
            panoramaUrl: first['webUrl'],
          ),
        );
        job
          ..['step'] = detail.tour.status == TourStatus.published
              ? 'publish'
              : 'inAssemble'
          ..['startedAt'] = DateTime.now().millisecondsSinceEpoch
          ..['pollCount'] = 0;
      case 'inAssemble':
        return _assembleGallery(job);
      case 'inAssembleFollow':
        return _followAssembly(job);
      case 'publish':
        return _publishGallery(job, asset, items);
      case 'inCancel':
        return _stopGallery(job, asset);
      default:
        throw const _PipelineFailure('BAD_RESPONSE');
    }
    return _progressPrivate(job);
  }

  Future<void> _uploadOriginal(WireObject job, WireObject item) async {
    final root = _capturesRoot;
    if (root == null) throw const _PipelineFailure('FILE_CHANGED');
    try {
      final file = IntakeManifest.source(root, job, item);
      await _transfer(
        job,
        item,
        file: file,
        kind: TourUploadKind.panoOriginal,
        filename: item.identifier('fileName'),
        contentType: item.identifier('contentType'),
        size: item.field<int>('sizeBytes'),
      );
      if (item['uploaded'] == true) item['status'] = 'uploaded';
    } on FileSystemException {
      _rejectOriginal(item, 'FILE_CHANGED');
    } on ApiException catch (e) {
      if (e.statusCode != 422 ||
          !const {
            'NOT_A_PANORAMA',
            'INSTA360_EXPORT_REQUIRED',
            'UPLOAD_LIMIT_EXCEEDED',
            'UPLOAD_TYPE_NOT_ALLOWED',
          }.contains(e.code)) {
        rethrow;
      }
      _rejectOriginal(item, e.code!);
    }
  }

  void _rejectOriginal(WireObject item, String code) {
    item
      ..['errorCode'] = _jobCode(code)
      ..['status'] = 'rejected';
  }

  Future<void> _createScenes(WireObject job, List<WireObject> batch) async {
    final id = job.identifier('tourId');
    if (job['derivePosted'] == true) {
      // The server may have committed some or all scenes. Its lookup by
      // the original key returns the same scene and job on replay.
      await _active(job);
      final detail = await _api.getTour(id);
      if (detail.tour.id != id) throw const _PipelineFailure('BAD_RESPONSE');
      for (final item in batch) {
        final found = detail.scenes
            .where((s) => s.originalKey == item['key'])
            .toList();
        if (found.length > 1) {
          throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
        }
        if (found.isNotEmpty) item['expectedScene'] = found.single.id;
      }
    } else {
      job['derivePosted'] = true;
      await _checkpoint(job);
    }
    await _active(job);
    final result = await _api.scenesFromUploads(id, [
      for (final item in batch)
        FromUploadItemBody(
          item.identifier('key'),
          filename: item.identifier('fileName'),
          title: item.optional<String>('title'),
        ),
    ]);
    if (result.length != batch.length) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    final indices = <int>{};
    // Validate the complete response before changing the replay batch.
    for (final row in result) {
      final index = row.index;
      if (index < 0 ||
          index >= batch.length ||
          !indices.add(index) ||
          batch[index]['key'] != row.originalKey) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      final expected = batch[index]['expectedScene'];
      if (expected != null && row.scene?.id != expected) {
        throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
      }
      if (row.errorCode != null) continue;
      final scene = row.scene, creation = row.job;
      if (scene == null ||
          creation == null ||
          scene.tourId != id ||
          scene.originalKey != row.originalKey ||
          creation.jobType != AIJobType.panoPreprocess) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      _validateTarget(creation, id, scene.id);
    }
    for (final row in result) {
      final item = batch[row.index];
      if (row.errorCode case final code?) {
        _rejectOriginal(item, code);
      } else {
        item
          ..['sceneId'] = row.scene!.id
          ..['jobId'] = row.job!.id
          ..['status'] = 'processing';
      }
    }
    job['derivePosted'] = false;
  }

  bool _galleryTimedOut(WireObject job) =>
      DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(job.field<int>('startedAt')),
      ) >
      _followLimit;

  Future<_Step> _followGallery(WireObject job, List<WireObject> items) async {
    final start = job.optional<int>('cursor') ?? 0;
    final index = items.indexWhere((i) => i['status'] == 'processing', start);
    if (index < 0) {
      job.remove('cursor');
      if (items.any((i) => i['status'] == 'processing')) {
        return _waitPrivate(job);
      }
      if (!items.any((i) => i['status'] == 'processed')) {
        throw const _PipelineFailure('NO_READY_SCENES');
      }
      job['step'] = 'inVerify';
      return _progressPrivate(job);
    }
    if (_galleryTimedOut(job)) throw const _PipelineFailure('TIMEOUT');
    final item = items[index];
    await _active(job);
    final snapshot = await _api.getAiJob(item.identifier('jobId'));
    final state = snapshot.job;
    _validateTarget(state, job['tourId'], item['sceneId']);
    if (state.id != item['jobId'] ||
        state.jobType != AIJobType.panoPreprocess) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    if (state.isTerminal) {
      final image = snapshot.pipeline;
      if (state.status != AIJobStatus.completed) {
        _rejectOriginal(item, _jobCode(state.errorMessage));
      } else if (image == null ||
          image.sceneId != item['sceneId'] ||
          image.privacyChecked != true ||
          (image.webUrl ?? '').isEmpty) {
        // A complete but unverified image could already be visible on
        // this draft. Never expose it by publishing the other items.
        throw const _PipelineFailure('PRIVACY_UNAVAILABLE');
      } else {
        item
          ..['status'] = 'processed'
          ..['webUrl'] = image.webUrl;
      }
    }
    job['cursor'] = index + 1;
    return _progressPrivate(job);
  }

  Future<TourDetailDto> _verifiedGallery(
    WireObject job,
    List<WireObject> items,
  ) async {
    final id = job.identifier('tourId');
    await _active(job);
    final detail = await _api.getTour(id);
    if (detail.tour.id != id ||
        detail.tour.visibility != TourVisibility.unlisted ||
        // An owner can unpublish on another device after a lost reply.
        (detail.tour.status == TourStatus.draft &&
            detail.tour.shortCode != null) ||
        !const {
          TourStatus.published,
          TourStatus.draft,
        }.contains(detail.tour.status)) {
      throw const _PipelineFailure('VISIBILITY_CHANGED');
    }
    for (final item in items.where(
      (i) => i['errorCode'] != null && i['sceneId'] != null,
    )) {
      if (detail.scenes.any(
        (s) => s.id == item['sceneId'] && s.imageUrl.isNotEmpty,
      )) {
        throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
      }
    }
    for (final item in items.where(
      (i) => i['status'] == 'processed' || i['status'] == 'ready',
    )) {
      if (!detail.scenes.any(
        (s) =>
            s.tourId == id &&
            s.id == item['sceneId'] &&
            s.isProcessed &&
            s.processingError == null &&
            s.imageUrl.isNotEmpty &&
            s.imageUrl == item['webUrl'] &&
            s.originalKey == item['key'],
      )) {
        throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
      }
      item['status'] = 'ready';
    }
    return detail;
  }

  Future<_Step> _assembleGallery(WireObject job) async {
    if (_galleryTimedOut(job)) throw const _PipelineFailure('TIMEOUT');
    try {
      await _active(job);
      final snapshot = await _api.assembleTour(
        job.identifier('tourId'),
        const AssembleBody(),
        job.identifier('assemblyKey'),
      );
      final state = snapshot.job;
      if (state.tourId != job['tourId'] ||
          state.jobType != AIJobType.generateTour) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      job
        ..['assembleJobId'] = state.id
        ..['step'] = 'inAssembleFollow'
        ..['pollCount'] = 0;
      return await _progressPrivate(job);
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.code == 'SCENES_PROCESSING') {
        return _waitPrivate(job, delay: const Duration(seconds: 30));
      }
      if (e.statusCode == 402 ||
          (e.statusCode == 409 && e.code == 'SCENE_NOT_READY')) {
        return _skipAssembly(job, e.code ?? 'QUOTA_EXCEEDED');
      }
      rethrow;
    }
  }

  Future<_Step> _skipAssembly(WireObject job, String code) {
    job
      ..['assembleErrorCode'] = _jobCode(code)
      ..['step'] = 'publish';
    return _progressPrivate(job);
  }

  Future<_Step> _followAssembly(WireObject job) async {
    if (_galleryTimedOut(job)) throw const _PipelineFailure('TIMEOUT');
    final id = job.identifier('assembleJobId');
    await _active(job);
    final state = (await _api.getAiJob(id)).job;
    if (state.id != id ||
        state.tourId != job['tourId'] ||
        state.jobType != AIJobType.generateTour) {
      throw const _PipelineFailure('BAD_RESPONSE');
    }
    if (!state.isTerminal) return _waitPrivate(job);
    if (state.status != AIJobStatus.completed) {
      return _skipAssembly(
        job,
        _jobCode(state.errorMessage, 'ASSEMBLY_FAILED'),
      );
    }
    job['step'] = 'publish';
    return _progressPrivate(job);
  }

  Future<_Step> _publishGallery(
    WireObject job,
    ScanAsset asset,
    List<WireObject> items,
  ) async {
    final first = items.where((i) => i['status'] == 'ready').firstOrNull;
    if (first == null) throw const _PipelineFailure('NO_READY_SCENES');
    if (await _roomPrivacyPending(asset, null)) return _Step.idle;
    final detail = await _verifiedGallery(job, items);
    var tour = detail.tour;
    if (tour.restricted) throw const _PipelineFailure('TOUR_UNDER_MODERATION');
    if (tour.status != TourStatus.published) {
      if (await _roomPrivacyPending(asset, detail)) return _Step.idle;
      await _active(job);
      tour = await _api.publishTour(job.identifier('tourId'));
    }
    if (tour.restricted ||
        tour.id != job['tourId'] ||
        tour.status != TourStatus.published ||
        tour.visibility != TourVisibility.unlisted ||
        (tour.shortCode ?? '').isEmpty) {
      throw const _PipelineFailure('VISIBILITY_CHANGED');
    }
    await _active(job);
    await _saveIfAlive(
      asset.id,
      (a) => a.copyWith(
        status: AssetStatus.ready,
        published: true,
        shareCode: tour.shortCode,
        remoteTourId: tour.id,
        remoteSceneId: first['sceneId'],
        panoramaUrl: first['webUrl'],
      ),
    );
    job['step'] = 'done';
    return _progressPrivate(job);
  }
}
