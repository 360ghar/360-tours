part of 'upload_queue.dart';

/// A world has its own unpublished draft. No automatic publish or re-bill.
extension WorldUploads on UploadQueue {
  File _inputFile(String id, WorldSource type) {
    final root = _capturesRoot;
    if (root == null || !RegExp(r'^[0-9a-f-]{36}$').hasMatch(id)) {
      throw const FormatException('No safe input folder');
    }
    final file = File('${root.parent.path}/world-inputs/$id.${type.name}');
    if (!isSafeCapturePath(file.path, root.parent)) {
      throw const FormatException('Unsafe input');
    }
    return file;
  }

  /// Re-read the original job and current owner projection. Never persist a
  /// release flag or private delivery URL after a browser editing session.
  Future<TourDto?> releasedWorld(ScanAsset asset) =>
      forApiOwner(asset.ownerId, () async {
        final tour = asset.remoteTourId;
        if (tour == null ||
            !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(tour) ||
            asset.type == AssetType.pano360 ||
            asset.status != AssetStatus.ready ||
            !_owns(asset.ownerId) ||
            asset.deletePending) {
          return null;
        }
        final job = (await _store.readAll(UploadQueue._collection))
            .where((j) => j['assetId'] == asset.id && isAssetJob(j))
            .singleOrNull;
        if (job == null ||
            job['kind'] != 'world' ||
            job['step'] != 'done' ||
            job['ownerId'] != asset.ownerId ||
            job['id'] != asset.id ||
            job['tourId'] != tour) {
          return null;
        }
        Future<bool> current() async {
          final saved = await _getAsset(asset.id);
          return saved != null &&
              saved.id == asset.id &&
              saved.ownerId == asset.ownerId &&
              saved.remoteTourId == tour &&
              saved.type == asset.type &&
              saved.status == AssetStatus.ready &&
              !saved.deletePending &&
              _jobOwner(job);
        }

        try {
          await _active(job);
          if (!await current()) return null;
          final detail = await _api.worldRelease(
            tour,
            job.identifier('worldId'),
            job.identifier('jobId'),
            job.identifier('worldKind'),
          );
          if (detail == null || await _roomPrivacyPending(asset, detail)) {
            return null;
          }
          await _active(job);
          return await current() ? detail.tour : null;
        } on _Stopped {
          return null;
        } on _PipelineFailure {
          return null;
        }
      });

  Future<String> submitWorld(
    String owner,
    WorldInput input, {
    File? source,
  }) async {
    if (!_owns(owner) || _disposed) throw StateError('Sign in again');
    if (input.insufficientMotion) {
      throw const FormatException('Walk farther and turn while moving');
    }
    final mode = input.mode;
    final id = const Uuid().v4();
    final name = switch (mode) {
      'floor_plan' => 'RoomPlan scan',
      'map' => 'Building model',
      _ => 'Video walkthrough',
    };
    final job = <String, dynamic>{
      'kind': 'world',
      'id': id,
      'assetId': id,
      'ownerId': owner,
      'flowId': const Uuid().v4(),
      'step': 'worldPrepare',
      'revision': 0,
      'mode': mode,
    };
    File? local;
    if (mode != 'map') {
      if (source == null) throw const FormatException('Missing input');
      final type = input.sourceFor(source.path);
      final size = await source.length();
      if (size <= 0 || size > type.maxBytes) {
        throw const FormatException('File size outside upload limits');
      }
      local = _inputFile(id, type);
      await local.parent.create(recursive: true);
      job['source'] = {'sizeBytes': size, 'extension': type.name};
    }
    if (!_owns(owner) || _disposed) {
      throw StateError('Owner changed');
    }
    final asset = ScanAsset(
      id: id,
      ownerId: owner,
      name: name,
      type: mode == 'floor_plan' ? AssetType.lidar : AssetType.model3d,
      status: AssetStatus.processing3d,
      createdAt: DateTime.now(),
      framePaths: [if (local != null) local.path],
    );
    // Journal the flow before creating an asset or writing any private
    // bytes. Only add poses/location after the asset owns the job. Never
    // persist a picker path or attempt to reopen it after a restart.
    var accepted = false;
    _preparingWorlds.add(id);
    try {
      await _store.upsert(UploadQueue._collection, _copyJob(job));
      if (!_jobOwner(job)) throw StateError('Owner changed');
      await _saveAsset(asset);
      job['request'] = input.fields;
      await _checkpoint(job);
      accepted = true;
      if (local != null) {
        await _active(job);
        // Sequential writes, without preallocation. A crash during the
        // copy leaves a short file and fails closed on the next pump.
        await local.create(exclusive: true);
        await source!.openRead().pipe(local.openWrite());
        try {
          await _active(job);
        } on _Stopped {
          if (await _getAsset(id) == null) await local.delete();
          rethrow;
        }
      }
      return id;
    } finally {
      _preparingWorlds.remove(id);
      if (accepted && _jobOwner(job)) unawaited(pump());
    }
  }

