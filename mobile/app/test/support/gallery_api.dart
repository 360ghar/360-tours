import 'dart:async';

import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/pipeline_result.dart';
import 'package:tours360/core/models/wire_enums.dart';

import '../fakes.dart';

class GalleryApi extends FakeBackendApi {
  GalleryApi() {
    answer = _answer;
  }
  final storage = FakeR2Transfer();
  final ticketData = <String, ({String type, int size})>{};
  final confirmed = <String>{};
  final rejects = <String, String>{};
  final errors = <String, String>{};
  final Map<String, String> remote = {};
  bool multipart = false, stale = false, badIndex = false, pending = false;
  bool failedAssembly = false, stalePrivacy = false, lostBatch = false;
  ApiException? assemblyError, storageError;
  final deniedUploads = <String, ApiException>{};
  FutureOr<void> Function(String method)? after;
  List<List<Object?>> sent(String method) => [
    for (final call in requests)
      if (call.method == method) call.args,
  ];

  TourDto tour() => const TourDto(
    id: 'tour',
    title: 'Tour',
    status: TourStatus.draft,
    visibility: TourVisibility.unlisted,
    shortCode: null,
  );

  UploadTicketDto ticket(String key) {
    final data = ticketData[key]!;
    final size = (data.size / 2).ceil();
    return UploadTicketDto(
      key: key,
      kind: TourUploadKind.panoOriginal,
      multipart: multipart,
      multipartUploadId: multipart ? 'mp-$key' : null,
      partSize: multipart ? size : null,
      url: multipart ? null : 'https://put.test/one?secret=abc',
      parts: [
        if (multipart)
          for (int i = 1; i <= 2; i++)
            UploadPartDto(i, 'https://put.test/part/$i?secret=abc'),
      ],
      expiresAt: DateTime.now().add(const Duration(minutes: 30)),
    );
  }

  AiJobDto task(
    String key, {
    bool assembly = false,
    AIJobStatus status = AIJobStatus.pending,
    String? error,
  }) => AiJobDto(
    id: assembly ? 'assembly' : 'job:$key',
    jobType: assembly ? AIJobType.generateTour : AIJobType.panoPreprocess,
    status: status,
    progress: 0,
    tourId: 'tour',
    sceneId: assembly ? null : remote[key],
    errorMessage: error,
  );

  SceneDto scene(String key, {bool ready = false}) => SceneDto(
    id: remote[key]!,
    tourId: 'tour',
    title: 'Room',
    orderIndex: remote.keys.toList().indexOf(key),
    originalKey: stale && ready ? 'replaced' : key,
    imageUrl: ready ? 'https://cdn.test/$key' : '',
    isProcessed: ready,
  );

  FromUploadsItemDto derive(FromUploadItemBody item, int index) {
    final key = item.key;
    if (!confirmed.contains(key)) throw StateError('Unconfirmed object');
    if (rejects[key] case final code?) {
      return FromUploadsItemDto(
        index: index,
        originalKey: key,
        errorCode: code,
      );
    }
    remote.putIfAbsent(key, () => 'scene-$key');
    if (!tourScenes.any((s) => s.id == remote[key])) tourScenes.add(scene(key));
    return FromUploadsItemDto(
      index: badIndex ? index + 1 : index,
      originalKey: key,
      scene: scene(key),
      job: task(key),
    );
  }

  Future<Object?> _answer(String method, List<Object?> args) async {
    final Object? value;
    switch (method) {
      case 'createUploadTour':
        value = tour();
      case 'createUploadTicket':
        final key = 'k-${ticketData.length}';
        ticketData[key] = (type: args[3] as String, size: args[4] as int);
        value = ticket(key);
      case 'refreshUpload':
        value = ticket((args[1] as UploadRefreshBody).key);
      case 'completeUpload':
        if (storageError case final error?) throw error;
        if (deniedUploads[args[1]] case final failure?) throw failure;
        final key = args[1] as String;
        final data = ticketData[key]!;
        if (!storage.singles.contains(key) && (args[3] as List).length != 2) {
          throw const ApiException(
            statusCode: 409,
            code: 'UPLOAD_NOT_IN_STORAGE',
            message: 'Missing',
          );
        }
        confirmed.add(key);
        value = UploadResultDto(
          key: key,
          kind: TourUploadKind.panoOriginal,
          sizeBytes: data.size,
          contentType: data.type,
        );
      case 'abortUpload':
        value = null;
      case 'scenesFromUploads':
        final items = args[1] as List<FromUploadItemBody>;
        value = [for (final (i, item) in items.indexed) derive(item, i)];
        if (lostBatch) {
          lostBatch = false;
          throw const ApiException(
            statusCode: 503,
            message: 'Lost after commit',
          );
        }
      case 'assembleTour':
        if (assemblyError case final e?) throw e;
        value = AiJobSnapshotDto(job: task('', assembly: true));
      default:
        throw StateError('Unexpected $method');
    }
    await after?.call(method);
    return value;
  }

  @override
  Future<AiJobSnapshotDto> getAiJob(String jobId) async {
    calls.add('poll:$jobId');
    if (jobId == 'assembly') {
      return AiJobSnapshotDto(
        job: task(
          '',
          assembly: true,
          status: failedAssembly ? AIJobStatus.failed : AIJobStatus.completed,
          error: failedAssembly ? 'ASSEMBLY_FAILED: private info' : null,
        ),
      );
    }
    final key = jobId.substring(4);
    if (pending) return AiJobSnapshotDto(job: task(key));
    if (errors[key] case final code?) {
      return AiJobSnapshotDto(
        job: task(
          key,
          status: AIJobStatus.failed,
          error: '$code: private info',
        ),
      );
    }
    tourScenes.removeWhere((s) => s.id == remote[key]);
    tourScenes.add(scene(key, ready: true));
    return AiJobSnapshotDto(
      job: task(key, status: AIJobStatus.completed),
      pipeline: PipelineResult(
        sceneId: remote[key]!,
        webUrl: 'https://cdn.test/$key',
        privacyChecked: !stalePrivacy,
      ),
    );
  }
}
