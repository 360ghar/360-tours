import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/wire_enums.dart';
import 'package:tours360/core/repositories/repositories.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';

import 'support/fake_pipeline.dart';

export 'support/fake_pipeline.dart' show FakeR2Transfer;

/// In-memory [LocalStore] — deterministic for widget tests (no disk IO).
/// Mirrors LocalStore's broadcast semantics: every write re-emits the full
/// list to watchers.
class InMemoryStore extends LocalStore {
  InMemoryStore() : super(Directory(''));

  final Map<String, List<Map<String, dynamic>>> _data = {};
  final Map<String, StreamController<List<Map<String, dynamic>>>>
      _controllers = {};

  /// Errors that reads of a collection throw, as a storage error would.
  final Map<String, Object> readErrors = {};

  @override
  Future<List<Map<String, dynamic>>> readAll(String collection) async {
    final error = readErrors[collection];
    if (error != null) throw error;
    return List.of(_data[collection] ?? const []);
  }

  final Map<String, Future<void>> _writes = {};

  Future<T> _write<T>(String collection, FutureOr<T> Function() apply) async {
    // A test hook simulates a different writer landing first. Let it finish
    // before taking the lock, since it can itself write this collection.
    final hook = beforeNextWrite.remove(collection);
    if (hook != null) await hook();
    final previous = _writes[collection];
    final done = Completer<void>();
    _writes[collection] = done.future;
    try {
      if (previous != null) await previous;
      return await apply();
    } finally {
      done.complete();
      if (identical(_writes[collection], done.future)) {
        _writes.remove(collection);
      }
    }
  }

  @override
  Future<void> writeAll(String collection, List<Map<String, dynamic>> items) =>
      _write(collection, () => _replace(collection, items));

  void _replace(String collection, List<Map<String, dynamic>> items) {
    _data[collection] = List.of(items);
    _controllers[collection]?.add(List.of(items));
  }

  /// Upserts for which this returns true throw, as a failed write (or a
  /// process kill before the write) would.
  bool Function(String collection, Map<String, dynamic> item)? refuseUpsert;

  /// Runs once at the start of the next write of a collection, before that
  /// write reads the stored items: the write of another task (an upload
  /// step) that lands between a caller's read and its write.
  final Map<String, Future<void> Function()> beforeNextWrite = {};

  @override
  Future<void> upsert(String collection, Map<String, dynamic> item) {
    return _write(collection, () {
      if (refuseUpsert?.call(collection, item) ?? false) {
        throw const FileSystemException('write refused');
      }
      final items = List<Map<String, dynamic>>.of(_data[collection] ?? const []);
      final i = items.indexWhere((e) => e['id'] == item['id']);
      if (i >= 0) {
        items[i] = item;
      } else {
        items.add(item);
      }
      _replace(collection, items);
    });
  }

  /// One step, as [LocalStore.update]: nothing runs between the read and
  /// the write.
  @override
  Future<Map<String, dynamic>> update(
    String collection,
    String id,
    Map<String, dynamic> Function(Map<String, dynamic>? current) change,
  ) {
    return _write(collection, () async {
      final items = await readAll(collection);
      final i = items.indexWhere((e) => e['id'] == id);
      final written = change(i >= 0 ? items[i] : null);
      if (refuseUpsert?.call(collection, written) ?? false) {
        throw const FileSystemException('write refused');
      }
      if (i >= 0) {
        items[i] = written;
      } else {
        items.add(written);
      }
      _replace(collection, items);
      return written;
    });
  }

  @override
  Future<void> deleteWhere(
    String collection,
    bool Function(Map<String, dynamic> row) matches,
  ) {
    return _write(collection, () async {
      final current = await readAll(collection);
      final kept = current.where((row) => !matches(row)).toList();
      if (kept.length != current.length) _replace(collection, kept);
    });
  }

  /// Deletes for which this returns true throw, as a failed write would.
  bool Function(String collection, String id)? refuseDelete;

