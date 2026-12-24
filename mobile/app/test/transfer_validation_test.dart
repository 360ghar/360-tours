import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/env.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/pipeline_result.dart';
import 'package:tours360/core/models/recipient_link.dart';
import 'package:tours360/core/models/wire_enums.dart';

void main() {
  test('a successful stitch must provide its source key', () {
    for (final original in [null, '', '  ']) {
      expect(
        () => PipelineResult.parse(AIJobType.panoStitchV3, {
          'scene_id': 'scene',
          'passed': true,
          'original_key': original,
        }),
        throwsFormatException,
      );
    }
  });

  test('only the viewer’s 32-character consent codes are shareable', () {
    RecipientLink parse(String code) => RecipientLink.fromJson({
      'id': 'id',
      'code': code,
      'opens': 0,
      'url': '${Env.apiRoot}/v/$code',
      'created_at': '2026-01-01T00:00:00Z',
      'revoked_at': null,
    });
    expect(parse('a' * 32).opens, 0);
    for (final n in [7, 31, 33]) {
      expect(() => parse('a' * n), throwsFormatException);
    }
  });

  test('omitted optional defaults are valid only for a single PUT', () {
    const valid = {
      'key': 'key',
      'method': 'PUT',
      'kind': 'pano_original',
      'multipart': false,
      'expires_at': '2026-01-01T00:00:00Z',
      'url': 'https://storage.invalid/put',
    };
    final ticket = UploadTicketDto.fromJson(valid);
    expect(ticket.headers, isEmpty);
    expect(ticket.parts, isEmpty);
    expect(
      () => UploadTicketDto.fromJson({
        ...valid,
        'multipart': true,
        'part_size': 20,
        'multipart_upload_id': 'id',
      }),
      throwsFormatException,
    );
    expect(
      () => UploadTicketDto.fromJson({...valid, 'headers': 'bad'}),
      throwsFormatException,
    );
  });
}
