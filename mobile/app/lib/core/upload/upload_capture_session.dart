part of 'upload_queue.dart';

extension _CaptureSession on UploadQueue {
  Future<void> _enqueueCapture(
    ScanAsset asset,
    WireObject? existing, {
    Room? room,
  }) async {
    // A duplicate save must never authorize another paid attempt.
    if (existing?['csKey'] != null) return;
    // An upgrade cannot establish consent for an older, held preview.
    if (_captureUploadLoader == null || existing != null) {
      return _holdPreview(asset, existing, room: room);
    }
    if (!_owns(asset.ownerId)) return;
    final id = room == null ? asset.id : 'room-${room.id}';
    final key = const Uuid().v4();
    final row = await _store.update(
      UploadQueue._collection,
      id,
      (old) =>
          old ??
          {
            'id': id,
            'ownerId': asset.ownerId,
            'assetId': asset.id,
            'kind': room == null ? 'asset' : 'room',
            'roomId': ?room?.id,
            'step': 'csCreate',
            'csAttempt': 1,
            'csKey': key,
            'flowId': key,
            'revision': 0,
            'title': room?.name ?? asset.name,
            'tourId': asset.remoteTourId,
            'propertyId': asset.propertyId,
            'sceneId': room == null ? asset.remoteSceneId : room.remoteSceneId,
            'expectedImage': room == null
                ? asset.panoramaUrl
                : room.panoramaUrl,
          },
    );
    if (row['csKey'] != key || !_jobOwner(row)) return;
    if (room == null) {
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(
          status: AssetStatus.ready,
          cloudStitchPending: true,
          cloudStitchFailed: false,
        ),
      );
    }
    pump();
  }

  Future<void> _retryCapture(
    String assetId, {
    String? roomId,
    bool paidConsent = false,
  }) async {
    final id = roomId == null ? assetId : 'room-$roomId';
    if (!_retrying.add(id)) return;
    try {
      final saved = (await _store.readAll(UploadQueue._collection))
          .where((j) => j['id'] == id)
          .firstOrNull;
      if (saved == null ||
          saved['assetId'] != assetId ||
          saved['roomId'] != roomId ||
          (roomId != null &&
              !paidConsent &&
              saved['lastStep'] == 'csFollow' &&
              saved['csNextJobId'] == null) ||
          saved['csKey'] == null ||
          saved['step'] != 'failed' ||
          !_jobOwner(saved)) {
        return;
      }
      final job = _copyJob(saved);
      await _active(job);
      job
        ..['step'] = resumeStep(job)
        ..['attempts'] = 0
        ..['retryFollow'] = job['lastStep'] == 'csFollow'
        ..remove('nextRetryAt')
        ..remove('nextPollAt')
        ..remove('authHolds')
        ..remove('csStartedAt')
        ..remove('csErrorCode')
        ..remove('lastError');
      if (job['step'] == 'csFollow') {
        job['csStartedAt'] = DateTime.now().millisecondsSinceEpoch;
      }
      await _checkpoint(job);
      if (roomId != null) {
        await _updateRoom(
          job,
          (r) => r.copyWith(status: 'uploading', lastError: null),
        );
      } else {
        await _saveIfAlive(
          assetId,
          (a) => a.copyWith(
            status: AssetStatus.ready,
            cloudStitchPending: true,
            cloudStitchFailed: false,
          ),
        );
      }
      pump();
    } on _Stopped {
      return;
    } finally {
      _retrying.remove(id);
    }
  }

  Future<Room?> _room(WireObject job) async {
    if (job['roomId'] == null) return null;
    final rooms = await _getRooms?.call(job['assetId']);
    final room = rooms
        ?.where((r) => r.id == job['roomId'] && r.assetId == job['assetId'])
        .firstOrNull;
    if (room == null) throw const _Stopped();
    return room;
  }

  Future<void> _updateRoom(WireObject job, Room Function(Room) change) async {
    final room = (await _room(job))!;
    if (!_jobOwner(job)) throw const _Stopped();
    final merge = _saveRoomMerged;
    if (merge == null) {
      await _saveRoom?.call(change(room));
    } else {
      await merge(room, change);
    }
  }

  Future<CaptureUploadPlan> _plan(WireObject job, ScanAsset asset, Room? room) {
    final path = room == null
        ? asset.captureLogDir
        : (isGuidedPreviewPath(room.panoramaPath)
              ? File(room.panoramaPath!).parent.parent.path
              : null);
    final loader = _captureUploadLoader;
    if (path == null || loader == null) throw const CaptureUploadUnreadable();
    return loader(
      path,
      title: job.identifier('title'),
      newTour: job['tourId'] == null,
      ownerId: asset.ownerId,
      sessionId: room?.id ?? asset.id,
      parentId: room == null ? null : asset.id,
      expectedTargetCount: room == null ? asset.capturePlanTargetCount : null,
    );
  }

  Future<_Step> _captureStep(WireObject job, ScanAsset asset) async {
    final room = await _room(job);
    if (room != null &&
        (asset.remoteTourId == null ||
            (asset.remoteSceneId == null &&
                await _mainSceneInFlight(asset.id)))) {
      return _Step.idle;
    }
    if (room != null) job['tourId'] ??= asset.remoteTourId;
    if (asset.remoteTourId != null && job['tourId'] != asset.remoteTourId) {
      throw const _PipelineFailure('SCENE_IMAGE_REPLACED');
    }
    switch (job['step']) {
      case 'csCreate':
        final plan = await _plan(job, asset, room);
        if (room == null &&
            ((asset.captureSkippedCount ?? 0) != 0 ||
                (asset.capturePlanTargetCount != null &&
                    asset.capturePlanTargetCount != plan.frames.length))) {
          throw const CaptureUploadUnreadable();
        }
        final tourId = job.optional<String>('tourId');
        if (job['sceneId'] != null) await _checkReplacement(job);
        await _active(job);
        final session = await _api.createCaptureSession(
          plan.create(
            tourId: tourId,
            propertyId: job.optional<int>('propertyId'),
          ),
          job.identifier('csKey'),
        );
        if (session.tourId == null ||
            (tourId != null && session.tourId != tourId) ||
            session.createdTour != (tourId == null)) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
        job
          ..['csSessionId'] = session.id
          ..['tourId'] = session.tourId
          ..['roomKey'] = plan.frames.first.roomId;
        job['shareDraft'] ??=
            session.createdTour && plan.shareByLink && room == null;
        job['csFrames'] ??= [
          for (final frame in plan.frames)
            {'index': frame.frameIndex, 'sizeBytes': await frame.file.length()},
        ];
        job['step'] = 'csFrames';
      case 'csFrames':
        if (room == null &&
            (asset.remoteTourId == null || !asset.cloudStitchPending)) {
          await _saveIfAlive(
            asset.id,
            (a) => a.copyWith(
              remoteTourId: job['tourId'],
              status: AssetStatus.ready,
              cloudStitchPending: true,
              cloudStitchFailed: false,
            ),
          );
        }
        final plan = await _plan(job, asset, room);
        final items = job.field<List>('csFrames');
        if (items.length != plan.frames.length) {
          throw const CaptureUploadUnreadable();
        }
        final index = items.indexWhere((e) => e['registered'] != true);
        if (index < 0) {
          job['step'] = 'csComplete';
        } else {
          final item = items[index] as WireObject;
          final frame = plan.frames[index];
          if (frame.frameIndex != item['index'] ||
              await frame.file.length() != item['sizeBytes']) {
            throw const CaptureUploadUnreadable();
          }
          if (item['uploaded'] == true) {
            await _register(job, item, frame);
          } else {
            await _transfer(
              job,
              item,
              file: frame.file,
              kind: TourUploadKind.captureFrame,
              filename: frame.file.uri.pathSegments.last,
              contentType: 'image/jpeg',
              size: item['sizeBytes'],
            );
          }
        }
      case 'csComplete':
        final replace = job.optional<String>('sceneId');
        if (replace != null) await _checkReplacement(job);
        await _active(job);
        final session = await _api.completeCaptureSession(
          job.identifier('csSessionId'),
          replace: [
            if (replace != null)
              CaptureReplace(job.identifier('roomKey'), 'w0', replace),
          ],
        );
        final group = session.processing?.items
            .where((g) => g.roomId == job['roomKey'] && g.waypointId == 'w0')
            .firstOrNull;
        if (group == null ||
            session.id != job['csSessionId'] ||
            session.tourId != job['tourId'] ||
            group.frameCount != job.field<List>('csFrames').length ||
            group.replaced != (replace != null) ||
            (replace != null && group.sceneId != replace)) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
        job
          ..['sceneId'] = group.sceneId
          ..['csJobId'] = group.jobId
          ..['csStartedAt'] = DateTime.now().millisecondsSinceEpoch
          ..['step'] = 'csFollow'
          ..['pollCount'] = 0;
      case 'csFollow':
        return _followCapture(job);
      case 'csRetryImage':
        await _active(job);
        final next = await _api.preprocessScene(job.identifier('sceneId'));
        _validateTarget(next.job, job['tourId'], job['sceneId']);
        job
          ..['csNextJobId'] = next.job.id
          ..['csStartedAt'] = DateTime.now().millisecondsSinceEpoch
          ..['pollCount'] = 0
          ..['step'] = 'csFollow';
      case 'csVerify' || 'csPublish':
        return _finishCapture(job, asset);
      default:
        throw const _PipelineFailure('BAD_RESPONSE');
    }
    return _progressPrivate(job);
  }

  Future<void> _register(
    WireObject job,
    WireObject item,
    CaptureFrameUpload frame,
  ) async {
    final id = job.identifier('csSessionId'), key = item.identifier('key');
    CaptureFrameDto? registered;
    if (item['registering'] == true) {
      await _active(job);
      final remote = await _api.getCaptureSession(id);
      if (remote.id != id || remote.tourId != job['tourId']) {
        throw const _PipelineFailure('BAD_RESPONSE');
      }
      registered = remote.frames
          .where(
            (f) =>
                f.roomId == frame.roomId &&
                f.waypointId == frame.waypointId &&
                f.frameIndex == frame.frameIndex,
          )
          .firstOrNull;
    } else {
      item['registering'] = true;
      await _checkpoint(job);
    }
    await _active(job);
    registered ??= await _api.addCaptureFrame(id, frame.register(key));
    if (registered.sessionId != id ||
        registered.roomId != frame.roomId ||
        registered.frameIndex != frame.frameIndex ||
        registered.waypointId != frame.waypointId ||
        registered.r2Key != key) {
      throw const _PipelineFailure('FRAME_MISMATCH');
    }
    item
      ..['registered'] = true
      ..remove('registering');
  }

  Future<_Step> _failCapture(
    WireObject job,
    ScanAsset asset,
    String code,
  ) async {
    if (job['roomId'] == null) {
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(
          status: AssetStatus.ready,
          cloudStitchPending: false,
          cloudStitchFailed: true,
        ),
      );
    } else {
      await _updateRoom(
        job,
        (r) => r.copyWith(status: 'failed', lastError: null),
      );
    }
    job
      ..['csErrorCode'] = code
      ..['lastStep'] = job['step']
      ..['step'] = 'failed';
    return _progressPrivate(job);
  }
}