  @override
  Future<void> delete(String collection, String id) {
    return _write(collection, () {
      if (refuseDelete?.call(collection, id) ?? false) {
        throw const FileSystemException('delete refused');
      }
      final items = List<Map<String, dynamic>>.of(_data[collection] ?? const []);
      items.removeWhere((e) => e['id'] == id);
      _replace(collection, items);
    });
  }

  @override
  Stream<List<Map<String, dynamic>>> watch(String collection) {
    final controller =
        _controllers.putIfAbsent(collection, StreamController.broadcast);
    late final StreamController<List<Map<String, dynamic>>> seeded;
    StreamSubscription<List<Map<String, dynamic>>>? sub;
    seeded = StreamController<List<Map<String, dynamic>>>(
      onListen: () async {
        seeded.add(List.of(_data[collection] ?? const []));
        sub = controller.stream.listen(seeded.add);
      },
      onCancel: () {
        sub?.cancel();
        sub = null;
      },
    );
    return seeded.stream;
  }
}

/// In-memory asset repository backed by [InMemoryStore]. Extends
/// [LocalAssetRepository] so the concrete methods (room-job watch, 3D job
/// persistence, room retry) are available to screens under test.
class FakeAssetRepository extends LocalAssetRepository {
  FakeAssetRepository() : super(InMemoryStore());
}

/// Minimal auth repository. Screens under test only read `currentUser`
/// (assetProvider skips the tick stream when null). [events] feeds
/// `authStateChanges()` (no events when null); the router stays on
/// `/splash` until the first event, so a router test passes one.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.user, this._events});

  AppUser? user;
  final Stream<AppUser?>? _events;

  @override
  AppUser? get currentUser => user;

  @override
  Stream<AppUser?> authStateChanges() => _events ?? const Stream.empty();

  @override
  Future<AppUser> signInWithEmail(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<AppUser> signUpWithEmail(String email, String password) =>
      throw UnimplementedError();

  @override
  Future<AppUser> signInWithApple() => throw UnimplementedError();

  @override
  Future<AppUser> signInWithGoogle() => throw UnimplementedError();

  /// Number of [signOut] calls.
  int signOutCalls = 0;

  /// Thrown by [signOut] when set (after the call is counted).
  Object? signOutError;

  @override
  Future<void> signOut() async {
    signOutCalls++;
    final error = signOutError;
    if (error != null) throw error;
  }
}

/// Scriptable [BackendApi]: records every call and answers with typed DTOs.
/// Set the public fields to make a call fail or answer differently.
class FakeBackendApi extends BackendApi with FakePipeline {
  FakeBackendApi() : super(Dio());

  @override
  final calls = <String>[];
  final folderTypes = <StorageFolderType>[];

  /// `Idempotency-Key` of each create call, in call order.
  final tourKeys = <String?>[];
  final tourPropertyIds = <int?>[];
  final sceneKeys = <String?>[];

  /// Unpublishing retains this code even though the tour is a draft.
  String? draftShareCode;

  /// Scenes `getTour` reports (the lookup after a lost create response).
  final tourScenes = <SceneDto>[];

  /// Statuses `getAiJob` returns in order. The last one repeats.
  final jobStatuses = <AIJobStatus>[AIJobStatus.completed];
  String? jobError;

  int _scenesCreated = 0;

  /// Hotspots `getHotspots` returns, for any scene.
  final hotspotList = <HotspotDto>[];

  /// Floor plans `getFloorPlans` returns, for any tour. `generateFloorPlan`
  /// appends the plan it answers with, so a refetch sees the new row.
  final floorPlanList = <FloorPlanDto>[];

  /// Plan `generateFloorPlan` answers with; null uses a canned AI-estimated one.
  FloorPlanDto? generatedFloorPlan;

  /// Thrown (once) by `generateFloorPlan`.
  Object? generateFloorPlanError;

  /// Thrown (once) by `updateHotspot`, `createHotspot` and `deleteHotspot`.
  Object? updateError;
  Object? createError;
  Object? deleteError;

