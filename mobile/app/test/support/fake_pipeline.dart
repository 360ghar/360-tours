import 'dart:async';
import 'dart:io';

import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/api/r2_transfer.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/capture_session_dtos.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/wire_enums.dart';

/// Scripted responses only. An unplanned call must never reach a real host.
mixin FakePipeline on BackendApi {
  List<String> get calls;
  final requests = <({String method, List<Object?> args})>[];
  FutureOr<Object?> Function(String, List<Object?>)? answer;
  Future<T> _dispatch<T>(String method, List<Object?> args) async {
    calls.add(method);
    requests.add((method: method, args: args));
    if (answer == null) throw StateError('Unexpected $method');
    return (await answer!(method, args)) as T;
  }

  @override
  Future<CaptureSessionDto> createCaptureSession(
    CaptureSessionCreateBody body,
    String idempotencyKey,
  ) => _dispatch('createCaptureSession', [body, idempotencyKey]);
  @override
  Future<CaptureSessionDto> getCaptureSession(String id) =>
      _dispatch('getCaptureSession', [id]);
  @override
  Future<CaptureFrameDto> addCaptureFrame(
    String sessionId,
    CaptureFrameBody body,
  ) => _dispatch('addCaptureFrame', [sessionId, body]);
  @override
  Future<CaptureSessionDto> completeCaptureSession(
    String id, {
    List<CaptureReplace> replace = const [],
  }) => _dispatch('completeCaptureSession', [id, replace]);
  @override
  Future<CaptureSessionDto> cancelCaptureSession(String id) =>
      _dispatch('cancelCaptureSession', [id]);
  @override
  Future<TourDto> createUploadTour({
    required String title,
    required String idempotencyKey,
  }) => _dispatch('createUploadTour', [title, idempotencyKey]);
  @override
  Future<TourDto> setUnlisted(String tourId) =>
      _dispatch('setUnlisted', [tourId]);
  @override
  Future<UploadTicketDto> createUploadTicket(
    String tourId, {
    required TourUploadKind kind,
    required String filename,
    required String contentType,
    required int sizeBytes,
  }) => _dispatch('createUploadTicket', [
    tourId,
    kind,
    filename,
    contentType,
    sizeBytes,
  ]);
  @override
  Future<UploadTicketDto> refreshUpload(
    String tourId,
    UploadRefreshBody body,
  ) => _dispatch('refreshUpload', [tourId, body]);
  @override
  Future<UploadResultDto> completeUpload(
    String tourId, {
    required String key,
    String? multipartUploadId,
    List<UploadPartEtag> parts = const [],
  }) => _dispatch('completeUpload', [tourId, key, multipartUploadId, parts]);
  @override
  Future<void> abortUpload(
    String tourId, {
    required String key,
    String? multipartUploadId,
  }) => _dispatch('abortUpload', [tourId, key, multipartUploadId]);
  @override
  Future<List<FromUploadsItemDto>> scenesFromUploads(
    String tourId,
    List<FromUploadItemBody> items,
  ) => _dispatch('scenesFromUploads', [tourId, items]);
  @override
  Future<AiJobSnapshotDto> assembleTour(
    String tourId,
    AssembleBody body,
    String idempotencyKey,
  ) => _dispatch('assembleTour', [tourId, body, idempotencyKey]);
  @override
  Future<AiJobSnapshotDto> preprocessScene(String sceneId) =>
      _dispatch('preprocessScene', [sceneId]);
}

class FakeR2Transfer implements R2Transfer {
  final singles = <String>[];
  final parts = <({int offset, int length})>[];
  Future<void> Function(File)? onPut;
  @override
  Future<void> putSingle(
    UploadTicketDto ticket,
    File file, {
    void Function(double)? onProgress,
  }) async {
    singles.add(ticket.key);
    await onPut?.call(file);
  }

  @override
  Future<String> putPart(
    String partUrl,
    File file,
    int offset,
    int length, {
    Map<String, String> headers = const {},
    void Function(double)? onProgress,
  }) async {
    parts.add((offset: offset, length: length));
    await onPut?.call(file);
    return '"tag-$offset"';
  }
}
