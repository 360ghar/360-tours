import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/api_dtos.dart';

import 'support.dart';

void main() {
  const code = 'long_opaque-example-0123456789ab';
  final link = {
    'id': 'L1',
    'code': code,
    'url': 'https://api.360ghar.com/v/$code',
    'created_at': '2026-01-01T00:00:00Z',
    'opens': 2,
    'revoked_at': null,
  };
  test(
    'recipient links use the same request UUID on replay and carry no contact',
    () async {
      final adapter = FakeAdapter(
        (o) => jsonBody(
          o.method == 'GET'
              ? {
                  'items': [link],
                  'has_more': false,
                  'limit': 100,
                  'next_cursor': null,
                }
              : o.method == 'POST'
              ? link
              : null,
        ),
      );
      final api = BackendApi(dioWith(adapter));
      const request = '22222222-2222-4222-8222-222222222222';
      for (var i = 0; i < 2; i++) {
        final item = await api.createRecipientLink('T', request);
        expect(item.url, link['url']);
        expect(adapter.requests.last.data, {'request_id': request});
      }
      expect((await api.recipientLinks('T')).single.opens, 2);
      await api.revokeRecipientLink('T', 'L1');
      expect(adapter.requests.last.path, '/tours/T/share-links/L1');
      expect(adapter.requests.last.method, 'DELETE');
    },
  );
  for (final field in [
    {'url': 'https://example.invalid/v/$code'},
    {'url': 'https://api.360ghar.com/v/$code?redirect=other'},
    {'revoked_at': '2026-01-02T00:00:00Z'},
    {'opens': -1},
  ]) {
    test('rejects stale or malformed response: $field', () async {
      final api = BackendApi(
        dioWith(FakeAdapter((_) => jsonBody({...link, ...field}))),
      );
      await expectLater(
        api.createRecipientLink('T', 'r'),
        throwsA(isA<ApiException>()),
      );
    });
  }
  test('owner tour moderation fails closed', () {
    for (final state in ['flagged', 'rejected', 'future']) {
      expect(
        TourDto.fromJson({
          'id': 'T',
          'title': 'Home',
          'status': 'published',
          'visibility': 'public',
          'moderation_status': state,
        }).restricted,
        isTrue,
      );
    }
  });
}
