import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/upload/upload_step_rules.dart';

void main() {
  rulesAddedInPassA();
  group('resumeStep', () {
    test('an asset job with no recorded step starts at createTour', () {
      expect(resumeStep({'kind': 'asset'}), 'createTour');
    });

    test('a room job with no recorded step starts at presign', () {
      expect(resumeStep({'kind': 'room'}), 'presign');
    });

    // The duplicate-tour guard: a job that already created its tour must never
    // re-enter createTour, whatever step it stalled on.
    test('never returns createTour once a tourId exists', () {
      expect(
        resumeStep({'kind': 'asset', 'lastStep': 'createTour', 'tourId': 't1'}),
        'presign',
      );
    });

    test('rewinds to presign and drops a stored signature', () {
      final job = {
        'kind': 'asset',
        'lastStep': 'putCloudinary',
        'presigned': {'upload_id': 'u1'},
        'presignedAt': 123,
      };
      expect(resumeStep(job), 'presign');
      expect(job.containsKey('presigned'), isFalse);
      expect(job.containsKey('presignedAt'), isFalse);
    });

    test('later steps resume where they stalled', () {
      expect(resumeStep({'kind': 'asset', 'lastStep': 'publish'}), 'publish');
      expect(
        resumeStep({'kind': 'room', 'lastStep': 'createScene'}),
        'createScene',
      );
    });
  });

  group('isAuthExpired', () {
    Response<dynamic> response(int code) => Response(
          requestOptions: RequestOptions(path: '/x'),
          statusCode: code,
        );

    test('only a typed Dio 401 counts', () {
      expect(
        isAuthExpired(DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: response(401),
        )),
        isTrue,
      );
      expect(
        isAuthExpired(DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: response(500),
        )),
        isFalse,
      );
      // A transport failure with no response must not read as auth expiry.
      expect(
        isAuthExpired(DioException(requestOptions: RequestOptions(path: '/x'))),
        isFalse,
      );
      // A deactivated account keeps its jobs; another 403 does not hold them.
      expect(
        isAuthExpired(const ApiException(
            statusCode: 403, code: 'USER_INACTIVE', message: 'x')),
        isTrue,
      );
      expect(
        isAuthExpired(const ApiException(
            statusCode: 403, code: 'FORBIDDEN', message: 'x')),
        isFalse,
      );
      // Nor may a message that merely mentions 401.
      expect(isAuthExpired(StateError('status code of 401')), isFalse);
    });
  });

  test('no stored job creates a second tour or a second scene', () {
    const steps = [
      null, 'createTour', 'presign', 'putCloudinary', 'confirm',
      'createScene', 'publish', 'share',
    ];
    for (final kind in [null, 'asset', 'room']) {
      for (final step in steps) {
        // A room belongs to a tour that exists: it never holds createTour.
        if (kind == 'room' && step == 'createTour') continue;
        for (final tour in [null, 't1']) {
          for (final scene in [null, 's1']) {
            final job = <String, dynamic>{
              'kind': ?kind,
              'lastStep': ?step,
              'tourId': ?tour,
              'sceneId': ?scene,
              'presigned': {'signature': 'old'},
            };
            final next = resumeStep(job);
            final reason = '$kind $step tour=$tour scene=$scene -> $next';
            if (tour != null) {
              expect(next, isNot('createTour'), reason: reason);
            }
            if (scene != null) {
              expect(
                const {'createTour', 'presign', 'putCloudinary', 'confirm'},
                isNot(contains(next)),
                reason: reason,
              );
              // A room records its known scene in createScene.
              if (kind != 'room') {
                expect(next, isNot('createScene'), reason: reason);
              }
            }
            // An old upload ticket is never used again.
            expect(next, isNot(anyOf('putCloudinary', 'confirm')));
            if (next == 'presign' && step != 'presign' && step != null &&
                step != 'createTour') {
              expect(job, isNot(contains('presigned')), reason: reason);
            }
          }
        }
      }
    }
  });

  test('every status has one action, and an API 401 costs no attempt', () {
    for (var status = 100; status < 600; status++) {
      for (final storage in [false, true]) {
        final action = failureAction(
          ApiException(statusCode: status, message: 'x', fromStorage: storage),
        );
        final FailureAction expected;
        if (status == 401 && !storage) {
          expected = FailureAction.holdForAuth;
        } else if (storage && (status == 401 || status == 403)) {
          expected = FailureAction.retry;
        } else if (status >= 400 &&
            status < 500 &&
            status != 408 &&
            status != 429) {
          expected = FailureAction.fail;
        } else {
          expected = FailureAction.retry;
        }
        expect(action, expected, reason: '$status storage=$storage');
      }
    }
  });
}

