import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/backend_api.dart';
import '../api/r2_transfer.dart';
import '../models/api_dtos.dart';
import '../models/capture_session_dtos.dart';
import '../models/intake_dtos.dart';
import '../models/models.dart';
import '../models/wire_enums.dart';
import '../models/wire_object.dart';
import '../models/world_input.dart';
import '../storage/capture_paths.dart';
import '../storage/guided_preview.dart';
import '../storage/intake_manifest.dart';
import '../storage/local_store.dart';
import 'capture_upload_plan.dart';
import 'upload_progress.dart';
import 'upload_step_rules.dart';

part 'intake_control.dart';
part 'private_capture.dart';
part 'upload_intake.dart';
part 'upload_capture_session.dart';
part 'upload_follow.dart';
part 'upload_pipelines.dart';
part 'upload_private.dart';
part 'upload_spatial.dart';
part 'upload_transfer.dart';
part 'upload_world.dart';

/// Outcome of advancing a single job one step.
enum _Step { progressed, idle, errored }

Duration _defaultPollInterval(int _) => UploadQueue.stitchPollInterval;

/// Durable, owner-scoped transfer of private originals, gallery items
/// and guided sessions. No local preview or raw frame is sent to public storage.
class UploadQueue {
  UploadQueue(
    this._store,
    this._api, {
    required this._getAsset,
    required this._saveAsset,
    this._getRooms,
    this._saveRoom,
    this._currentOwnerId,
    this._captureUploadLoader,
    this._capturesRoot,
    this._saveAssetMerged,
    this._saveRoomMerged,
    R2Transfer? storage,
    Stream<List<ConnectivityResult>>? connectivityChanges,
    this.pollInterval = _defaultPollInterval,
    this.spatialAiEnabled = false,
  }) : _storage = storage ?? R2Transfer() {
    _connectivitySub =
        (connectivityChanges ?? Connectivity().onConnectivityChanged).listen((
          results,
        ) {
          if (!results.contains(ConnectivityResult.none)) pump();
        });
  }

  static const _collection = 'upload_queue';
  static const _maxAttempts = 8;

  /// Bound on `waiting-auth` parks. `_drain` releases held jobs every pass, so
  /// without this a permanently dead session cycles forever and the row is
  /// stuck on "Uploading…" with no retry, no delete and no error.
  static const _maxAuthHolds = 8;

  /// Backoff never waits longer than this, even when the server asks for more.
  static const _maxDelay = Duration(minutes: 5);

  /// How often a running cloud stitch job is polled, and how long the queue
  /// waits for it before it reports a failure.
  static const stitchPollInterval = Duration(seconds: 5);
  static const stitchTimeout = Duration(minutes: 20);
  static const maxSpatialPolls = 60;

  final LocalStore _store;
  final BackendApi _api;
  final CaptureUploadLoader? _captureUploadLoader;
  final Directory? _capturesRoot;
  final Future<ScanAsset> Function(ScanAsset, ScanAsset Function(ScanAsset))?
  _saveAssetMerged;
  final Future<Room> Function(Room, Room Function(Room))? _saveRoomMerged;
  final R2Transfer _storage;
  final _tickets = <(String, String), UploadTicketDto>{};
  final _alarms = <String, Timer>{};
  final _preparingWorlds = <String>{};
  final _retrying = <String>{};
  bool _disposed = false;

  bool _owns(String owner) =>
      owner.isNotEmpty &&
      (_currentOwnerId == null || _currentOwnerId() == owner);

  Future<void> verifyShare(ScanAsset asset) => _verifyShare(asset);

  Future<void> retryRefinement(String assetId) => _retryCapture(assetId);

  Future<void> keepPreview(String assetId) async {
    await _saveIfAlive(
      assetId,
      (a) => a.isGuidedCapture && a.cloudStitchFailed && !a.cloudStitchPending
          ? a.copyWith(cloudStitchFailed: false)
          : a,
    );
  }

