part of 'upload_queue.dart';

class _Stopped implements Exception {
  const _Stopped();
}

class _PipelineFailure implements Exception {
  const _PipelineFailure(this.code);
  final String code;
}

WireObject _copyJob(WireObject job) =>
    jsonDecode(jsonEncode(job)) as WireObject;

bool _privateJob(WireObject job) =>
    job['privatePano'] == true ||
    job['csKey'] != null ||
    job['kind'] == 'world' ||
    job['kind'] == 'intake';

/// Only persist machine codes. Server messages, file paths and signed
/// credentials must not leak through the list, retries or error banners.
String _jobCode(String? message, [String fallback = 'PROCESSING_FAILED']) {
  final prefix = message?.split(':').first;
  return prefix != null && RegExp(r'^[A-Z][A-Z0-9_]{1,63}$').hasMatch(prefix)
      ? prefix
      : fallback;
}

extension _PrivateUpload on UploadQueue {
  bool _jobOwner(WireObject job) {
    final owner = job['ownerId'];
    return !_disposed &&
        (owner == null ? !_privateJob(job) : owner is String && _owns(owner));
  }

  bool _matches(WireObject? current, WireObject job) =>
      current != null &&
      current['assetId'] == job['assetId'] &&
      current['roomId'] == job['roomId'] &&
      current['ownerId'] == job['ownerId'] &&
      current['revision'] == job['revision'] &&
      current['flowId'] == job['flowId'];

  /// Recheck the identity after disk or network awaits. A later delete or
  /// cancel wins over a callback that began before it.
  Future<void> _active(WireObject job, {bool checkpoint = false}) async {
    if (!_jobOwner(job)) throw const _Stopped();
    final roomId = job['roomId'];
    if ((job['kind'] == 'room') != (roomId != null) ||
        (roomId != null &&
            (roomId is! String ||
                roomId.isEmpty ||
                job['id'] != 'room-$roomId'))) {
      throw const _Stopped();
    }
    final current = (await _store.readAll(UploadQueue._collection))
        .where((row) => row['id'] == job['id'])
        .firstOrNull;
    if (!_matches(current, job)) throw const _Stopped();
    final asset = await _getAsset(job['assetId']);
    if (asset == null ||
        asset.ownerId != job['ownerId'] ||
        (asset.deletePending && !checkpoint)) {
      throw const _Stopped();
    }
    if (job['roomId'] != null) {
      final rooms = await _getRooms?.call(asset.id);
      if (rooms == null ||
          !rooms.any(
            (room) => room.id == job['roomId'] && room.assetId == asset.id,
          )) {
        throw const _Stopped();
      }
    }
    if (!_jobOwner(job)) throw const _Stopped();
  }

  Future<void> _checkpoint(WireObject job) async {
    await _active(job, checkpoint: true);
    final written = await _store.update(
      UploadQueue._collection,
      job.identifier('id'),
      (row) {
        if (!_matches(row, job) || !_jobOwner(job)) throw const _Stopped();
        return _copyJob(job)..['revision'] = job.field<int>('revision') + 1;
      },
    );
    job['revision'] = written['revision'];
  }

  Future<_Step> _progressPrivate(WireObject job) async {
    job
      ..['attempts'] = 0
      ..remove('nextRetryAt')
      ..remove('authHolds')
      ..remove('lastError');
    await _checkpoint(job);
    return _Step.progressed;
  }

  void _alarm(WireObject job, Duration delay) {
    if (_disposed) return;
    final id = job.identifier('id');
    _alarms.remove(id)?.cancel();
    _alarms[id] = Timer(delay, () {
      _alarms.remove(id);
      pump();
    });
  }

