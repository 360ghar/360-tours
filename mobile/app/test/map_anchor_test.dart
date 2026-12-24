import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/map_anchor_store.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/map_anchor.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';

import 'support/fake_pano_capture.dart';
import 'support/guided_capture_harness.dart';

Quat north(HeadingFrame frame, {double pitch = 0}) {
  final enu = Quat.axisAngle([1, 0, 0], 90 + pitch);
  return frame == HeadingFrame.magneticEnu
      ? enu
      : Quat.axisAngle([0, 0, 1], -90) * enu;
}

MapAnchorMsg sample({double at = 99.8, double error = 9, double pitch = 0}) {
  final q = north(HeadingFrame.magneticEnu, pitch: pitch);
  return MapAnchorMsg(
    latitude: 27,
    longitude: 75,
    altitudeM: 30,
    accuracyM: 9,
    qw: q.w,
    qx: q.x,
    qy: q.y,
    qz: q.z,
    attitudeTimestampS: at,
    headingFrame: HeadingFrameMsg.magneticEnu,
    declinationDeg: 2,
    headingAccuracyDeg: error,
  );
}

MapAnchor readAnchor(GuidedHarness h) => MapAnchor.fromJson(
  jsonDecode(File('${h.s.sessionDir}/map_anchor.json').readAsStringSync())
      as Map<String, dynamic>,
);

