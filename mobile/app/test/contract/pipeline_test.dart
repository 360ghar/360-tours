import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/capture_session_dtos.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/wire_enums.dart';

import 'support.dart';

void main() {
  final sample = fixture('pipeline');
  final schemas = fixture('request_schemas');
  final tours = fixture('tours');
  final id = sample['created']['tour_id'] as String;
  final scene = sample['stitch']['job']['scene_id'] as String;
  final key = sample['single']['key'] as String;
  final pano = sample['multi']['key'] as String;
  late RequestOptions sent;
  late BackendApi api;
  Object? response;

  setUp(() {
    api = BackendApi(
      dioWith(
        FakeAdapter((request) {
          sent = request;
          return jsonBody(response);
        }),
      ),
    );
  });

  void expectCall(
    String path,
    String schema,
    Object expected, {
    String method = 'POST',
    String? receipt,
  }) {
    expect(sent.path, path);
    expect(sent.method, method);
    expect(sent.data, expected);
    expect(sent.headers['Idempotency-Key'], receipt);
    final spec = obj(schemas[schema]);
    expect(obj(spec['properties']).keys, containsAll(obj(sent.data).keys));
    expect(obj(sent.data).keys, containsAll(spec['required'] ?? const []));
  }

  test('capture sends only the measured mode, location and device', () async {
    response = sample['created'];
    final created = await api.createCaptureSession(
      const CaptureSessionCreateBody(
        title: 'Bedroom',
        mode: 'arkit_main',
        lens: 'wide',
        source: CaptureTrackingBackend.arkit,
        device: (
          platform: 'ios',
          model: 'Test',
          osVersion: null,
          appVersion: null,
        ),
        location: CaptureLocationBody(
          latitude: 28.45,
          longitude: 77.05,
          heading: 42,
        ),
      ),
      'once',
    );
    expectCall(
      '/capture-sessions',
      'CaptureSessionCreate',
      sample['create'],
      receipt: 'once',
    );
    final meta = obj(
      obj(schemas['CaptureSessionCreate'])[r'$defs'],
    )['CaptureSessionMeta'];
    expect(meta['required'], contains('capture_mode'));
    expect(
      obj(sent.data)['capture_meta']['capture_mode'],
      matches(meta['properties']['capture_mode']['pattern'] as String),
    );
    expect(created.tourId, id);
    expect(created.status, CaptureSessionStatus.draft);
    expect(created.createdTour, isTrue);
    final detail = sample['detail'];
    response = detail;
    final read = await api.getCaptureSession(created.id);
    expect(sent.method, 'GET');
    expect(sent.path, '/capture-sessions/session');
    expect(read.frames.single.r2Key, key);
    expect(read.frames.single.frameIndex, 0);
    response = sample['created'];
    await api.cancelCaptureSession('session');
    expect(sent.path, '/capture-sessions/session/cancel');
    expect(sent.method, 'POST');
  });

  test('v3 frame and replacement, completion exposes both job IDs', () async {
    response = sample['registered'];
    final frame = await api.addCaptureFrame(
      'session',
      CaptureFrameBody(
        roomId: 'room',
        roomLabel: 'Bedroom',
        frameIndex: 0,
        r2Key: key,
        metadata: const CaptureFrameMetadataBody(
          timestamp: 1.25,
          orientation: (w: 1, x: 0, y: 0, z: 0),
          position: (x: 1, y: 2, z: 3),
          trackingQuality: 'good',
          trackingBackend: CaptureTrackingBackend.arkit,
          intrinsics: (fx: 800, fy: 810, cx: 400, cy: 300),
          width: 800,
          height: 600,
          exposure: (duration: 0.01, iso: 100, locked: true),
          whiteBalance: (gains: [2, 1, 3], locked: false),
          target: (index: 0, yaw: 0, pitch: 0),
          heading: 42,
        ),
      ),
    );
    expectCall(
      '/capture-sessions/session/frames',
      'CaptureFrameCreate',
      sample['frame'],
    );
    expect(frame.waypointId, 'w0');
    expect(frame.sessionId, 'session');
    response = sample['completed'];
    final complete = await api.completeCaptureSession(
      'session',
      replace: [CaptureReplace('room', 'w0', scene)],
    );
    expectCall(
      '/capture-sessions/session/complete',
      'CaptureSessionComplete',
      sample['replace'],
    );
    final group = complete.processing!.items.single;
    expect(group.sceneId, scene);
    expect(group.jobId, 'stitch');
    expect(group.replaced, isTrue);
    expect(group.nextJobId, 'privacy');
  });

  test('tickets, renewal and ETags use the confirmed object key', () async {
    response = sample['single'];
    final ticket = await api.createUploadTicket(
      id,
      kind: TourUploadKind.captureFrame,
      filename: 'first.jpg',
      contentType: 'image/jpeg',
      sizeBytes: 12,
    );
    expect(ticket.headers['Content-Length'], '12');
    expectCall(
      '/tours/$id/uploads',
      'TourUploadCreate',
      sample['ticket_request'],
    );
    response = sample['stored'];
    final result = await api.completeUpload(id, key: ticket.key);
    expectCall('/tours/$id/uploads/complete', 'TourUploadComplete', {
      'key': key,
    });
    expect(result.sizeBytes, 12);
    final renewal = UploadRefreshBody(
      key: pano,
      multipartUploadId: 'multipart',
      contentType: 'image/jpeg',
      sizeBytes: 12,
    );
    response = sample['multi'];
    final multi = await api.refreshUpload(id, renewal);
    expectCall('/tours/$id/uploads/refresh', 'TourUploadRefresh', {
      'key': pano,
      'multipart_upload_id': 'multipart',
      'content_type': 'image/jpeg',
      'size_bytes': 12,
    });
    expect(multi.parts.last.number, 2);
    response = {...obj(sample['stored']), 'kind': 'pano_original', 'key': pano};
    await api.completeUpload(
      id,
      key: pano,
      multipartUploadId: 'multipart',
      parts: const [UploadPartEtag(1, '"a"'), UploadPartEtag(2, '"b"')],
    );
    expectCall('/tours/$id/uploads/complete', 'TourUploadComplete', {
      'key': pano,
      'multipart_upload_id': 'multipart',
      'parts': [
        {'part_number': 1, 'etag': '"a"'},
        {'part_number': 2, 'etag': '"b"'},
      ],
    });
    response = null;
    await api.abortUpload(id, key: pano, multipartUploadId: 'multipart');
    expectCall('/tours/$id/uploads/abort', 'TourUploadAbort', {
      'key': pano,
      'multipart_upload_id': 'multipart',
    });
  });

  test(
    'private draft, attachment errors, assembly receipt and unlisted link',
    () async {
      response = {...obj(tours['created']), 'source_mode': 'upload'};
      final draft = await api.createUploadTour(
        title: 'Rooms',
        idempotencyKey: 'new',
      );
      expectCall('/tours', 'TourCreate', {
        'title': 'Rooms',
        'visibility': 'unlisted',
        'source_mode': 'upload',
      }, receipt: 'new');
      expect(draft.sourceMode, TourSourceMode.upload);
      await api.setUnlisted(id);
      expectCall('/tours/$id', 'TourUpdate', {
        'visibility': 'unlisted',
      }, method: 'PATCH');
      response = sample['batch_response'];
      final items = await api.scenesFromUploads(id, [
        FromUploadItemBody(pano, filename: 'Dining.jpg'),
        const FromUploadItemBody('wrong'),
      ]);
      expectCall(
        '/tours/$id/scenes/from-uploads',
        'SceneBatchFromUpload',
        sample['batch'],
      );
      expect(items.first.scene!.imageUrl, '');
      expect(items.first.scene!.isProcessed, isFalse);
      expect(items.first.scene!.originalKey, pano);
      expect(items.first.job!.jobType, AIJobType.panoPreprocess);
      expect(items.last.errorCode, 'NOT_A_PANORAMA');
      final failed = SceneDto.fromJson(obj(sample['failed_scene']));
      expect(failed.vrUrl, isNull);
      expect(failed.originalKey, isNull);
      expect(failed.processingError, 'PRIVACY_UNAVAILABLE');
      response = sample['assembly'];
      final job = await api.assembleTour(id, const AssembleBody(), 'assembly');
      expectCall(
        '/ai/tours/$id/assemble',
        'TourAssembleRequest',
        sample['assemble'],
        receipt: 'assembly',
      );
      expect(job.job.jobType, AIJobType.generateTour);
    },
  );

  test(
    'v3, image and delivery responses stay distinct from legacy stitch',
    () async {
      response = sample['stitch'];
      final stitch = await api.getAiJob('stitch');
      expect(stitch.stitch, isNull);
      expect(stitch.pipeline!.nextJobId, 'privacy');
      expect(stitch.pipeline!.passed, isTrue);
      expect(stitch.pipeline!.originalKey, pano);
      expect(stitch.job.sceneId, scene);
      expect(stitch.job.tourId, id);
      response = sample['retry'];
      final retry = await api.preprocessScene(scene);
      expectCall('/scenes/$scene/preprocess', 'ScenePreprocessOptions', {});
      expect(retry.job.id, 'privacy');
      for (final k in ['preprocess', 'derive']) {
        response = sample[k];
        final job = await api.getAiJob('privacy');
        expect(job.pipeline!.sceneId, scene);
        expect(job.pipeline!.webUrl, 'https://cdn.test/web');
      }
    },
  );

  test('malformed shapes always raise FormatException', () {
    for (final parse in <void Function()>[
      () => CaptureSessionDto.fromJson({
        ...obj(sample['created']),
        'status': false,
      }),
      () => CaptureSessionDto.fromJson({
        ...obj(sample['created']),
        'processing': [],
      }),
      () => CaptureFrameDto.fromJson({
        ...obj(sample['registered']),
        'frame_index': 1.2,
      }),
      () => UploadTicketDto.fromJson({
        ...obj(sample['multi']),
        'parts': [1],
      }),
      () => UploadTicketDto.fromJson({
        ...obj(sample['single']),
        'headers': {'x': 4},
      }),
      () => UploadResultDto.fromJson({
        ...obj(sample['stored']),
        'size_bytes': false,
      }),
      () => SceneDto.fromJson({...obj(sample['failed_scene']), 'assets': true}),
      () => SceneDto.fromJson({
        ...obj(sample['failed_scene']),
        'image_url': null,
      }),
      () => FromUploadsItemDto.fromJson({
        'index': 0,
        'original_key': 'k',
        'scene': null,
      }),
      () => AiJobSnapshotDto.fromJson({
        ...obj(sample['stitch']),
        'result': {'passed': 'yes'},
      }),
    ]) {
      expect(parse, throwsFormatException);
    }
  });

  for (final code in [
    'INSTA360_EXPORT_REQUIRED',
    'NOT_A_PANORAMA',
    'CAPTURE_NOT_STITCHABLE',
    'SCENES_PROCESSING',
    'QUOTA_EXCEEDED',
  ]) {
    test('error envelope $code keeps codes and details', () async {
      final details = {
        'skipped': [
          {'reason': 'missing_pose'},
        ],
        'scene_ids': [scene],
      };
      final api = BackendApi(
        dioWith(
          FakeAdapter(
            (_) => jsonBody({
              'error': {
                'message': 'Cannot process',
                'code': code,
                'details': details,
              },
            }, status: 422),
          ),
        ),
      );
      await expectLater(
        api.completeCaptureSession('session'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.details, 'details', details),
        ),
      );
    });
  }
}
