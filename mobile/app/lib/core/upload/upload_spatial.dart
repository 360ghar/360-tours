part of 'upload_queue.dart';

extension _Spatial on UploadQueue {
  Future<void> _enqueueSpatialJob(ScanAsset asset) async {
    final jobs = await _store.readAll(UploadQueue._collection);
    if (jobs.any((j) => j['assetId'] == asset.id && j['kind'] == 'spatial')) {
      return;
    }
    await _store.upsert(UploadQueue._collection, {
      'id': 'spatial-${asset.id}',
      'kind': 'spatial',
      'ownerId': asset.ownerId,
      'assetId': asset.id,
      'step': 'requestSpatial',
      'attempts': 0,
      'startedAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<_Step> _advanceSpatial(
    Map<String, dynamic> job,
    ScanAsset asset,
  ) async {
    try {
      final tourId = asset.remoteTourId;
      if (tourId == null) return _Step.idle;
      // Older spatial jobs have no owner field. _advance has verified the
      // asset's owner before we can bind its timer to the active account.
      job['ownerId'] ??= asset.ownerId;
      if (_deferUntilDue(job)) return _Step.idle;
      switch (job['step'] as String) {
        case 'requestSpatial':
          final existing = job['spatialJobId'] as String?;
          if (existing != null) {
            job['pollCount'] = job['pollCount'] as int? ?? 0;
            job['step'] = 'pollSpatial';
            break;
          }
          final response = await _api.requestSpatialAi(
            tourId,
            captureMetrics: _captureMetrics(asset),
          );
          final jobId = response['id'];
          if (jobId is! String || jobId.isEmpty) {
            throw StateError('The spatial job response had no id.');
          }
          job['spatialJobId'] = jobId;
          job['pollCount'] = 0;
          await _store.upsert(UploadQueue._collection, job);
          await _saveIfAlive(
            asset.id,
            (c) => c.copyWith(spatialAiPending: true, spatialAiFailed: false),
          );
          job['step'] = 'pollSpatial';
        case 'pollSpatial':
          final jobId = job['spatialJobId'] as String?;
          if (jobId == null) {
            await _markSpatialFailed(asset);
            job['lastStep'] = 'pollSpatial';
            job['step'] = 'spatialFailed';
            break;
          }
          final snapshot = await _api.getAiJob(jobId);
          switch (snapshot.job.status) {
            case AIJobStatus.completed:
              final quality =
                  snapshot.result?['quality'] ?? snapshot.outputData['quality'];
              final score = quality is Map
                  ? (quality['overall_score'] as num?)?.toDouble()
                  : null;
              await _saveIfAlive(
                asset.id,
                (c) => c.copyWith(
                  spatialAiPending: false,
                  spatialAiFailed: false,
                  spatialQualityScore: score,
                ),
              );
              job['step'] = 'done';
            case AIJobStatus.failed || AIJobStatus.cancelled:
              await _markSpatialFailed(asset);
              job['lastStep'] = 'pollSpatial';
              job['lastError'] =
                  snapshot.job.errorMessage ??
                  'The spatial navigation job failed.';
              job['step'] = 'spatialFailed';
            case AIJobStatus.pending || AIJobStatus.processing || null:
              final polls = (job['pollCount'] as int? ?? 0) + 1;
              job['pollCount'] = polls;
              if (polls > UploadQueue.maxSpatialPolls) {
                await _markSpatialFailed(asset);
                job['lastStep'] = 'pollSpatial';
                job['lastError'] = 'The spatial navigation job timed out.';
                job['step'] = 'spatialFailed';
              } else {
                final delay = pollInterval(polls);
                job['nextPollAt'] = DateTime.now()
                    .add(delay)
                    .millisecondsSinceEpoch;
                return await _pollLater(job, delay);
              }
          }
        default:
          throw StateError('unknown spatial upload step: ${job['step']}');
      }
      return await _saveProgress(job);
    } catch (e) {
      return _failWithBackoff(
        job,
        e,
        onGiveUp: () async {
          await _markSpatialFailed(asset);
          job['lastStep'] ??= job['step'];
          job['step'] = 'spatialFailed';
          await _store.upsert(UploadQueue._collection, job);
        },
      );
    }
  }

  Future<void> _markSpatialFailed(ScanAsset asset) => _saveIfAlive(
    asset.id,
    (c) => c.copyWith(spatialAiPending: false, spatialAiFailed: true),
  );

  List<Map<String, dynamic>>? _captureMetrics(ScanAsset asset) {
    final sceneId = asset.remoteSceneId;
    if (sceneId == null) return null;
    final entry = <String, dynamic>{'scene_id': sceneId};
    if (asset.captureCoveragePercent != null) {
      entry['coverage_percent'] = asset.captureCoveragePercent;
    }
    if (asset.captureSeamScore != null) {
      entry['seam_score'] = asset.captureSeamScore;
    }
    if (asset.captureExposureScore != null) {
      entry['exposure_score'] = asset.captureExposureScore;
    }
    if (asset.captureSharpnessScore != null) {
      entry['sharpness_score'] = asset.captureSharpnessScore;
    }
    if (asset.captureFrameCount != null && asset.captureFrameCount! > 0) {
      entry['low_quality'] = {
        'total': asset.captureFrameCount,
        'low_quality': asset.captureLowQualityCount ?? 0,
      };
    }
    if (asset.capturePlanTargetCount != null &&
        asset.capturePlanTargetCount! > 0) {
      entry['skipped'] = {
        'total': asset.capturePlanTargetCount,
        'skipped': asset.captureSkippedCount ?? 0,
      };
    }
    return [entry];
  }
}