  Future<void> retryRoomRefinement(
    String assetId,
    String roomId, {
    bool paidConsent = false,
  }) => _retryCapture(assetId, roomId: roomId, paidConsent: paidConsent);

  final Future<ScanAsset?> Function(String id) _getAsset;
  final Future<void> Function(ScanAsset asset) _saveAsset;
  final Future<List<Room>> Function(String assetId)? _getRooms;
  final Future<void> Function(Room room)? _saveRoom;

  /// Id of the signed-in account. When set, the queue advances only jobs whose
  /// asset belongs to that account: a job of another account waits, and
  /// nothing runs while nobody is signed in. Unset (tests) means no filter.
  final String? Function()? _currentOwnerId;
  final Duration Function(int polls) pollInterval;
  final bool spatialAiEnabled;
  final _progress = StreamController<UploadProgress>.broadcast();

  Stream<UploadProgress> get progress => _progress.stream;

  Future<void>? _inFlight;
  bool _rerun = false;
  late final StreamSubscription<List<ConnectivityResult>> _connectivitySub;

  /// No signed URLs or outstanding polls survive an account change.
  void accountChanged() {
    for (final alarm in _alarms.values) {
      alarm.cancel();
    }
    _alarms.clear();
    _tickets.clear();
  }

  /// Recovery can fail on an unrelated quarantined file. Re-arm intact
  /// jobs for this owner before reporting the original filesystem error.
  Future<void> resumeAfterSignIn(
    String owner,
    Future<void> Function() recover,
  ) async {
    if (_disposed || !_owns(owner)) return;
    try {
      await recover();
    } on FileSystemException {
      if (_owns(owner)) await pump();
      rethrow;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    accountChanged();
    await _connectivitySub.cancel();
    await _progress.close();
  }

  /// Live view of one asset's queue job (`null` when none). Emits on every
  /// queue write, so the UI can surface backoff, errors and auth-holds
  /// without polling. Backed by LocalStore's broadcast watcher.
  Stream<Map<String, dynamic>?> watchJob(String assetId) => _store
      .watch(_collection)
      .map(
        (jobs) => jobs
            .where(
              (j) => j['assetId'] == assetId && isAssetJob(j) && _jobOwner(j),
            )
            .map(Map<String, dynamic>.from)
            .firstOrNull,
      );

  /// Re-reads the asset and applies [apply] to the FRESH copy before saving,
  /// so fields changed concurrently (a user rename, etc.) are not clobbered
  /// by a stale snapshot captured earlier. Returns false when the asset no
  /// longer exists.
  Future<bool> _saveIfAlive(
    String assetId,
    ScanAsset Function(ScanAsset current) apply,
  ) async {
    final current = await _getAsset(assetId);
    if (current == null || !_owns(current.ownerId)) return false;
    final merge = _saveAssetMerged;
    if (merge == null) {
      await _saveAsset(apply(current));
    } else {
      await merge(current, apply);
    }
    return true;
  }

  Future<void> enqueueIntake(ScanAsset asset, List<IntakeSource> items) =>
      _acceptGallery(asset, items);

  Future<void> recoverIntake(String ownerId) => _recoverGallery(ownerId);
  Future<void> cancelIntake(String assetId) => _cancelGallery(assetId);

  Future<void> enqueue(ScanAsset asset) async {
    if (asset.galleryUpload || isIntakePath(asset.panoramaPath ?? '')) return;
    final jobs = await _store.readAll(_collection);
    final existing = jobs
        .where((j) => j['assetId'] == asset.id && isAssetJob(j))
        .map(Map<String, dynamic>.from)
        .firstOrNull;
    if (existing?['kind'] == 'intake') return;
    // A legacy local save may finish during sign-out. Park that first
    // upload for its owner without resuming or publishing an existing job.
    if (asset.ownerId.isEmpty ||
        (!_owns(asset.ownerId) &&
            (asset.remoteTourId != null || existing != null))) {
      return;
    }
    if (asset.isGuidedCapture) return _enqueueCapture(asset, existing);
    if (existing != null) {
      if (existing['step'] == 'failed') await _resumeJob(existing);
      pump();
      return;
    }
    await _store.update(
      _collection,
      asset.id,
      (job) =>
          job ??
          {
            'id': asset.id,
            'ownerId': asset.ownerId,
            'kind': 'asset',
            'assetId': asset.id,
            'step': asset.remoteTourId == null ? 'createTour' : 'presign',
            'tourId': asset.remoteTourId,
            'sceneId': asset.remoteSceneId,
            'attempts': 0,
          },
    );
    pump();
  }

  /// Queue an additional room (scene) for an asset that already has a tour.
  /// Idempotent, like [enqueue]: a room whose scene already exists, or whose
  /// job is still working, must not be rewound to `presign` — that re-ran the
  /// pipeline and duplicated the scene.
  Future<void> enqueueRoom(ScanAsset asset, Room room) async {
    final jobs = await _store.readAll(_collection);
    final existing = jobs
        .where((j) => j['id'] == 'room-${room.id}')
        .map(Map<String, dynamic>.from)
        .firstOrNull;

    if (!_owns(asset.ownerId) ||
        room.assetId != asset.id ||
        isIntakePath(room.panoramaPath ?? '')) {
      return;
    }
    if (isGuidedPreviewPath(room.panoramaPath)) {
      return _enqueueCapture(asset, existing, room: room);
    }
    // The scene already exists remotely: nothing left to upload.
    if (room.remoteSceneId != null) {
      if (existing != null && existing['step'] != 'done') {
        existing['step'] = 'done';
        existing['lastError'] = null;
        await _store.upsert(_collection, existing);
      }
      return;
    }

    if (existing != null && existing['step'] != 'done') {
      if (existing['step'] == 'failed' || existing['step'] == 'waiting-auth') {
        await _resumeJob(existing);
      }
      pump();
      return;
    }

    await _store.upsert(_collection, {
      'id': 'room-${room.id}',
      'ownerId': asset.ownerId,
      'kind': 'room',
      'assetId': asset.id,
      'roomId': room.id,
      'step': 'presign',
      'attempts': 0,
    });
    pump();
  }

  /// Drive the queue. Safe to call any time; awaiting it waits for the
  /// current drain to finish. Each pass tries every pending job once, so a
  /// job that errors (backoff scheduled) or is blocked can't starve others.
  Future<void> pump() {
    if (_disposed) return Future.value();
    final inFlight = _inFlight;
    if (inFlight != null) {
      _rerun = true; // pick up jobs enqueued mid-drain
      return inFlight;
    }
    return _inFlight = _drain().whenComplete(() => _inFlight = null);
  }

  /// Wait for the last network reply. Do not start a new job.
  Future<void> waitForUpload() => _inFlight ?? Future<void>.value();

  Future<void> _drain() async {
    do {
      _rerun = false;
      // Jobs held on auth expiry may retry now (app start, connectivity
      // return, re-auth): reset them to their resume step. A still-expired
      // session re-holds them without burning attempts.
      final held = await _store.readAll(_collection);
      for (final j in held.where((j) => j['step'] == 'waiting-auth')) {
        if (!_jobOwner(j)) continue;
        final owner = _currentOwnerId;
        if (owner != null) {
          final asset = await _getAsset(j['assetId'] as String);
          if (asset == null || asset.ownerId != owner()) continue;
        }
        final fresh = Map<String, dynamic>.from(j);
        fresh['step'] = resumeStep(fresh);
        fresh['attempts'] = 0;
        if (_privateJob(fresh)) {
          try {
            await _checkpoint(fresh);
          } on _Stopped {
            continue;
          }
        } else {
          await _store.upsert(_collection, fresh);
        }
      }
      // Jobs that errored this pass: their backoff Timer owns the retry, so
      // skip them on later inner iterations instead of hammering them while
      // another job keeps progressing. Cleared each outer pass to allow re-pumps.
      final errored = <String>{};
      var progressed = true;
      while (progressed) {
        progressed = false;
        final jobs = await _store.readAll(_collection);
        final pending = jobs
            .where(
              (j) =>
                  j['step'] != 'done' &&
                  j['step'] != 'failed' &&
                  j['step'] != 'spatialFailed' &&
                  j['step'] != 'awaitingCaptureSession' &&
                  j['step'] != 'waiting-auth',
            )
            .map(Map<String, dynamic>.from)
            .toList();
        if (pending.isEmpty) break;
        for (final job in pending) {
          final id = job['id'] as String;
          if (errored.contains(id) || _preparingWorlds.contains(id)) continue;
          if (!_jobOwner(job)) continue;
          switch (await _advance(job)) {
            case _Step.progressed:
              progressed = true;
            case _Step.errored:
              errored.add(id);
            case _Step.idle:
              break;
          }
        }
      }
    } while (_rerun);
  }

  /// Runs one step of one job. Reports whether the job progressed, errored
  /// (a timer was scheduled to retry or poll), or is idle/blocked waiting on
  /// another job to finish first.
  Future<_Step> _advance(Map<String, dynamic> job) async {
    final asset = await _getAsset(job['assetId'] as String);
    if (asset == null) {
      if (_privateJob(job)) return _Step.idle;
      job['step'] = 'done'; // asset deleted; drop the job
      await _store.upsert(_collection, job);
      return _Step.progressed;
    }
    final owner = _currentOwnerId;
    if (owner != null && asset.ownerId != owner()) {
      return _Step.idle; // another account's job, or nobody is signed in
    }
    if (job['ownerId'] != null && asset.ownerId != job['ownerId']) {
      return _Step.idle;
    }
    if (asset.deletePending) return _Step.idle;
    return forApiOwner(asset.ownerId, () => _advanceOwned(job, asset));
  }

  Future<_Step> _advanceOwned(WireObject job, ScanAsset asset) async {
    if (_privateJob(job)) return _advancePrivate(job, asset);
    if (job['kind'] == 'room') return _startPanorama(job, asset);
    if (job['kind'] == 'spatial') {
      if (asset.hasPrivatePreview) return _Step.idle;
      return _advanceSpatial(job, asset);
    }
    if (asset.galleryUpload ||
        isIntakePath(asset.panoramaPath ?? '') ||
        asset.framePaths.any(isIntakePath)) {
      return _Step.idle;
    }
    if (asset.isGuidedCapture) {
      await _holdPreview(asset, job);
      return _Step.idle;
    }
    return _startPanorama(job, asset);
  }

  Future<_Step> _failWithBackoff(
    Map<String, dynamic> job,
    Object e, {
    required Future<void> Function() onGiveUp,
  }) async {
    final action = failureAction(e);
    var waitForAuth = false;
    if (action == FailureAction.holdForAuth) {
      final holds = (job['authHolds'] as int? ?? 0) + 1;
      job['authHolds'] = holds;
      job['lastError'] = 'Session expired — please sign in again';
      waitForAuth = holds < _maxAuthHolds;
    } else {
      job['lastError'] = describeError(e);
      if (action == FailureAction.retryFromPresign) {
        job['step'] = 'presign';
        job.remove('presigned');
        job.remove('presignedAt');
      }
      if (action != FailureAction.fail) {
        final attempts = (job['attempts'] as int? ?? 0) + 1;
        job['attempts'] = attempts;
        if (attempts < _maxAttempts) {
          return _retryLater(job, attempts, serverRetryAfter(e));
        }
      }
    }

    job['lastStep'] = job['step'];
    job['step'] = waitForAuth ? 'waiting-auth' : 'failed';
    job.remove('nextRetryAt');
    await _store.upsert(_collection, job);
    if (!waitForAuth) await onGiveUp();
    return _Step.progressed;
  }

  void _alarm(WireObject job, Duration delay) {
    if (!_jobOwner(job)) return;
    final id = job.identifier('id');
    _alarms.remove(id)?.cancel();
    _alarms[id] = Timer(delay, () {
      _alarms.remove(id);
      pump();
    });
  }

  // A connectivity event or another job can pump the queue early. Restore
  // one cancellable alarm per job, including on the first pump after restart.
  bool _deferUntilDue(WireObject job) {
    final due =
        job.optional<int>('nextRetryAt') ??
        job.optional<int>('nextPollAt') ??
        0;
    final remaining = due - DateTime.now().millisecondsSinceEpoch;
    if (remaining > 0) {
      _alarm(job, Duration(milliseconds: remaining));
      return true;
    }
    job
      ..remove('nextPollAt')
      ..remove('nextRetryAt');
    return false;
  }

  Duration _retryDelay(int attempts, Duration? serverWait) {
    final delay = const Duration(seconds: 5) * (1 << attempts);
    final wait = serverWait != null && serverWait > delay ? serverWait : delay;
    return wait > _maxDelay ? _maxDelay : wait;
  }

  Future<_Step> _retryLater(
    Map<String, dynamic> job,
    int attempts,
    Duration? serverWait,
  ) async {
    final delay = _retryDelay(attempts, serverWait);
    job['nextRetryAt'] = DateTime.now().add(delay).millisecondsSinceEpoch;
    await _store.upsert(_collection, job);
    _alarm(job, delay);
    return _Step.errored;
  }

  Future<void> _resumeJob(Map<String, dynamic> job) async {
    if (job['privatePano'] == true || job['kind'] == 'world') {
      if (!_jobOwner(job)) return;
      if (job['kind'] == 'world' &&
          const {
            'PLAN_MODEL_CHANGED',
            'WORLD_INPUT_INCOMPLETE',
            'WORLD_BUILD_FAILED',
          }.contains(job['lastError'])) {
        return;
      }
      // An explicit retry extends only the wait for the existing receipt.
      if (job['kind'] == 'world' && job['lastStep'] == 'worldPoll') {
        job.remove('pollCount');
      }
      job
        ..['step'] =
            job['lastStep'] == 'csFollow' && job['processorFailed'] == true
            ? 'pRetry'
            : resumeStep(job)
        ..['csStartedAt'] = DateTime.now().millisecondsSinceEpoch
        ..['attempts'] = 0
        ..remove('processorFailed')
        ..remove('nextPollAt')
        ..remove('nextRetryAt')
        ..remove('authHolds')
        ..remove('lastError');
      try {
        await _checkpoint(job);
        if (job['kind'] == 'world') {
          await _saveIfAlive(
            job.identifier('assetId'),
            (a) => a.copyWith(status: AssetStatus.processing3d),
          );
        }
      } on _Stopped {
        return;
      }
      return;
    }
    job['step'] = resumeStep(job);
    job['attempts'] = 0;
    job['lastError'] = null;
    job
      ..remove('authHolds')
      ..remove('nextRetryAt');
    await _store.upsert(_collection, job);
  }

  Future<void> retry(String assetId) async {
    final jobs = await _store.readAll(_collection);
    final failed = jobs
        .where(
          (j) =>
              j['assetId'] == assetId &&
              (j['step'] == 'failed' || j['step'] == 'spatialFailed'),
        )
        .map(Map<String, dynamic>.from)
        .toList();
    for (final fresh in failed) {
      if (!_jobOwner(fresh)) continue;
      // A fresh stitch requires explicit consent from its own control.
      if (fresh['csKey'] != null) continue;
      if (fresh['kind'] == 'intake') {
        await _retryGallery(fresh);
        continue;
      }
      await _resumeJob(fresh);
    }
    pump();
  }
}