  /// `updateHotspot` answers with no target, as the server does for a hotspot
  /// that is not a navigation hotspot.
  bool updateDropsTarget = false;

  bool failPublishOnce = false;
  bool failWithAuth = false;
  bool failScene = false;

  /// Thrown by `createTour`, `createScene` or `uploadToCloudinary` when set.
  Object? tourError;
  Object? sceneError;
  Object? uploadError;

  /// Thrown by `deleteMyAccount` when set (after the call is recorded).
  Object? deleteAccountError;

  /// Completes `deleteMyAccount` when set; the call waits for it.
  Completer<void>? deleteAccountGate;

  @override
  Future<void> deleteMyAccount() async {
    calls.add('deleteMyAccount');
    final gate = deleteAccountGate;
    if (gate != null) await gate.future;
    final error = deleteAccountError;
    if (error != null) throw error;
  }

  @override
  Future<void> deleteTour(String tourId) async {
    calls.add('deleteTour:$tourId');
  }

  @override
  Future<TourDto> createTour({
    required String title,
    String? description,
    int? propertyId,
    String? idempotencyKey,
  }) async {
    tourKeys.add(idempotencyKey);
    tourPropertyIds.add(propertyId);
    if (failWithAuth) throw const ApiException(statusCode: 401, message: 'no');
    final error = tourError;
    if (error != null) throw error;
    calls.add('createTour');
    return TourDto(
      id: 'tour-1',
      title: title,
      status: TourStatus.draft,
      visibility: TourVisibility.unlisted,
      shortCode: null,
      propertyId: propertyId,
    );
  }

  @override
  Future<PresignedUploadDto> createPresignedUpload({
    required String filename,
    required StorageFolderType folderType,
    required String tourId,
    required int fileSize,
    String? sceneId,
  }) async {
    calls.add('presign');
    folderTypes.add(folderType);
    return const PresignedUploadDto(
      uploadId: 'up-1',
      signedUrl: 'https://cloudinary.example/upload',
      signature: 'sig',
      apiKey: 'key',
      timestamp: 1,
      publicId: 'pid',
      path: 'p',
      publicUrl: 'https://res.cloudinary.example/pano.jpg',
    );
  }

  @override
  Future<void> uploadToCloudinary({
    required PresignedUploadDto presigned,
    required File file,
    void Function(double fraction)? onProgress,
  }) async {
    final error = uploadError;
    if (error != null) {
      uploadError = null;
      throw error;
    }
    calls.add('putCloudinary');
  }

  @override
  Future<UploadConfirmDto> confirmUpload(String uploadId) async {
    calls.add('confirm:$uploadId');
    return const UploadConfirmDto(
      mediaId: 'm-1',
      fileUrl: 'https://res.cloudinary.example/pano.jpg',
      uploadStatus: UploadStatus.complete,
    );
  }

  @override
  Future<TourDetailDto> getTour(String tourId) async {
    calls.add('getTour');
    return TourDetailDto(
      tour: TourDto(
        id: tourId,
        title: 't',
        status: TourStatus.draft,
        visibility: TourVisibility.unlisted,
        shortCode: draftShareCode,
      ),
      mainSceneId: tourScenes.isEmpty ? null : tourScenes.first.id,
      scenes: List.of(tourScenes),
      floorPlans: const [],
    );
  }

  @override
  Future<SceneDto> createScene({
    required String tourId,
    required String imageUrl,
    String? title,
    String? idempotencyKey,
  }) async {
    sceneKeys.add(idempotencyKey);
    if (failScene) throw Exception('scene boom');
    final error = sceneError;
    if (error != null) {
      sceneError = null;
      throw error;
    }
    calls.add('createScene:$tourId');
    return SceneDto(
      id: 'scene-${++_scenesCreated}',
      tourId: tourId,
      title: title,
      imageUrl: imageUrl,
      orderIndex: 0,
    );
  }