void main() {
  for (final frame in HeadingFrame.values) {
    test(
      'north, east, declination, tilt and invalid attitude in ${frame.name}',
      () {
        final n = north(frame);
        final e = Quat.axisAngle([0, 0, 1], -90) * n;
        expect(cameraBearingDeg(n, frame), closeTo(0, 1e-6));
        expect(cameraBearingDeg(e, frame), closeTo(90, 1e-6));
        expect(cameraBearingDeg(n, frame, declinationDeg: 2), closeTo(2, 1e-6));
        expect(cameraBearingDeg(north(frame, pitch: 70), frame), isNull);
        expect(cameraBearingDeg(north(frame, pitch: -70), frame), isNull);
        expect(
          cameraBearingDeg(const Quat(w: 0, x: 0, y: 0, z: 0), frame),
          isNull,
        );
        expect(cameraBearingDeg(n, frame, declinationDeg: double.nan), isNull);
      },
    );
  }

  test('signed origin correction wraps in both directions', () {
    expect(
      headingAtYawOrigin(
        bearingDeg: 359,
        rawYawAtReadDeg: 179,
        yawOriginRawDeg: -179,
      ),
      1,
    );
    expect(
      headingAtYawOrigin(
        bearingDeg: 1,
        rawYawAtReadDeg: -179,
        yawOriginRawDeg: 179,
      ),
      359,
    );
    expect(
      headingAtYawOrigin(
        bearingDeg: 1,
        rawYawAtReadDeg: double.nan,
        yawOriginRawDeg: 0,
      ),
      isNull,
    );
  });

  test('sidecar schema, optional fields and validation', () {
    final full = MapAnchor(
      latitude: 27,
      longitude: 75,
      altitudeM: -5,
      accuracyM: 8,
      headingDeg: 3,
      headingAccuracyDeg: 10,
      headingFrame: HeadingFrame.trueNorthNwu,
      readAt: DateTime.utc(2026, 12, 1),
    );
    final json = full.toJson();
    expect(json['schema'], 'tours360.map-anchor/1');
    expect(json['heading_frame'], 'true_north_nwu');
    expect(json['read_at'], '2026-12-01T00:00:00.000Z');
    expect(MapAnchor.fromJson(json).toJson(), json);
    for (final override in [
      {'schema': 'v2'},
      {'heading_frame': 'unsupported'},
      {'heading_deg': 360},
      {'latitude': 91},
      {'longitude': null},
      {'accuracy_m': -1},
      {'read_at': 'invalid'},
    ]) {
      expect(
        () => MapAnchor.fromJson({...json, ...override}),
        throwsFormatException,
      );
    }
    final empty = MapAnchor(readAt: DateTime.utc(2026)).toJson();
    expect(MapAnchor.fromJson(empty).toJson(), empty);
  });

  group('guided session', () {
    late GuidedHarness h;
    setUp(() => h = GuidedHarness());
    tearDown(() => h.dispose());

    test('captures one fix before AR, pairs stable yaw and never re-reads on resume', () async {
      var prompts = 0;
      h.c.requestLocation = () async {
        prompts++;
        return true;
      };
      h.api.onAnchor = (request) async {
        expect(h.api.started, isEmpty);
        expect(request.wantLocation, isTrue);
        expect(request.timeoutMs, inInclusiveRange(100, 5000));
        return sample();
      };
      await h.start();
      expect(readAnchor(h).latitude, 27);
      expect(readAnchor(h).longitude, 75);
      expect(readAnchor(h).headingDeg, isNull);
      await h.holdOn(h.s.currentTarget!);
      final anchor = readAnchor(h);
      expect(anchor.headingDeg, closeTo(2, 1e-6));
      expect(anchor.headingAccuracyDeg, 9);
      expect(anchor.headingFrame, HeadingFrame.magneticEnu);
      await h.relaunch();
      await h.c.resume();
      expect(h.api.anchorCalls, hasLength(1));
      expect(prompts, 1);
      expect(readAnchor(h).toJson(), anchor.toJson());
    });

    test(
      'denial still opens camera and strips even an unexpected fix',
      () async {
        h.c.requestLocation = () async => false;
        h.api.onAnchor = (_) async => sample();
        await h.start();
        expect(h.s.phase, GuidedPhase.aiming);
        expect(h.api.anchorCalls.single.wantLocation, isFalse);
        final anchor = readAnchor(h);
        expect(anchor.latitude, isNull);
        expect(anchor.longitude, isNull);
        expect(anchor.accuracyM, isNull);
        expect(anchor.altitudeM, isNull);
      },
    );

    test('a failed sensor never blocks capture', () async {
      h.api.onAnchor = (_) async => throw TimeoutException('late');
      await h.start();
      expect(h.s.phase, GuidedPhase.aiming);
      expect(readAnchor(h).headingDeg, isNull);
    });

    for (final (reason, msg) in [
      ('stale', sample(at: 93)),
      ('future', sample(at: 102)),
      ('unreliable', sample(error: 95)),
      ('tilted', sample(pitch: 70)),
      ('no declination', sample()..declinationDeg = null),
    ]) {
      test('discards a $reason heading independently of location', () async {
        h.c.requestLocation = () async => true;
        h.api.onAnchor = (_) async => msg;
        await h.start();
        await h.holdOn(h.s.currentTarget!);
        expect(readAnchor(h).latitude, 27);
        expect(readAnchor(h).headingDeg, isNull);
      });
    }

    test('turning through startup does not attach an old bearing', () async {
      h.c.requestLocation = () async => true;
      h.api.onAnchor = (_) async => sample();
      await h.start();
      await h.dwell(0, 0, count: 1);
      await h.wobble();
      await h.holdOn(h.s.currentTarget!);
      expect(readAnchor(h).headingDeg, isNull);
    });

    test(
      'a fresh camera session cannot reuse an old unsaved heading',
      () async {
        h.c.requestLocation = () async => true;
        h.api.onAnchor = (_) async => sample();
        await h.start();
        await h.dwell(0, 0, count: 3);
        expect(h.s.frames, isEmpty);
        await h.c.suspend();
        await h.c.resume();
        await h.holdOn(h.s.currentTarget!);
        expect(h.api.anchorCalls, hasLength(1));
        expect(readAnchor(h).latitude, 27);
        expect(readAnchor(h).headingDeg, isNull);
      },
    );

    test('an existing sidecar skips permission and sensor reads', () async {
      await h.start();
      final before = readAnchor(h);
      final files = CaptureSidecars(h.captures, h.s.sessionDir!);
      var requested = false;
      await files.readOnce(
        capture: fakePanoCapture(h.api, h.feed),
        requestLocation: () async {
          requested = true;
          return true;
        },
        current: () => true,
      );
      expect(h.api.anchorCalls, hasLength(1));
      expect(requested, isFalse);
      expect(readAnchor(h).toJson(), before.toJson());
    });

    test('a malformed fix does not reach disk', () async {
      h.c.requestLocation = () async => true;
      h.api.onAnchor = (_) async => sample()..latitude = double.nan;
      await h.start();
      expect(readAnchor(h).latitude, isNull);
      expect(readAnchor(h).longitude, isNull);
      expect(readAnchor(h).altitudeM, isNull);
      expect(readAnchor(h).accuracyM, isNull);
    });

    for (final discard in [true, false]) {
      test(
        'late fix after ${discard ? "discard" : "sign out"} cannot write or start AR',
        () async {
          final pending = Completer<MapAnchorMsg>();
          final reading = Completer<void>();
          h.c.requestLocation = () async => true;
          h.api.onAnchor = (_) {
            reading.complete();
            return pending.future;
          };
          final start = h.c.start(CaptureMode.precise);
          await reading.future;
          final cancel = discard ? h.c.discard() : h.auth.signOut();
          // FakeAuthRepository counts signOut calls without mutating user.
          if (!discard) h.auth.user = null;
          pending.complete(sample());
          await Future.wait([start, cancel]);
          expect(h.api.started, isEmpty);
          expect(await h.sessions.loadGuided(), isNull);
          if (h.captures.existsSync()) expect(h.captures.listSync(), isEmpty);
          if (discard) expect(h.s.phase, GuidedPhase.idle);
        },
      );
    }
  });

  for (final platform in ['ios', 'android']) {
    test('Quick $platform saves lens, pose source and original yaw', () async {
      final android = platform == 'android';
      final h = GuidedHarness(
        mode: CaptureMode.quick,
        intrinsics: smallUltraWideK()
          ..sensorOrientationDeg = android ? 270 : null,
        capability: android ? fakeAndroidCapability(270) : null,
      );
      addTearDown(h.dispose);
      await h.start();
      await h.shootAll();
      await h.c.acceptResults();
      final record = (await h.sessions.loadGuided())!;
      final id = await h.c.save('Map', harnessUser.id, defaultName: 'room');
      expect(id, isNotNull);
      final owner = File('${record.sessionDir}/cloud_owner.json');
      expect(jsonDecode(owner.readAsStringSync()), {
        'schema': 'tours360.capture-owner/1',
        'owner_id': harnessUser.id,
        'session_id': record.sessionId,
        'parent_id': null,
        'share_by_link': true,
      });
      final file = File('${record.sessionDir}/cloud_meta.json');
      expect(jsonDecode(file.readAsStringSync()), {
        'schema': 'tours360.capture-cloud/1',
        'app_mode': 'quick',
        'log_mode': 'motion_ultrawide',
        'lens': 'ultra_wide',
        'pose_source': android ? 'game_rotation_vector' : 'coremotion',
        'yaw_origin_raw_deg': record.yawOriginRawDeg,
        'target_count': record.plan.length,
      });
    });
  }

  test(
    'cloud metadata failure keeps the session and does not enqueue',
    () async {
      final h = GuidedHarness();
      addTearDown(h.dispose);
      await h.start();
      await h.shootAll();
      await h.c.acceptResults();
      final record = (await h.sessions.loadGuided())!;
      final blocked = Directory('${record.sessionDir}/cloud_meta.json')
        ..createSync();
      expect(
        await h.c.save('Map', harnessUser.id, defaultName: 'room'),
        isNull,
      );
      expect(h.s.error, GuidedError.saveFailed);
      expect((await h.sessions.loadGuided())!.sessionId, record.sessionId);
      expect(h.enqueued, isEmpty);
      blocked.deleteSync();
      expect(
        await h.c.save('Map', harnessUser.id, defaultName: 'room'),
        isNotNull,
      );
      final json = jsonDecode(File(blocked.path).readAsStringSync());
      expect(json['app_mode'], 'precise');
      expect(json['lens'], 'wide');
      expect(json['pose_source'], 'arkit');
      expect(json['log_mode'], 'arkit_main');
      expect(json['yaw_origin_raw_deg'], record.yawOriginRawDeg);
    },
  );
}
