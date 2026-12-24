part of 'backend_api.dart';

/// All calls here go through the same authenticated transport and parser as
/// the existing app. The separate storage client accepts no app credentials.
mixin _PipelineApi on _ApiTransport {
  Future<T> _post<T>(
    String route,
    WireObject body,
    T Function(WireObject) parse, {
    String? receipt,
  }) => _send(
    () => _dio.post<dynamic>(route, data: body, options: _idempotency(receipt)),
    (data) => parse(asJsonMap(data, 'pipeline')),
  );

  Future<CaptureSessionDto> createCaptureSession(
    CaptureSessionCreateBody body,
    String idempotencyKey,
  ) => _post(
    '/capture-sessions',
    body.toJson(),
    CaptureSessionDto.fromJson,
    receipt: idempotencyKey,
  );

  Future<CaptureSessionDto> getCaptureSession(String id) => _send(
    () => _dio.get<dynamic>('/capture-sessions/$id'),
    (data) =>
        CaptureSessionDto.fromJson(asJsonMap(data, 'capture'), detail: true),
  );

  Future<CaptureFrameDto> addCaptureFrame(
    String sessionId,
    CaptureFrameBody body,
  ) => _post(
    '/capture-sessions/$sessionId/frames',
    body.toJson(),
    CaptureFrameDto.fromJson,
  );

  Future<CaptureSessionDto> completeCaptureSession(
    String id, {
    List<CaptureReplace> replace = const [],
  }) => _post('/capture-sessions/$id/complete', {
    'replace': [for (final target in replace) target.toJson()],
  }, CaptureSessionDto.fromJson);

  Future<CaptureSessionDto> cancelCaptureSession(String id) =>
      _post('/capture-sessions/$id/cancel', {}, CaptureSessionDto.fromJson);

  Future<TourDto> createWorldDraft(String mode, String title, String key) =>
      _post(
        '/tours',
        {'title': title, 'visibility': 'unlisted', 'source_mode': mode},
        TourDto.fromJson,
        receipt: key,
      );

  Future<RoomPlanReview> parseRoomPlan(String id, String key, String flow) =>
      _post(
        '/tours/$id/plan-model/parse',
        {'source': 'roomplan', 'input_key': key, 'floor_index': 0},
        (data) => RoomPlanReview.read(data, id, confirmed: false),
        receipt: 'parse-$flow',
      );

  Future<RoomPlanReview> confirmRoomPlan(
    String id,
    String version,
    String flow,
  ) => _send(
    () => _dio.post<dynamic>(
      '/tours/$id/plan-model/confirm',
      queryParameters: {'floor_index': 0, 'expected_updated_at': version},
      options: _idempotency('confirm-$flow'),
    ),
    (data) => RoomPlanReview.read(asJsonMap(data, 'plan'), id, confirmed: true),
  );

  Future<({String world, String job})> buildWorld(
    String id,
    WireObject body,
    String key,
  ) => _post(
    '/tours/$id/builds',
    body,
    (data) =>
        (world: data.identifier('world_id'), job: data.identifier('job_id')),
    receipt: key,
  );

  bool _readyWorld(
    WireObject dto,
    String tour,
    String world,
    String job,
    String kind,
  ) {
    if (dto['id'] != tour) return false;
    final row = dto
        .field<List>('worlds')
        .whereType<WireObject>()
        .where((w) => w['id'] == world)
        .singleOrNull;
    return row != null &&
        row['tour_id'] == tour &&
        row['kind'] == kind &&
        row['status'] == 'ready' &&
        row['job_id'] == job &&
        (row.optional<String>('url') ?? '').isNotEmpty;
  }

  Future<bool> worldReady(String tour, String world, String job, String kind) =>
      _send(
        () => _dio.get<dynamic>('/tours/$tour'),
        (data) => _readyWorld(asJsonMap(data, 'tour'), tour, world, job, kind),
      );

  /// Anonymous projections omit user_id, moderation_status and job_id.
  /// A signed URL on an owner draft is not a public release.
  Future<TourDetailDto?> worldRelease(
    String tour,
    String world,
    String job,
    String kind,
  ) => _send(() => _dio.get<dynamic>('/tours/$tour'), (data) {
    final dto = asJsonMap(data, 'tour');
    if (dto['user_id'] is! int ||
        !const {'approved', 'none'}.contains(dto['moderation_status']) ||
        !_readyWorld(dto, tour, world, job, kind)) {
      return null;
    }
    final detail = TourDetailDto.fromJson(dto);
    if (detail.tour.status != TourStatus.published ||
        !const {
          TourVisibility.public,
          TourVisibility.unlisted,
        }.contains(detail.tour.visibility)) {
      return null;
    }
    return detail;
  });

  Future<TourDto> createUploadTour({
    required String title,
    required String idempotencyKey,
  }) => _post(
    '/tours',
    {
      'title': clampName(title),
      'visibility': TourVisibility.unlisted.wire,
      'source_mode': TourSourceMode.upload.wire,
    },
    TourDto.fromJson,
    receipt: idempotencyKey,
  );

  /// A private draft defaults to public on publish. Use only for a newly
  /// captured draft whose owner selected link sharing.
  Future<TourDto> setUnlisted(String tourId) => _send(
    () => _dio.patch<dynamic>(
      '/tours/$tourId',
      data: {'visibility': TourVisibility.unlisted.wire},
    ),
    (data) => TourDto.fromJson(asJsonMap(data, 'tour')),
  );

  Future<UploadTicketDto> createUploadTicket(
    String tourId, {
    required TourUploadKind kind,
    required String filename,
    required String contentType,
    required int sizeBytes,
  }) => _post('/tours/$tourId/uploads', {
    'kind': kind.wire,
    'filename': filename,
    'content_type': contentType,
    'size_bytes': sizeBytes,
  }, UploadTicketDto.fromJson);

  Future<UploadTicketDto> refreshUpload(
    String tourId,
    UploadRefreshBody body,
  ) => _post(
    '/tours/$tourId/uploads/refresh',
    body.toJson(),
    UploadTicketDto.fromJson,
  );

  Future<UploadResultDto> completeUpload(
    String tourId, {
    required String key,
    String? multipartUploadId,
    List<UploadPartEtag> parts = const [],
  }) => _post('/tours/$tourId/uploads/complete', {
    'key': key,
    'multipart_upload_id': ?multipartUploadId,
    if (parts.isNotEmpty) 'parts': [for (final part in parts) part.toJson()],
  }, UploadResultDto.fromJson);

  Future<void> abortUpload(
    String tourId, {
    required String key,
    String? multipartUploadId,
  }) => _sendVoid(
    () => _dio.post<dynamic>(
      '/tours/$tourId/uploads/abort',
      data: {'key': key, 'multipart_upload_id': ?multipartUploadId},
    ),
  );

  Future<List<FromUploadsItemDto>> scenesFromUploads(
    String tourId,
    List<FromUploadItemBody> items,
  ) => _post('/tours/$tourId/scenes/from-uploads', {
    'items': [for (final item in items) item.toJson()],
  }, (body) => body.objects('items', FromUploadsItemDto.fromJson));

  Future<AiJobSnapshotDto> assembleTour(
    String tourId,
    AssembleBody body,
    String idempotencyKey,
  ) => _post(
    '/ai/tours/$tourId/assemble',
    body.toJson(),
    AiJobSnapshotDto.fromJson,
    receipt: idempotencyKey,
  );

  Future<AiJobSnapshotDto> preprocessScene(String sceneId) =>
      _post('/scenes/$sceneId/preprocess', {}, AiJobSnapshotDto.fromJson);
}
