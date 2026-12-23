part of 'upload_queue.dart';

/// A world has its own unpublished draft. No automatic publish or re-bill.
extension WorldUploads on UploadQueue {
  File _inputFile(String id, String extension) {
    final root = _capturesRoot;
    if (root == null ||
        !RegExp(r'^[0-9a-f-]{36}$').hasMatch(id) ||
        !const {'mp4', 'json'}.contains(extension)) {
      throw const FormatException('No safe input folder');
    }
    final file = File('${root.parent.path}/world-inputs/$id.$extension');
    if (!isSafeCapturePath(file.path, root.parent)) {
      throw const FormatException('Unsafe input');
    }
    return file;
  }

  Future<String> submitWorld(
    String owner,
    WorldInput input, {
    File? source,
  }) async {
    if (!_owns(owner) || _disposed) throw StateError('Sign in again');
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
      'step': 'worldDraft',
      'revision': 0,
      'mode': mode,
      'request': input.fields,
    };
    File? local;
    if (mode != 'map') {
      final plan = mode == 'floor_plan';
      final ext = plan ? 'json' : 'mp4';
      if (source == null || !source.path.toLowerCase().endsWith('.$ext')) {
        throw const FormatException('Wrong file type');
      }
      final size = await source.length();
      if (size <= 0 || size > (plan ? 16 << 20 : 4 << 30)) {
        throw const FormatException('File size outside upload limits');
      }
      local = _inputFile(id, ext);
      await local.parent.create(recursive: true);
      await source.copy(local.path);
      job['source'] = {
        'sizeBytes': size,
        'modified': (await local.lastModified()).millisecondsSinceEpoch,
      };
    }
    if (!_owns(owner) || _disposed) {
      if (local != null) await local.delete();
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
    await _saveAsset(asset);
    await _store.upsert(UploadQueue._collection, _copyJob(job));
    unawaited(pump());
    return id;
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

  Future<_Step> _worldStep(WireObject job, ScanAsset asset) async {
    final mode = job.identifier('mode');
    final key = job.identifier('flowId');
    if (asset.published ||
        asset.type == AssetType.pano360 ||
        asset.remoteTourId != null && asset.remoteTourId != job['tourId']) {
      throw const _PipelineFailure('WORLD_CHANGED');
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
        final file = _inputFile(asset.id, plan ? 'json' : 'mp4');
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
          filename: plan ? 'room.json' : 'walkthrough.mp4',
          contentType: plan ? 'application/json' : 'video/mp4',
          size: item.field<int>('sizeBytes'),
        );
        if (item['uploaded'] == true) {
          job['step'] = plan ? 'worldParse' : 'worldBuild';
          job['inputKey'] = item.identifier('key');
        }
      case 'worldParse':
        final plan = await _api.parseRoomPlan(id, job.identifier('inputKey'));
        job
          ..['step'] = 'worldReview'
          ..['version'] = plan.version
          ..['polygons'] = plan.polygons;
      case 'worldReview':
        return _Step.idle;
      case 'worldConfirm':
        final plan = await _api.confirmRoomPlan(id, job.identifier('version'));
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
        if ((job.optional<int>('pollCount') ?? 0) > 240) {
          throw const _PipelineFailure('TIMEOUT');
        }
        if (!state.isTerminal) return _waitPrivate(job);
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
