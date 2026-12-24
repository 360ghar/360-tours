import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../campaign_touch.dart';
import '../env.dart';
import 'api_exception.dart';

/// Session-expired state: `true` once the single 401 refresh has failed (the
/// session can no longer be refreshed and the user must sign in again), `false`
/// again after the next successful authenticated response. UI listens to show a
/// "Session expired" banner; the upload queue holds jobs in `waiting-auth`
/// instead of burning retry attempts.
final StreamController<bool> _authExpired = StreamController<bool>.broadcast();

/// The current state first, then every change. A listener that arrives after
/// the expiry (a screen opened later) still sees it.
Stream<bool> get authExpiredStream async* {
  yield _authExpiredSignaled;
  yield* _authExpired.stream;
}

bool _authExpiredSignaled = false;

/// Emit the session-expired signal at most once per expiry episode (reset by
/// the next successful authenticated response).
void _signalAuthExpired() {
  if (_authExpiredSignaled) return;
  _authExpiredSignaled = true;
  _authExpired.add(true);
}

final _ownerScope = Object();

/// Bind asynchronous work to the initiating user, including refresh replays.
/// A caller changing accounts during a network await cannot lend the next
/// account's JWT to the original operation.
Future<T> forApiOwner<T>(String owner, Future<T> Function() run) =>
    runZoned(run, zoneValues: {_ownerScope: owner});

/// Dio client for api.360ghar.com with the Supabase JWT attached.
/// The Supabase SDK refreshes sessions itself; on a 401 we force one refresh
/// and replay the request once.
Dio createApiClient({SupabaseClient? supabase}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: Env.apiBase,
      followRedirects: false,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
    ),
  );

  SupabaseClient? client() {
    if (supabase != null) return supabase;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null; // Supabase not initialized (tests, missing env)
    }
  }

  // Single-flight the 401 refresh: concurrent 401s share one in-flight
  // refreshSession() call instead of each triggering its own.
  final inflightRefresh = <String, Future<Session?>>{};

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final session = client()?.auth.currentSession;
        final owner =
            options.extra['owner'] ??
            Zone.current[_ownerScope] ??
            session?.user.id;
        if (owner != null && (owner != session?.user.id || owner == '')) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.cancel,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: 401,
              ),
            ),
          );
        }
        options.extra['owner'] = owner;
        final token = session?.accessToken;
        if (options.extra['measurement'] == true &&
            (token == null || session?.user.id != options.extra['account'])) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.cancel,
            ),
          );
        }
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onResponse: (response, handler) {
        final request = response.requestOptions;
        final owner = request.extra['owner'];
        if (owner != null && owner != client()?.auth.currentSession?.user.id) {
          // Never hand private data or a new storage ticket to a different
          // account. The queue can reconcile this response on the next sign-in.
          return handler.reject(
            DioException(
              requestOptions: request,
              type: DioExceptionType.cancel,
              response: Response<dynamic>(
                requestOptions: request,
                statusCode: 401,
              ),
            ),
          );
        }
        // A delayed measurement must not clear a foreground authentication failure.
        if (request.extra['measurement'] != true &&
            request.headers.containsKey('Authorization') &&
            _authExpiredSignaled) {
          _authExpiredSignaled = false;
          _authExpired.add(false);
        }
        handler.next(response);
      },
      onError: (error, handler) async {
        if (error.requestOptions.extra['measurement'] == true) {
          return handler.next(error);
        }
        final auth = client()?.auth;
        final owner = error.requestOptions.extra['owner'];
        final alreadyRetried = error.requestOptions.extra['retried'] == true;
        if (error.response?.statusCode == 401 &&
            auth != null &&
            owner is String &&
            auth.currentSession?.user.id == owner &&
            !alreadyRetried) {
          String? token;
          try {
            final refresh = inflightRefresh.putIfAbsent(owner, () async {
              try {
                return (await auth.refreshSession()).session;
              } finally {
                inflightRefresh.remove(owner);
              }
            });
            final fresh = await refresh;
            if ((fresh != null && fresh.user.id != owner) ||
                (auth.currentSession != null &&
                    auth.currentSession!.user.id != owner)) {
              return handler.next(error);
            }
            token = fresh?.accessToken;
          } catch (_) {
            if (auth.currentSession != null &&
                auth.currentSession!.user.id != owner) {
              return handler.next(error);
            }
            // Refresh failed (network or expired refresh token): the session
            // is dead. Signal once per expiry episode so the UI can prompt
            // re-auth and the queue can pause retrying.
            _signalAuthExpired();
            return handler.next(error);
          }
          if (token == null) {
            // refreshSession() resolved without a session/token: the refresh
            // token is gone. That is an expiry exactly like a thrown refresh.
            _signalAuthExpired();
            return handler.next(error);
          }
          // Only the refresh decides expiry. A failure of the replayed request
          // is its own error and goes to the caller unchanged.
          final opts = error.requestOptions
            ..headers['Authorization'] = 'Bearer $token'
            ..extra['retried'] = true;
          try {
            return handler.resolve(await dio.fetch<dynamic>(opts));
          } on DioException catch (replayError) {
            return handler.next(replayError);
          }
        }
        // The account was deactivated: no refresh brings it back. The router
        // and the queue follow the sign-out event.
        if (error.response?.statusCode == 403 &&
            auth != null &&
            auth.currentSession?.user.id == owner &&
            ApiException.fromDio(error).code == userInactiveCode) {
          try {
            await auth.signOut();
          } catch (e) {
            // The local session is gone; only the server call failed.
            debugPrint('createApiClient: sign-out call failed: ${e.runtimeType}');
          }
        }
        handler.next(error);
      },
    ),
  );

  return dio;
}

void reportCustomerSession(Dio dio, String? account) {
  if (!kReleaseMode ||
      !const bool.fromEnvironment('CUSTOMER_ANALYTICS', defaultValue: true)) {
    return;
  }
  final labels = CampaignTouch.session(account);
  if (account != null && labels != null) {
    unawaited(_recordCustomerSession(dio, account, labels));
  }
}

Future<void> _recordCustomerSession(
  Dio dio,
  String account,
  Map<String, String> labels,
) async {
  try {
    await dio.post<void>(
      '/customers/events',
      options: Options(extra: {'measurement': true, 'account': account}),
      data: {
        ...labels,
        'product': 'Tours',
        'kind': 'Session',
        'platform': kIsWeb
            ? 'web'
            : switch (defaultTargetPlatform) {
                TargetPlatform.android => 'android',
                TargetPlatform.iOS => 'ios',
                _ => 'other',
              },
      },
    );
  } on DioException {
    CampaignTouch.failed(labels);
    if (kDebugMode) debugPrint('Customer measurement unavailable');
  }
}
