import 'dart:async';

import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/capture_session_dtos.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/pipeline_result.dart';
import 'package:tours360/core/models/wire_enums.dart';

import '../fakes.dart';

class CloudApi extends FakeBackendApi {
  CloudApi() {
    answer = _answer;
  }
  final receipts = <String, String>{};
  final registered = <String, List<CaptureFrameDto>>{};
  final confirmed = <String>{};
  final storage = FakeR2Transfer();
  String? stitchFailure, imageFailure, forcedImage;
  bool processing = false, derive = false, privacyChecked = true;
  FutureOr<void> Function(String step)? after;
  ApiException? completeError;
  String newSceneId = 'scene';
  String session = '', scene = '', room = '';
  bool existing = false, replace = false;
  int uploads = 0;

  List<List<Object?>> sent(String method) => [
    for (final call in requests)
      if (call.method == method) call.args,
  ];

  TourDto tour(String id) => TourDto(
    id: id,
    title: 'Tour',
    status: TourStatus.draft,
    visibility: TourVisibility.unlisted,
    shortCode: null,
  );

  CaptureSessionDto _state({bool done = false}) => CaptureSessionDto(
    id: session,
    tourId: 'tour',
    status: done
        ? CaptureSessionStatus.processing
        : CaptureSessionStatus.capturing,
    createdTour: !existing,
    frames: registered[session] ?? [],
    processing: done
        ? CaptureProcessingDto([
            CaptureProcessingItemDto(
              roomId: room,
              waypointId: 'w0',
              sceneId: scene,
              jobId: 'stitch-$session',
              frameCount: 2,
              replaced: replace,
              status: AIJobStatus.pending,
            ),
          ])
        : null,
  );

  Future<Object?> _answer(String method, List<Object?> args) async {
    final Object? result;
    switch (method) {
      case 'createCaptureSession':
        existing = (args[0] as CaptureSessionCreateBody).tourId != null;
        session = receipts.putIfAbsent(
          args[1] as String,
          () => 'cs-${receipts.length}',
        );
        registered.putIfAbsent(session, () => []);
        result = _state();
      case 'getCaptureSession':
        result = _state();
      case 'createUploadTicket':
        result = UploadTicketDto(
          key: 'k-${uploads++}',
          kind: TourUploadKind.captureFrame,
          multipart: false,
          url: 'https://storage.test/put?signature=private',
          expiresAt: DateTime.now().add(const Duration(minutes: 15)),
        );
      case 'completeUpload':
        final key = args[1] as String;
        if (!storage.singles.contains(key)) {
          throw const ApiException(
            statusCode: 409,
            code: 'UPLOAD_NOT_IN_STORAGE',
            message: 'missing',
          );
        }
        confirmed.add(key);
        result = UploadResultDto(
          key: key,
          kind: TourUploadKind.captureFrame,
          sizeBytes: 4,
          contentType: 'image/jpeg',
        );
      case 'addCaptureFrame':
        final body = args[1] as CaptureFrameBody;
        room = body.roomId;
        if (!confirmed.contains(body.r2Key)) {
          throw StateError('Unconfirmed key');
        }
        final frame = CaptureFrameDto(
          id: 'id-${body.frameIndex}',
          sessionId: session,
          roomId: room,
          waypointId: body.waypointId,
          frameIndex: body.frameIndex,
          r2Key: body.r2Key,
        );
        registered[session]!.add(frame);
        result = frame;
      case 'completeCaptureSession':
        if (completeError case final e?) throw e;
        final targets = args[1] as List<CaptureReplace>;
        replace = targets.isNotEmpty;
        scene = targets.firstOrNull?.sceneId ?? newSceneId;
        if (!tourScenes.any((s) => s.id == scene)) tourScenes.add(empty(scene));
        result = _state(done: true);
      case 'preprocessScene':
        result = job(
          'retry-image',
          AIJobType.panoPreprocess,
          status: AIJobStatus.pending,
        );
      case 'setUnlisted':
        result = tour('tour');
      case 'abortUpload':
        result = null;
      default:
        throw StateError('Unexpected $method');
    }
    await after?.call(method);
    return result;
  }

  SceneDto empty(String id) => SceneDto(
    id: id,
    tourId: 'tour',
    title: 'Room',
    imageUrl: '',
    orderIndex: 0,
  );

  AiJobSnapshotDto job(
    String id,
    AIJobType type, {
    AIJobStatus status = AIJobStatus.completed,
    String? error,
    PipelineResult? result,
  }) => AiJobSnapshotDto(
    job: AiJobDto(
      id: id,
      jobType: type,
      status: status,
      progress: 0,
      errorMessage: error,
      sceneId: scene,
      tourId: 'tour',
    ),
    pipeline: result,
  );

  @override
  Future<AiJobSnapshotDto> getAiJob(String jobId) async {
    calls.add('job:$jobId');
    final stitch = jobId.startsWith('stitch-');
    final type = stitch
        ? AIJobType.panoStitchV3
        : derive
        ? AIJobType.panoDerive
        : AIJobType.panoPreprocess;
    if (processing) return job(jobId, type, status: AIJobStatus.processing);
    final error = stitch ? stitchFailure : imageFailure;
    if (error != null) {
      return job(
        jobId,
        type,
        status: AIJobStatus.failed,
        error: '$error: private detail',
      );
    }
    if (stitch) {
      return job(
        jobId,
        type,
        result: PipelineResult(
          sceneId: scene,
          passed: true,
          originalKey: 'original',
          nextJobId: 'delivery',
          nextJobType: derive ? AIJobType.panoDerive : AIJobType.panoPreprocess,
        ),
      );
    }
    tourScenes.removeWhere((s) => s.id == scene);
    tourScenes.add(
      SceneDto(
        id: scene,
        tourId: 'tour',
        title: 'Room',
        imageUrl: forcedImage ?? 'https://cdn.test/web',
        isProcessed: true,
        originalKey: 'original',
        orderIndex: 1,
      ),
    );
    return job(
      jobId,
      type,
      result: PipelineResult(
        sceneId: scene,
        webUrl: 'https://cdn.test/web',
        privacyChecked: derive ? null : privacyChecked,
      ),
    );
  }
}
