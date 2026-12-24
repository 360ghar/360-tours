import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/api/r2_transfer.dart';
import 'package:tours360/core/models/intake_dtos.dart';

import 'support.dart';

class _Storage implements HttpClientAdapter {
  final sent = <RequestOptions>[];
  final bytes = <int>[];
  String? etag = '"abcd"';
  int status = 200;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancelFuture,
  ) async {
    sent.add(options);
    await body!.forEach(bytes.addAll);
    return jsonBody(
      {
        'error': {'message': options.uri.toString(), 'code': 'leak'},
      },
      status: status,
      headers: {
        if (etag != null) 'etag': [etag!],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final sample = fixture('pipeline');
  final ticket = UploadTicketDto.fromJson(obj(sample['single']));
  final part = UploadTicketDto.fromJson(obj(sample['multi'])).parts.last;
  late _Storage storage;
  late R2Transfer r2;
  late File file;
  setUp(() async {
    storage = _Storage();
    r2 = R2Transfer(adapter: storage);
    final dir = await Directory.systemTemp.createTemp('tour-r2');
    addTearDown(() => dir.delete(recursive: true));
    file = await File('${dir.path}/first.jpg')
        .writeAsBytes(List.generate(12, (i) => i));
  });

  test(
    'bare PUT sends ticket headers only, with correct length and bytes',
    () async {
      await r2.putSingle(ticket, file);
      final sent = storage.sent.single;
      expect(sent.method, 'PUT');
      expect(sent.followRedirects, isFalse);
      expect(
        sent.headers.keys.map((s) => s.toLowerCase()),
        isNot(contains('authorization')),
      );
      expect(sent.contentType, 'image/jpeg');
      expect(sent.headers[Headers.contentLengthHeader].toString(), '12');
      expect(storage.bytes, List.generate(12, (i) => i));
    },
  );

  test(
    'part upload slices the original exactly and retains a quoted ETag',
    () async {
      expect(await r2.putPart(part.url, file, 7, 5), '"abcd"');
      expect(storage.bytes, [7, 8, 9, 10, 11]);
      expect(
        storage.sent.single.headers[Headers.contentLengthHeader].toString(),
        '5',
      );
      storage.etag = null;
      await expectLater(
        r2.putPart(part.url, file, 7, 5),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'MISSING_ETAG')
              .having((e) => e.fromStorage, 'storage', isTrue),
        ),
      );
    },
  );

  for (final status in [302, 401, 403, 500]) {
    test('storage $status redacts the presigned URI and body', () async {
      storage.status = status;
      await expectLater(
        r2.putSingle(ticket, file),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'status', status)
              .having((e) => e.fromStorage, 'storage', isTrue)
              .having(
                (e) => e.toString(),
                'message',
                isNot(contains('signature')),
              )
              .having((e) => e.code, 'code', isNot('leak')),
        ),
      );
      expect(storage.sent, hasLength(1));
    });
  }

  test(
    'rejects an insecure or header-injecting ticket before reading any bytes',
    () async {
      for (final extra in [
        {'url': 'http://storage.test/file'},
        {
          'headers': {'Authorization': 'bad'},
        },
        {
          'headers': {'Content-Length': '42'},
        },
      ]) {
        await expectLater(() async {
          final invalid = UploadTicketDto.fromJson({
            ...obj(sample['single']),
            ...extra,
          });
          await r2.putSingle(invalid, file);
        }, throwsA(anyOf(isFormatException, isA<ApiException>())));
      }
      expect(storage.sent, isEmpty);
    },
  );
}