void rulesAddedInPassA() {
  group('resumeStep with a scene id', () {
    test('never re-enters upload or createScene once a scene exists', () {
      for (final step in [
        'createTour',
        'presign',
        'putCloudinary',
        'confirm',
        'createScene',
      ]) {
        expect(
          resumeStep({
            'kind': 'asset',
            'lastStep': step,
            'tourId': 't1',
            'sceneId': 's1',
          }),
          'publish',
          reason: step,
        );
      }
    });

    test('a room with a scene id resumes at createScene to record it', () {
      expect(
        resumeStep({'kind': 'room', 'lastStep': 'presign', 'sceneId': 's1'}),
        'createScene',
      );
    });

    test('later steps are untouched', () {
      expect(
        resumeStep({'kind': 'asset', 'lastStep': 'uploadFrames', 'sceneId': 's'}),
        'uploadFrames',
      );
      expect(
        resumeStep({'kind': 'asset', 'lastStep': 'awaitStitch', 'sceneId': 's'}),
        'awaitStitch',
      );
    });
  });

  group('failureAction', () {
    ApiException status(int code, {bool fromStorage = false}) => ApiException(
        statusCode: code, message: 'x', fromStorage: fromStorage);

    test('401 from the API holds the job for sign-in', () {
      expect(failureAction(status(401)), FailureAction.holdForAuth);
      expect(isAuthExpired(status(401)), isTrue);
    });

    test('401 or 403 from storage is retried; it is not an expired session',
        () {
      for (final code in [401, 403]) {
        final e = status(code, fromStorage: true);
        expect(failureAction(e), FailureAction.retry, reason: '$code');
        expect(cloudFailureCode(e), isNull, reason: '$code');
        expect(isAuthExpired(e), isFalse, reason: '$code');
      }
    });

    test('4xx other than 408 and 429 is terminal', () {
      for (final code in [400, 403, 404, 409, 413, 422]) {
        expect(failureAction(status(code)), FailureAction.fail, reason: '$code');
      }
    });

    test('408, 429, 5xx and no response are retried', () {
      for (final code in [408, 429, 500, 502, 503]) {
        expect(failureAction(status(code)), FailureAction.retry,
            reason: '$code');
      }
      expect(failureAction(const ApiException(message: 'x', isNetwork: true)),
          FailureAction.retry);
      expect(failureAction(StateError('file missing')), FailureAction.retry);
    });

    test('a raw DioException still classifies by its status', () {
      DioException dio(int code) => DioException(
            requestOptions: RequestOptions(path: '/x'),
            response: Response(
                requestOptions: RequestOptions(path: '/x'), statusCode: code),
          );
      expect(failureAction(dio(401)), FailureAction.holdForAuth);
      expect(failureAction(dio(422)), FailureAction.fail);
      expect(failureAction(dio(500)), FailureAction.retry);
    });

    test('Retry-After is read from the exception', () {
      expect(
        serverRetryAfter(const ApiException(
            message: 'x', retryAfter: Duration(seconds: 30))),
        const Duration(seconds: 30),
      );
      expect(serverRetryAfter(StateError('x')), isNull);
    });
  });
}