  @override
  Future<TourDto> publishTour(String tourId) async {
    if (failPublishOnce) {
      failPublishOnce = false;
      throw const ApiException(statusCode: 500, message: 'publish boom');
    }
    calls.add('publish:$tourId');
    return TourDto(
      id: tourId,
      title: 't',
      status: TourStatus.published,
      visibility: TourVisibility.unlisted,
      shortCode: 'abc12',
    );
  }

  @override
  Future<AiJobSnapshotDto> requestCloudStitch({
    required String sceneId,
    required List<String> frameUrls,
  }) async {
    calls.add('requestStitch:$sceneId:${frameUrls.length}');
    return const AiJobSnapshotDto(
      job: AiJobDto(
        id: 'job-1',
        jobType: AIJobType.panoramaStitch,
        status: AIJobStatus.pending,
        progress: 0,
        errorMessage: null,
      ),
    );
  }

  @override
  Future<AiJobSnapshotDto> getAiJob(String jobId) async {
    calls.add('getAiJob');
    final status =
        jobStatuses.length > 1 ? jobStatuses.removeAt(0) : jobStatuses.first;
    return AiJobSnapshotDto(
      job: AiJobDto(
        id: jobId,
        jobType: AIJobType.panoramaStitch,
        status: status,
        progress: 0,
        errorMessage: status == AIJobStatus.failed ? jobError : null,
      ),
    );
  }

  @override
  Future<List<HotspotDto>> getHotspots(String sceneId) async {
    calls.add('getHotspots:$sceneId');
    return List.of(hotspotList);
  }

  @override
  Future<HotspotDto> createHotspot({
    required String sceneId,
    required double yaw,
    required double pitch,
    required String targetSceneId,
    String? title,
  }) async {
    final error = createError;
    if (error != null) {
      createError = null;
      throw error;
    }
    calls.add('createHotspot:$sceneId:$targetSceneId');
    return HotspotDto(
      id: 'h-new',
      sceneId: sceneId,
      type: HotspotType.navigation,
      title: title,
      yawDeg: yaw,
      pitchDeg: pitch,
      targetSceneId: targetSceneId,
      isActive: true,
    );
  }

  @override
  Future<HotspotDto> updateHotspot(
    String hotspotId, {
    required String targetSceneId,
    String? title,
  }) async {
    final error = updateError;
    if (error != null) {
      updateError = null;
      throw error;
    }
    calls.add('updateHotspot:$hotspotId:$targetSceneId');
    return HotspotDto(
      id: hotspotId,
      sceneId: 'scene-main',
      type: HotspotType.navigation,
      title: title,
      yawDeg: 10,
      pitchDeg: 0,
      targetSceneId: updateDropsTarget ? null : targetSceneId,
      isActive: true,
    );
  }

  @override
  Future<void> deleteHotspot(String hotspotId) async {
    final error = deleteError;
    if (error != null) {
      deleteError = null;
      throw error;
    }
    calls.add('deleteHotspot:$hotspotId');
  }

  @override
  Future<List<FloorPlanDto>> getFloorPlans(String tourId) async {
    calls.add('getFloorPlans:$tourId');
    return List.of(floorPlanList);
  }

  @override
  Future<FloorPlanDto> generateFloorPlan(String tourId) async {
    final error = generateFloorPlanError;
    if (error != null) {
      generateFloorPlanError = null;
      throw error;
    }
    calls.add('generateFloorPlan:$tourId');
    final plan = generatedFloorPlan ??
        const FloorPlanDto(
          id: 'fp-generated',
          tourId: 'tour-1',
          name: 'Estimated layout (AI)',
          imageUrl: 'https://cdn.example.com/estimated.png',
          floorNumber: 1,
          markers: [
            FloorPlanMarkerDto(
                sceneId: 'scene-main', x: 30, y: 40, label: 'Living room'),
          ],
        );
    // The API replaces the previous AI-estimated plan instead of adding one.
    floorPlanList.removeWhere((p) => p.name == plan.name);
    floorPlanList.add(plan);
    return plan;
  }
}