  // Older submissions could persist an asset without its upload job. The
  // missing request (including consent and pose data) cannot be inferred.
  Future<void> markInterruptedWorld(ScanAsset asset) async {
    if (asset.type == AssetType.pano360 ||
        asset.status != AssetStatus.processing3d ||
        asset.remoteTourId != null ||
        asset.published ||
        asset.deletePending ||
        !_owns(asset.ownerId) ||
        _disposed) {
      return;
    }
    final id = asset.id;
    final WireObject row;
    try {
      row = await _store.update(UploadQueue._collection, id, (old) {
        if (old != null) return old;
        if (!_owns(asset.ownerId) || _disposed) throw const _Stopped();
        return {
          'id': id,
          'assetId': id,
          'kind': 'world',
          'ownerId': asset.ownerId,
          'step': 'failed',
          'lastError': 'WORLD_INPUT_INCOMPLETE',
        };
      });
    } on _Stopped {
      return;
    }
    if (row['ownerId'] == asset.ownerId &&
        _jobOwner(row) &&
        row['lastError'] == 'WORLD_INPUT_INCOMPLETE') {
      await _saveIfAlive(id, (a) => a.copyWith(status: AssetStatus.failed));
    }
  }

  Future<void> approveRoomPlan(String assetId, String version) async {
    final job = (await _store.readAll(UploadQueue._collection))
        .singleWhere((j) => j['id'] == assetId);
    if (job['kind'] != 'world' ||
        job['step'] != 'worldReview' ||
        job['version'] != version ||
        !_jobOwner(job)) {
      throw StateError('Review the latest plan');
    }
    await _checkpoint(_copyJob(job)..['step'] = 'worldConfirm');
    unawaited(pump());
  }

  WorldSource _sourceType(WireObject job) {
    final mode = job.identifier('mode');
    final item = job.field<WireObject>('source');
    // Older queues stored MP4 or RoomPlan without a file type.
    final ext =
        item.optional<String>('extension') ??
        (mode == 'floor_plan' ? 'json' : 'mp4');
    return WorldSource.allowed(
      mode,
      job.field<WireObject>('request'),
    ).firstWhere(
      (type) => type.name == ext,
      orElse: () => throw const _PipelineFailure('WORLD_INPUT_INCOMPLETE'),
    );
  }

