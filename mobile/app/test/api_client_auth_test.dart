import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Headers;
import 'package:tours360/core/api/api_client.dart';

Session _session(String token, {String user = 'u1'}) => Session(
  accessToken: token,
  tokenType: 'bearer',
  user: User(
    id: user,
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  ),
);

class _Auth extends Fake implements GoTrueClient {
  _Auth(this.onRefresh);

  final Future<AuthResponse> Function() onRefresh;
  var _token = 'old';
  var user = 'u1';
  var signOuts = 0;

  @override
  Session? get currentSession =>
      signOuts > 0 ? null : _session(_token, user: user);

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOuts++;
  }

  /// Like the SDK: a successful refresh makes the new token the current one.
  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    final response = await onRefresh();
    final fresh = response.session?.accessToken;
    if (fresh != null) _token = fresh;
    return response;
  }
}

class _Supabase extends Fake implements SupabaseClient {
  _Supabase(this._auth);

  final _Auth _auth;

  @override
  GoTrueClient get auth => _auth;
}

/// Answers by token: the stale one gets 401, the fresh one gets [freshStatus].
class _Adapter implements HttpClientAdapter {
  _Adapter({this.freshStatus = 200, this.freshBody = '{}', this.beforeResponse});
  final String freshBody;
  final void Function()? beforeResponse;

  final int freshStatus;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final fresh = options.headers['Authorization'] == 'Bearer new';
    final status = fresh ? freshStatus : 401;
    beforeResponse?.call();
    return ResponseBody.fromString(
      fresh ? freshBody : '{}',
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }
}

void main() {
  Dio client({
    required Future<AuthResponse> Function() onRefresh,
    int freshStatus = 200,
  }) {
    final dio = createApiClient(supabase: _Supabase(_Auth(onRefresh)));
    dio.httpClientAdapter = _Adapter(freshStatus: freshStatus);
    return dio;
  }

  Future<bool> expired() => authExpiredStream.first;

  // A healthy authenticated response clears the state between tests.
  setUp(() async {
    final ok = client(
      onRefresh: () async => AuthResponse(session: _session('new')),
    );
    await ok.get<dynamic>('/ping');
  });

  test(
    'measurement cannot borrow credentials or refresh the session',
    () async {
      var refreshes = 0;
      final dio = client(
        onRefresh: () async {
          refreshes++;
          return AuthResponse(session: _session('new'));
        },
      );
      Future<void> record(String owner) => dio.post<void>(
        '/customers/events',
        options: Options(extra: {'measurement': true, 'account': owner}),
      );
      await expectLater(
        record('other'),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'cancel',
            DioExceptionType.cancel,
          ),
        ),
      );
      await expectLater(
        record('u1'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(refreshes, 0);
      expect(await expired(), isFalse);
    },
  );

  test('a successful measurement does not clear foreground expiry', () async {
    final dio = client(onRefresh: () async => throw StateError('expired'));
    await expectLater(dio.get<dynamic>('/ping'), throwsA(isA<DioException>()));
    expect(await expired(), isTrue);
    final auth = _Auth(() async => throw StateError('unexpected refresh'))
      .._token = 'new';
    final other = createApiClient(supabase: _Supabase(auth))
      ..httpClientAdapter = _Adapter();
    await other.post<void>(
      '/customers/events',
      options: Options(extra: {'measurement': true, 'account': 'u1'}),
    );
    expect(await expired(), isTrue);
  });

  test('a successful response from a previous account is withheld', () async {
    final auth = _Auth(() async => throw StateError('unexpected'))
      .._token = 'new';
    final dio = createApiClient(supabase: _Supabase(auth));
    dio.httpClientAdapter = _Adapter(beforeResponse: () => auth.user = 'other');
    await expectLater(
      forApiOwner('u1', () => dio.get<dynamic>('/tours')),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.data,
          'private data',
          isNull,
        ),
      ),
    );
  });

  test(
    'an owner-scoped request cannot use a new account or refresh into it',
    () async {
      var refreshes = 0;
      final dio = client(
        onRefresh: () async {
          refreshes++;
          return AuthResponse(session: _session('new', user: 'other'));
        },
      );
      await expectLater(
        forApiOwner('other', () => dio.get<dynamic>('/tours')),
        throwsA(isA<DioException>()),
      );
      expect(refreshes, 0);
      await expectLater(
        forApiOwner('u1', () => dio.get<dynamic>('/tours')),
        throwsA(isA<DioException>()),
      );
      expect(refreshes, 1);
    },
  );

  test(
    'a refresh that throws signals expiry and the caller sees the 401',
    () async {
      final dio = client(onRefresh: () async => throw StateError('no network'));
      await expectLater(
        dio.get<dynamic>('/tours'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(await expired(), isTrue);
    },
  );

  test('a refresh with no session signals expiry', () async {
    final dio = client(onRefresh: () async => AuthResponse());
    await expectLater(dio.get<dynamic>('/tours'), throwsA(isA<DioException>()));
    expect(await expired(), isTrue);
  });

  test(
    'a failed replay does not signal expiry and reaches the caller',
    () async {
      final dio = client(
        onRefresh: () async => AuthResponse(session: _session('new')),
        freshStatus: 500,
      );
      await expectLater(
        dio.get<dynamic>('/tours'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            500,
          ),
        ),
      );
      expect(await expired(), isFalse);
    },
  );

  test('a deactivated account is signed out, another 403 is not', () async {
    for (final (code, signOuts) in [('FORBIDDEN', 0), ('USER_INACTIVE', 1)]) {
      final auth = _Auth(() async => AuthResponse(session: _session('new')));
      final dio = createApiClient(supabase: _Supabase(auth))
        ..httpClientAdapter = _Adapter(
          freshStatus: 403,
          freshBody: '{"error": {"code": "$code", "message": "no"}}',
        );
      await expectLater(
        dio.get<dynamic>('/tours'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            403,
          ),
        ),
      );
      expect(auth.signOuts, signOuts, reason: code);
    }
  });

  test(
    'the stream yields the current state first, then false on recovery',
    () async {
      final failing = client(onRefresh: () async => throw StateError('x'));
      await expectLater(
        failing.get<dynamic>('/a'),
        throwsA(isA<DioException>()),
      );

      final seen = <bool>[];
      final sub = authExpiredStream.listen(seen.add);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [true], reason: 'a late listener still sees the expiry');

      final healthy = client(
        onRefresh: () async => AuthResponse(session: _session('new')),
      );
      await healthy.get<dynamic>('/b'); // 401, refresh, replay 200
      await Future<void>.delayed(Duration.zero);
      expect(seen, [true, false]);
      await sub.cancel();
    },
  );
}
