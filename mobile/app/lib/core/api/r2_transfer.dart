import 'dart:io';

import 'package:dio/dio.dart';

import '../models/intake_dtos.dart';
import 'api_exception.dart';

/// Direct streaming transfers only. No JWT, cookies, redirects or URL logging.
class R2Transfer {
  R2Transfer({HttpClientAdapter? adapter}) {
    if (adapter != null) _storage.httpClientAdapter = adapter;
  }

  final _storage = Dio(
    BaseOptions(
      followRedirects: false,
      maxRedirects: 0,
      responseType: ResponseType.plain,
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(minutes: 10),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );

  Future<void> putSingle(
    UploadTicketDto ticket,
    File file, {
    void Function(double)? onProgress,
  }) async {
    await _put(
      ticket.url ?? '',
      file,
      0,
      await file.length(),
      ticket.headers,
      onProgress,
    );
  }

  Future<String> putPart(
    String partUrl,
    File file,
    int offset,
    int length, {
    Map<String, String> headers = const {},
    void Function(double)? onProgress,
  }) async {
    final response = await _put(
      partUrl,
      file,
      offset,
      length,
      headers,
      onProgress,
    );
    final tags = response.headers['etag'];
    if (tags == null ||
        tags.length != 1 ||
        tags.single.trim().isEmpty ||
        tags.single.length > 256) {
      throw const ApiException(
        code: 'MISSING_ETAG',
        fromStorage: true,
        message: 'Missing storage receipt.',
      );
    }
    return tags.single;
  }

  Future<Response<String>> _put(
    String url,
    File file,
    int offset,
    int length,
    Map<String, String> headers,
    void Function(double)? onProgress,
  ) async {
    final uri = Uri.tryParse(url);
    final values = {
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    };
    const invalid = ApiException(
      code: 'INVALID_TICKET',
      fromStorage: true,
      message: 'Invalid upload ticket.',
    );
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        offset < 0 ||
        length <= 0 ||
        offset + length > await file.length() ||
        values.length != headers.length ||
        values.keys.any(
          (key) =>
              !const {
                'content-type',
                'content-length',
                'content-md5',
              }.contains(key) &&
              !key.startsWith('x-amz-'),
        ) ||
        values.values.any((v) => v.contains('\r') || v.contains('\n')) ||
        (values.containsKey('content-length') &&
            values['content-length'] != length.toString())) {
      throw invalid;
    }
    values['content-length'] = length.toString();
    try {
      return await _storage.put<String>(
        url,
        data: file.openRead(offset, offset + length),
        options: Options(headers: values),
        onSendProgress: onProgress == null
            ? null
            : (sent, total) {
                if (total > 0) onProgress(sent / total);
              },
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e, fromStorage: true);
    }
  }
}