  Future<_Step> _worldStep(WireObject job, ScanAsset asset) async {
    final mode = job.identifier('mode');
    final key = job.identifier('flowId');
    if (asset.published ||
        asset.type == AssetType.pano360 ||
        asset.remoteTourId != null && asset.remoteTourId != job['tourId']) {
      throw const _PipelineFailure('WORLD_CHANGED');
    }
    if (job['step'] == 'worldPrepare') {
      if (job['request'] is! WireObject ||
          job['id'] != asset.id ||
          asset.remoteTourId != null ||
          asset.type !=
              (mode == 'floor_plan' ? AssetType.lidar : AssetType.model3d)) {
        throw const _PipelineFailure('WORLD_INPUT_INCOMPLETE');
      }
      if (mode != 'map') {
        final file = _inputFile(asset.id, _sourceType(job));
        final item = job.field<WireObject>('source');
        if (asset.framePaths.singleOrNull != file.path ||
            !file.existsSync() ||
            item.field<int>('sizeBytes') <= 0 ||
            file.lengthSync() != item.field<int>('sizeBytes')) {
          throw const _PipelineFailure('WORLD_INPUT_INCOMPLETE');
        }
        item['modified'] = file.lastModifiedSync().millisecondsSinceEpoch;
      }
      job['step'] = 'worldDraft';
      return _progressPrivate(job);
    }
    if (job['step'] == 'worldDraft') {
      final draft = await _api.createWorldDraft(mode, asset.name, 'draft-$key');
      if (draft.status != TourStatus.draft ||
          draft.visibility != TourVisibility.unlisted ||
          draft.shortCode != null) {
        throw const _PipelineFailure('VISIBILITY_CHANGED');
      }
      job['tourId'] = draft.id;
      job['step'] = mode == 'map' ? 'worldBuild' : 'worldUpload';
      return _progressPrivate(job);
    }
    final id = job.identifier('tourId');
    if (asset.remoteTourId == null) {
      await _saveIfAlive(asset.id, (a) => a.copyWith(remoteTourId: id));
      return _Step.progressed;
    }
    switch (job['step']) {
      case 'worldUpload':
        final plan = mode == 'floor_plan';
        final item = job.field<WireObject>('source');
        final type = _sourceType(job);
        final file = _inputFile(asset.id, type);
        if (asset.framePaths.singleOrNull != file.path ||
            !file.existsSync() ||
            file.lastModifiedSync().millisecondsSinceEpoch !=
                item['modified']) {
          throw const _PipelineFailure('FILE_CHANGED');
        }
        await _transfer(
          job,
          item,
          file: file,
          kind: plan ? TourUploadKind.roomplan : TourUploadKind.video,
          filename: plan ? 'room.json' : 'walkthrough.${type.name}',
          contentType: type.mime,
          size: item.field<int>('sizeBytes'),
        );
        if (item['uploaded'] == true) {
          job['step'] = plan ? 'worldParse' : 'worldBuild';
          job['inputKey'] = item.identifier('key');
        }
      case 'worldParse':
        final plan = await _api.parseRoomPlan(
          id,
          job.identifier('inputKey'),
          key,
        );
        job
          ..['step'] = 'worldReview'
          ..['version'] = plan.version
          ..['polygons'] = plan.polygons;
      case 'worldReview':
        return _Step.idle;
      case 'worldConfirm':
        final plan = await _api.confirmRoomPlan(
          id,
          job.identifier('version'),
          key,
        );
        if (jsonEncode(plan.polygons) != jsonEncode(job['polygons'])) {
          throw const _PipelineFailure('PLAN_MODEL_CHANGED');
        }
        job
          ..['step'] = 'worldBuild'
          ..['request'] = {
            'kind': 'dollhouse',
            'floor_index': 0,
            'expected_updated_at': plan.version,
          };
      case 'worldBuild':
        final receipt = await _api.buildWorld(id, {
          ...job.field<WireObject>('request'),
          if (mode == 'video') 'input_key': job.identifier('inputKey'),
        }, key);
        job
          ..['worldKind'] = job.field<WireObject>('request').identifier('kind')
          ..['worldId'] = receipt.world
          ..['jobId'] = receipt.job
          ..['step'] = 'worldPoll'
          ..remove('request');
      case 'worldPoll':
        final state = (await _api.getAiJob(job.identifier('jobId'))).job;
        final expected = switch (mode) {
          'map' => AIJobType.buildingMassing,
          'floor_plan' => AIJobType.floorplanBuild,
          _ => AIJobType.videoToWorld,
        };
        if (state.tourId != id ||
            state.id != job['jobId'] ||
            state.jobType != expected) {
          throw const _PipelineFailure('BAD_RESPONSE');
        }
        if (!state.isTerminal) {
          if ((job.optional<int>('pollCount') ?? 0) > 240) {
            throw const _PipelineFailure('TIMEOUT');
          }
          return _waitPrivate(job);
        }
        if (state.status != AIJobStatus.completed) {
          throw const _PipelineFailure('WORLD_BUILD_FAILED');
        }
        await _active(job);
        if (!await _api.worldReady(
          id,
          job.identifier('worldId'),
          state.id,
          job.identifier('worldKind'),
        )) {
          throw const _PipelineFailure('WORLD_CHANGED');
        }
        await _active(job);
        await _saveIfAlive(
          asset.id,
          (a) => a.copyWith(status: AssetStatus.ready),
        );
        job['step'] = 'done';
      default:
        throw const _PipelineFailure('BAD_RESPONSE');
    }
    return _progressPrivate(job);
  }
}