  Future<_Step> _waitPrivate(WireObject job, {Duration? delay}) async {
    final polls = job.optional<int>('pollCount') ?? 0;
    delay ??= pollInterval(polls) * min(12, 1 << min(4, polls));
    if (delay > const Duration(seconds: 60)) {
      delay = const Duration(seconds: 60);
    }
    job['pollCount'] = polls + 1;
    job['nextPollAt'] = DateTime.now().add(delay).millisecondsSinceEpoch;
    await _progressPrivate(job);
    _alarm(job, delay);
    return _Step.errored;
  }

  Future<_Step> _advancePrivate(WireObject source, ScanAsset asset) async {
    final job = _copyJob(source);
    final due =
        job.optional<int>('nextRetryAt') ??
        job.optional<int>('nextPollAt') ??
        0;
    final remaining = due - DateTime.now().millisecondsSinceEpoch;
    if (remaining > 0) {
      _alarm(job, Duration(milliseconds: remaining));
      return _Step.idle;
    }
    job
      ..remove('nextPollAt')
      ..remove('nextRetryAt');
    try {
      await _active(job);
      try {
        if (job['kind'] == 'world') return await _worldStep(job, asset);
        if (job['privatePano'] == true) return await _panoramaStep(job, asset);
        if (job['kind'] == 'intake') return await _intakeStep(job, asset);
        return await _captureStep(job, asset);
      } on _Stopped {
        rethrow;
      } on Object catch (e) {
        await _active(job);
        return await _privateFailure(job, asset, e);
      }
    } on _Stopped {
      return _Step.idle;
    }
  }

  Future<_Step> _privateFailure(
    WireObject job,
    ScanAsset asset,
    Object error,
  ) async {
    final apiError = error is ApiException ? error : null;
    String? code = switch (error) {
      _PipelineFailure() => error.code,
      CaptureUploadUnreadable() => 'LOG_UNREADABLE',
      ApiException(statusCode: 409, code: 'PLAN_PARSE_RUNNING')
          when job['kind'] == 'world' && job['step'] == 'worldParse' =>
        null,
      ApiException() => cloudFailureCode(error),
      FormatException() => 'BAD_RESPONSE',
      _ => null,
    };
    if (isAuthExpired(error)) {
      final holds = (job.optional<int>('authHolds') ?? 0) + 1;
      if (holds < UploadQueue._maxAuthHolds) {
        if (job['privatePano'] == true) {
          job['lastError'] = 'Session expired — please sign in again';
        }
        job
          ..['authHolds'] = holds
          ..['lastStep'] = job['step']
          ..['step'] = 'waiting-auth';
        await _checkpoint(job);
        return _Step.idle;
      }
      code = 'SESSION_EXPIRED';
    }
    if (code == null) {
      final attempts = (job.optional<int>('attempts') ?? 0) + 1;
      if (attempts < UploadQueue._maxAttempts) {
        var delay = const Duration(seconds: 5) * (1 << attempts);
        final backoff = apiError?.retryAfter;
        if (backoff != null && backoff > delay) delay = backoff;
        if (delay > UploadQueue._maxDelay) delay = UploadQueue._maxDelay;
        if (job['privatePano'] == true) {
          job['lastError'] = 'Check your connection and try again.';
        }
        job
          ..['attempts'] = attempts
          ..['nextRetryAt'] = DateTime.now().add(delay).millisecondsSinceEpoch;
        await _checkpoint(job);
        _alarm(job, delay);
        return _Step.errored;
      }
      code = apiError?.code ?? 'UPLOAD_FAILED';
    }
    final reason = _jobCode(code, 'UPLOAD_FAILED');
    if (job['kind'] == 'world') {
      job
        ..['lastStep'] = job['step']
        ..['step'] = 'failed'
        ..['lastError'] = reason;
      await _checkpoint(job);
      await _saveIfAlive(
        asset.id,
        (a) => a.copyWith(status: AssetStatus.failed),
      );
      return _Step.errored;
    }
    if (job['kind'] == 'intake') return _failGallery(job, asset, reason);
    if (job['privatePano'] == true) return _failPanorama(job, asset, reason);
    return _failCapture(job, asset, reason);
  }
}
