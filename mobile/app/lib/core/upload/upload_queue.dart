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

/// Outcome of advancing a single job one step.
enum _Step { progressed, idle, errored }

Duration _defaultPollInterval(int _) => UploadQueue.stitchPollInterval;

/// Persistent, sequential upload pipeline for a captured panorama:
///
///   createTour → presign → putCloudinary → confirm → createScene → publish
///     → [uploadFrames → requestStitch → awaitStitch]
///
/// Each job's `step` is persisted after every success, so a crash or an
/// offline period resumes mid-pipeline without duplicating tours or scenes.
/// The bracketed steps run only when the on-device stitch was the naive
/// fallback: the raw frames go up and the backend re-stitches them.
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
  final _retrying = <String>{};
  bool _disposed = false;

  bool _owns(String owner) =>
      owner.isNotEmpty &&
      (_currentOwnerId == null || _currentOwnerId() == owner);
  Future<void> retryRefinement(String assetId) => _retryCapture(assetId);

  Future<void> keepPreview(String assetId) async {
    await _saveIfAlive(
      assetId,
      (a) => a.isGuidedCapture && a.cloudStitchFailed && !a.cloudStitchPending
          ? a.copyWith(cloudStitchFailed: false)
          : a,
    );
  }

  Future<void> retryRoomRefinement(String assetId, String roomId) =>
      _retryCapture(assetId, roomId: roomId);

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
              (j) =>
                  j['assetId'] == assetId &&
                  isAssetJob(j) &&
                  (j['ownerId'] == null || _owns(j['ownerId'])),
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
    if (existing != null && existing['step'] != 'done') {
      if (existing['step'] == 'failed') {
        await _resumeJob(existing);
      }
      pump();
      return;
    }
    final sceneId = asset.remoteSceneId ?? existing?['sceneId'] as String?;
    if (existing != null && sceneId != null) {
      // A finished job and a retry (for example after a cloud stitch that
      // failed). The tour and its main scene exist: reuse them. Never rewind
      // to presign, which uploaded the panorama and created a second scene.
      existing['sceneId'] = sceneId;
      existing['step'] = _stepAfterDone(existing);
      if (existing['step'] == 'uploadFrames') {
        existing['frameIndex'] = 0;
        existing['frameUrls'] = <String>[];
        existing['missingFrames'] = 0;
      }
      existing['attempts'] = 0;
      existing['lastError'] = null;
      existing
        ..remove('nextRetryAt')
        ..remove('authHolds')
        ..remove('stitchJobId')
        ..remove('stitchStartedAt');
      await _store.upsert(_collection, existing);
      pump();
      return;
    }
    await _store.upsert(_collection, {
      'id': asset.id, // one active job per asset
      'ownerId': asset.ownerId,
      'kind': 'asset',
      'assetId': asset.id,
      // A tour or scene that already exists (for example a ready asset
      // re-enqueued after a post-publish failure) must never be re-created.
      'step': sceneId != null
          ? 'publish'
          : asset.remoteTourId != null
          ? 'presign'
          : 'createTour',
      'tourId': asset.remoteTourId,
      'sceneId': sceneId,
      // Remembered on the job: a retry flips the asset status, which used to
      // make the queue skip the cloud stitch.
      'cloudStitch': _legacyCloudStitch(asset),
      'attempts': 0,
    });
    pump();
  }

  /// Where a finished job resumes on a retry. A job that needed the cloud
  /// stitch goes back to it: to `requestStitch` when every frame is already
  /// uploaded, else to `uploadFrames`. Guided jobs never enter this path.
  String _stepAfterDone(Map<String, dynamic> done) {
    if (done['cloudStitch'] != true) return 'publish';
    final uploaded = (done['frameUrls'] as List?)?.length ?? 0;
    final missing = done['missingFrames'] as int? ?? 0;
    return uploaded >= 2 && missing == 0 ? 'requestStitch' : 'uploadFrames';
  }

  /// The legacy cloud stitch (raw frames, no poses) runs for a naive device
  /// stitch with frames. Never for a guided asset: its frames are
  /// sensor-native and need their poses (`ws1-m1-1-capture-ux.md`).
  static bool _legacyCloudStitch(ScanAsset asset) =>
      asset.captureLogDir == null &&
      asset.status == AssetStatus.pendingCloudStitch &&
      asset.framePaths.isNotEmpty;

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
                  j['step'] != 'awaitingPrivacyProcessing' &&
                  j['step'] != 'waiting-auth',
            )
            .map(Map<String, dynamic>.from)
            .toList();
        if (pending.isEmpty) break;
        for (final job in pending) {
          final id = job['id'] as String;
          if (errored.contains(id)) continue;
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
    if (job['kind'] == 'room') return _advanceRoom(job, asset);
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
    return _advanceAsset(job, asset);
  }

  /// Shared resume rule: a Cloudinary signature persisted at putCloudinary/
  /// confirm is only valid ~1h, so a crash-restart or long backoff re-signs
  /// instead of burning attempts replaying a stale one.
  void _resetIfPresignStale(Map<String, dynamic> job) {
    if ((job['step'] == 'putCloudinary' || job['step'] == 'confirm') &&
        presignStale(job)) {
      job['step'] = 'presign';
      job.remove('presigned');
      job.remove('presignedAt');
    }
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

  Future<_Step> _retryLater(
    Map<String, dynamic> job,
    int attempts,
    Duration? serverWait,
  ) async {
    var delay = const Duration(seconds: 5) * pow(2, attempts);
    if (serverWait != null && serverWait > delay) delay = serverWait;
    if (delay > _maxDelay) delay = _maxDelay;
    job['nextRetryAt'] = DateTime.now().add(delay).millisecondsSinceEpoch;
    await _store.upsert(_collection, job);
    Timer(delay, pump);
    return _Step.errored;
  }

  Future<void> _resumeJob(Map<String, dynamic> job) async {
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
