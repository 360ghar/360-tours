import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/frame_quality.dart';
import 'package:tours360/features/capture/domain/guided_session.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';
import 'package:tours360/features/capture/presentation/guided_frames.dart';
import 'package:tours360/features/capture/presentation/guided_resume.dart';

import 'support/fake_pano_capture.dart';
import 'support/guided_capture_harness.dart';
import 'support/pose_replay.dart';

/// Guided session recovery (ExecPlan `ws1-m1-1-capture-ux.md`, Validation
/// C2): the launch check and its kill window, resume with a re-anchor,
/// discard, and the phase-aware app lifecycle. Fake plugin, no camera.

/// The capture point of the first session (world 1), metres.
const a1 = [0.3, 1.2, -0.4];

/// The new session's world: turned 40° in yaw and moved.
const worldTurnDeg = 40.0;
const worldShift = [-1.0, 0.1, 2.0];

/// A world-1 position in the coordinates of the new session.
List<double> inNewWorld(List<double> p) {
  final r = rotateYawVec(p, worldTurnDeg);
  return [r[0] + worldShift[0], r[1] + worldShift[1], r[2] + worldShift[2]];
}

CaptureLog readLog(String sessionDir) =>
    decodeCaptureLog(File('$sessionDir/session.json').readAsStringSync());

/// Turns quickly away and back at [position], so the shutter needs a new
/// hold and the pivot window stays at the capture point.
Future<void> wobbleAt(GuidedHarness h, List<double> position) async {
  for (final yaw in [40.0, 80.0, 40.0]) {
    await h.feedPose(h.poseAt(yaw, 0, position: position));
  }
}

/// Starts, anchors the capture point at [position] and shoots [n] targets.
Future<void> startAndShoot(
  GuidedHarness h,
  int n, {
  List<double> position = a1,
  String? intoAssetId,
}) async {
  await h.start(intoAssetId: intoAssetId);
  // Level poses above target 0 set the yaw origin and fill the window.
  await h.dwell(0, 20, count: 12, position: position);
  for (var i = 0; i < n; i++) {
    final before = h.s.frames.length;
    await h.holdOn(h.s.currentTarget!, maxPoses: 40, position: position);
    expect(h.s.frames, hasLength(before + 1), reason: 'shot ${i + 1}');
    await wobbleAt(h, position);
  }
}

/// Points at the stored frame of the re-anchor target and holds still.
Future<void> holdOnStoredFrame(
  GuidedHarness h, {
  List<double> position = a1,
  int count = 12,
}) async {
  final t = h.s.plan!.targets[h.s.reanchorTarget!];
  await h.dwell(t.yawDeg, t.pitchDeg, count: count, position: position);
}

Future<void> lifecycle(GuidedHarness h, AppLifecycleState s) async {
  h.c.handleLifecycle(s);
  await h.c.lifecycleDone;
  await h.settle();
}

void main() {
  late GuidedHarness h;

  tearDown(() => h.dispose());

  Future<void> loseSession() async {
    h.feed.addError(
      PlatformException(code: PanoCaptureException.captureFailed),
    );
    await Future<void>.delayed(Duration.zero);
  }

  test('a relaunched session rejects a different camera grid and retains its frames', () async {
    h = GuidedHarness();
    await startAndShoot(h, 2);
    await h.relaunch();
    h.api.intrinsics = smallMainK()..width = 640;
    await h.c.resume();
    expect(h.s.phase, GuidedPhase.error);
    expect(h.api.running, isFalse);
    expect(h.s.resumeOffer!.frameCount, 2);
    expect(await h.sessions.loadGuided(), isNotNull);
  });

  for (final orientation in [90, 270]) {
    test(
      'Android $orientation handles loss on open, restart, and re-anchor',
      () async {
        h = GuidedHarness(
          mode: CaptureMode.quick,
          capability: fakeAndroidCapability(orientation),
          intrinsics: smallUltraWideK()..sensorOrientationDeg = orientation,
        );
        await h.start();
        await loseSession();
        await h.c.lifecycleDone;
        expect(h.s.phase, GuidedPhase.suspended);
        expect(h.api.running, isFalse);
        await h.c.resume();
        expect(h.s.phase, GuidedPhase.aiming);
        await h.holdOn(h.s.currentTarget!);
        expect(h.s.frames, hasLength(1));
        await loseSession();
        await h.c.lifecycleDone;
        expect(h.s.phase, GuidedPhase.suspended);
        expect(h.api.running, isFalse);
        await h.c.resume();
        expect(h.s.phase, GuidedPhase.reanchor);
        await loseSession();
        await h.c.lifecycleDone;
        expect(h.s.phase, GuidedPhase.suspended);
        await h.relaunch();
        expect(h.s.resumeOffer, isNotNull);
        h.yawOffsetDeg += worldTurnDeg;
        await h.c.resume();
        expect(h.s.phase, GuidedPhase.reanchor);
        await loseSession();
        await h.c.lifecycleDone;
        expect(h.s.phase, GuidedPhase.suspended);
        await h.c.resume();
        await holdOnStoredFrame(h);
        expect(h.c.confirmReanchor(), isTrue);
        expect(h.s.targetIndex, 1);
        await h.wobble();
        await h.holdOn(h.s.currentTarget!);
        expect(h.s.frames, hasLength(2));
        for (final config in h.api.started) {
          expect(config.poseSource, PoseSourceMsg.gameRotationVector);
        }
      },
    );
  }

  test(
    'terminal pose failure waits for an in-flight shutter before stop',
    () async {
      final gate = Completer<FrameQuality>();
      var checking = false;
      h = GuidedHarness(
        evaluate: (_) {
          checking = true;
          return gate.future;
        },
      );
      await h.start();
      final t = h.s.currentTarget!;
      for (var i = 0; i < 40 && !checking; i++) {
        h.feed.add(h.poseAt(t.yawDeg, t.pitchDeg));
        await Future<void>.delayed(Duration.zero);
      }
      expect(checking, isTrue);
      await loseSession();
      expect(h.s.phase, GuidedPhase.suspended);
      expect(h.api.running, isTrue);
      final restarting = h.c.resume();
      gate.complete(goodQuality);
      await restarting;
      await h.settle();
      expect(h.s.frames, hasLength(1));
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.api.stopCalls, 1);
    },
  );

  group('launch check', () {
    test(
      'a second account cannot see or replace an interrupted session',
      () async {
        h = GuidedHarness();
        await startAndShoot(h, 1);
        final saved = h.s.sessionDir!;
        h.auth.user = const AppUser(id: 'other', email: 'other@example.com');
        await h.relaunch();
        expect(h.s.resumeOffer, isNull);
        await h.start();
        expect(h.s.phase, GuidedPhase.aiming);
        expect(h.s.sessionDir, isNot(saved));
        await h.c.discard();
        expect(File('$saved/session.json').existsSync(), isTrue);
        h.auth.user = harnessUser;
        await h.relaunch();
        expect(h.s.resumeOffer?.record.sessionDir, saved);
      },
    );

    test(
      'an ownerless interrupted session is never offered or overwritten',
      () async {
        h = GuidedHarness();
        await startAndShoot(h, 1);
        final dir = h.s.sessionDir!;
        final old = (await h.store.readAll('capture_sessions')).single;
        await h.store.writeAll('capture_sessions', [
          {...old, 'id': 'active_guided'}..remove('ownerId'),
        ]);
        await h.relaunch();
        expect(h.s.resumeOffer, isNull);
        await h.start();
        await h.c.discard();
        expect(File('$dir/session.json').existsSync(), isTrue);
        expect(
          (await h.store.readAll('capture_sessions')).single['sessionDir'],
          dir,
        );
      },
    );

    test(
      'account change between offer and resume or discard never grants access',
      () async {
        h = GuidedHarness();
        await startAndShoot(h, 1);
        final saved = h.s.sessionDir!;
        await h.relaunch();
        h.auth.user = const AppUser(id: 'other', email: 'other@example.com');
        await h.c.resume();
        expect(h.api.running, isFalse);
        await h.c.discard();
        expect(File('$saved/session.json').existsSync(), isTrue);
        expect(await h.store.readAll('capture_sessions'), hasLength(1));
      },
    );

    test('no record: no offer, no error', () async {
      h = GuidedHarness();
      await h.c.resumeCheck;
      expect(h.s.resumeChecked, isTrue);
      expect(h.s.resumeOffer, isNull);
      expect(h.s.phase, GuidedPhase.idle);
      expect(h.s.error, isNull);
    });

    test('a kill after frames offers the session; start waits', () async {
      h = GuidedHarness();
      await startAndShoot(h, 3);
      final dir = h.s.sessionDir!;
      await h.relaunch();

      final offer = h.s.resumeOffer!;
      expect(offer.record.sessionDir, dir);
      expect(offer.mode, CaptureMode.precise);
      expect(offer.frameCount, 3);
      expect(offer.total, 25);
      expect(h.s.phase, GuidedPhase.idle);
      expect(h.s.error, isNull);
      // No new session while the offer waits.
      await h.c.start(CaptureMode.precise);
      expect(h.api.started, hasLength(1));
      expect(h.s.resumeOffer, isNotNull);
    });

    test('a kill during a session.json write keeps the session '
        'resumable', () async {
      h = GuidedHarness();
      await startAndShoot(h, 3);
      final dir = h.s.sessionDir!;
      // The write of a fourth frame stopped half way: the temporary file is
      // cut short, and the rename that replaces session.json never ran.
      File('$dir/session.json.9.tmp').writeAsStringSync('{"version": 1, "fr');
      await h.relaunch();

      final offer = h.s.resumeOffer!;
      expect(offer.frameCount, 3);
      expect(h.s.error, isNull);
      expect(readLog(dir).frames, hasLength(3));
    });

    test('an unreadable record is cleared and the user is told', () async {
      h = GuidedHarness();
      await h.c.resumeCheck;
      await h.store.upsert('capture_sessions', {
        'id': 'active_guided',
        'ownerId': harnessUser.id,
        'mode': 'precise',
        'plan': 'not a plan',
      });
      await h.relaunch();
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.resumeUnavailable);
      expect(h.s.resumeOffer, isNull);
      expect(await h.store.readAll('capture_sessions'), isEmpty);
    });

    test('a failed check tells the user, not "no session" '
        '(review F11)', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      h.store.readErrors['capture_sessions'] = const FileSystemException(
        'read failed',
      );
      await h.relaunch();
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.resumeUnavailable);
      expect(h.s.resumeOffer, isNull);
    });

    test('a repeated frame index in session.json is not resumable '
        '(review F50)', () async {
      h = GuidedHarness();
      await startAndShoot(h, 3);
      final json = File('${h.s.sessionDir}/session.json');
      final log = jsonDecode(json.readAsStringSync()) as Map<String, dynamic>;
      final frames = log['frames'] as List;
      // Two targets name one file.
      (frames[1] as Map)['index'] = (frames[0] as Map)['index'];
      (frames[1] as Map)['file'] = (frames[0] as Map)['file'];
      json.writeAsStringSync(jsonEncode(log));
      await h.relaunch();
      expect(h.s.resumeOffer, isNull);
      expect(h.s.error, GuidedError.resumeUnavailable);
    });

    test('a Precise frame with no position in session.json is not '
        'resumable (review F12)', () async {
      h = GuidedHarness();
      await startAndShoot(h, 3);
      final json = File('${h.s.sessionDir}/session.json');
      final log = jsonDecode(json.readAsStringSync()) as Map<String, dynamic>;
      ((log['frames'] as List)[0] as Map)['pose']['position_m'] = null;
      json.writeAsStringSync(jsonEncode(log));
      await h.relaunch();
      expect(h.s.resumeOffer, isNull);
      expect(h.s.error, GuidedError.resumeUnavailable);
    });

    test('a missing frame clears the record; the files stay for the '
        'sweep', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      File('$dir/frames/0001.jpg').deleteSync();
      await h.relaunch();
      expect(h.s.error, GuidedError.resumeUnavailable);
      expect(h.s.resumeOffer, isNull);
      expect(await h.sessions.loadGuided(), isNull);
      expect(Directory(dir).existsSync(), isTrue);
    });

    test('a record with no frame deletes its folder silently', () async {
      h = GuidedHarness();
      await h.start();
      final dir = h.s.sessionDir!;
      expect(Directory(dir).existsSync(), isTrue);
      await h.relaunch();
      expect(h.s.phase, GuidedPhase.idle);
      expect(h.s.error, isNull);
      expect(h.s.resumeOffer, isNull);
      expect(await h.sessions.loadGuided(), isNull);
      expect(Directory(dir).existsSync(), isFalse);
    });

    test('a kill between the first session.json write and the record save '
        'keeps the frame and offers it (review N14)', () async {
      h = GuidedHarness();
      // The record save after the log write never lands (the kill).
      h.store.refuseUpsert = (collection, item) =>
          collection == 'capture_sessions' &&
          (item['frameByTarget'] as Map).isNotEmpty;
      await startAndShoot(h, 1);
      final dir = h.s.sessionDir!;
      final target = h.s.frames.single.targetIndex;
      expect(readLog(dir).frames, hasLength(1));
      expect((await h.sessions.loadGuided())!.frameByTarget, isEmpty);
      h.store.refuseUpsert = null;

      await h.relaunch();
      expect(h.s.error, isNull);
      final offer = h.s.resumeOffer;
      expect(offer, isNotNull);
      expect(offer!.frameCount, 1);
      expect(Directory(dir).existsSync(), isTrue);

      await h.c.resume();
      await h.settle();
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.frames.single.targetIndex, target);
    });

    test('a session.json that cannot be read keeps the record and the '
        'folder (review M2)', () async {
      h = GuidedHarness();
      // The first frame is only in the log (the kill window of N14).
      h.store.refuseUpsert = (collection, item) =>
          collection == 'capture_sessions' &&
          (item['frameByTarget'] as Map).isNotEmpty;
      await startAndShoot(h, 1);
      h.store.refuseUpsert = null;
      final dir = h.s.sessionDir!;
      final json = File('$dir/session.json');
      // A read error, as a storage error would give.
      Process.runSync('chmod', ['000', json.path]);
      addTearDown(() => Process.runSync('chmod', ['644', json.path]));

      await h.relaunch();
      expect(h.s.error, GuidedError.resumeUnavailable);
      expect(h.s.resumeOffer, isNull);
      expect(Directory(dir).existsSync(), isTrue);
      expect(await h.sessions.loadGuided(), isNotNull);

      // Readable again: the next launch offers the frame.
      Process.runSync('chmod', ['644', json.path]);
      await h.relaunch();
      expect(h.s.resumeOffer?.frameCount, 1);
    });

    test('a record with no frame keeps a folder outside the captures '
        'root', () async {
      h = GuidedHarness();
      await h.start();
      final record = (await h.sessions.loadGuided())!;
      final outside = Directory('${h.root.path}/elsewhere')..createSync();
      await h.sessions.saveGuided(
        GuidedSessionRecord.fromJson({
          ...record.toJson(),
          'sessionDir': outside.path,
        })!,
      );
      await h.relaunch();
      expect(h.s.error, GuidedError.resumeUnavailable);
      expect(await h.sessions.loadGuided(), isNull);
      expect(outside.existsSync(), isTrue);
    });

    test('kill after the asset save: the record is cleared, the files '
        'stay', () async {
      h = GuidedHarness();
      await startAndShoot(h, 4);
      await h.c.finish();
      await h.c.acceptResults();
      final record = (await h.sessions.loadGuided())!;
      final id = await h.c.save('Hall', 'user-1', defaultName: 'Untitled');
      expect(id, isNotNull);
      // The kill came before the clear.
      await h.sessions.saveGuided(record);
      await h.relaunch();

      expect(h.s.resumeOffer, isNull);
      expect(h.s.error, isNull);
      expect(await h.sessions.loadGuided(), isNull);
      expect(Directory(record.sessionDir).existsSync(), isTrue);
      expect(await h.assets.getAsset(id!), isNotNull);
    });

    test('kill after the room save: the record is cleared, the files '
        'stay', () async {
      h = GuidedHarness();
      final parent = ScanAsset(
        id: 'tour-1',
        ownerId: 'user-1',
        name: 'Flat',
        status: AssetStatus.ready,
        createdAt: DateTime.utc(2026, 12, 1),
        remoteTourId: 'remote-tour-1',
      );
      await h.assets.saveAsset(parent);
      await startAndShoot(h, 4, intoAssetId: parent.id);
      await h.c.finish();
      await h.c.acceptResults();
      final record = (await h.sessions.loadGuided())!;
      await h.c.save('Kitchen', 'user-1', defaultName: 'Untitled');
      expect(await h.assets.getRooms(parent.id), hasLength(1));
      await h.sessions.saveGuided(record);
      await h.relaunch();

      expect(h.s.resumeOffer, isNull);
      expect(h.s.error, isNull);
      expect(await h.sessions.loadGuided(), isNull);
      expect(Directory(record.sessionDir).existsSync(), isTrue);
    });
  });

  group('resume', () {
    test('Precise: the re-anchor maps the new session into the first '
        'world', () async {
      h = GuidedHarness();
      await startAndShoot(h, 3);
      final dir = h.s.sessionDir!;
      final before = readLog(dir);
      final shot = h.s.frames;
      expect(h.api.lockCalls, hasLength(1));
      await h.relaunch();

      // The new session: a new yaw origin (+40°) and a new position origin.
      h.yawOffsetDeg = kReplayYawOffsetDeg + worldTurnDeg;
      await h.c.resume();
      await h.settle();
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.resumeOffer, isNull);
      expect(h.s.reanchorTarget, 0);
      expectSameFrames(h.s.frames, shot);
      expect(h.api.started, hasLength(2));
      expect(h.api.config!.outputDir, dir, reason: 'the stored folder');
      expect(h.api.config!.poseSource, PoseSourceMsg.arkit);

      // A turning phone cannot re-anchor.
      for (final yaw in [0.0, 25.0, 50.0, 75.0]) {
        await h.feedPose(h.poseAt(yaw, 0, position: inNewWorld(a1)));
      }
      expect(h.c.confirmReanchor(), isFalse);
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.notice, GuidedPrompt.holdStill);

      await holdOnStoredFrame(h, position: inNewWorld(a1));
      final continueT = h.feed.last!.timestampS;
      expect(h.c.confirmReanchor(), isTrue);
      expect(h.s.phase, GuidedPhase.aiming);
      expect(h.s.targetIndex, 3);

      // A shot 1.5 cm off the capture point (inside the pivot limit).
      const off = [0.015, 0.0, 0.005];
      final p1 = [a1[0] + off[0], a1[1] + off[1], a1[2] + off[2]];
      final target = h.s.currentTarget!;
      await h.holdOn(target, maxPoses: 40, position: inNewWorld(p1));
      expect(h.s.frames, hasLength(4));
      expect(h.api.lockCalls, hasLength(2), reason: 'a new lock');

      final log = readLog(dir);
      expect(log.frames, hasLength(4));
      for (var i = 0; i < 3; i++) {
        expect(
          log.frames[i].pose.orientation.w,
          before.frames[i].pose.orientation.w,
        );
      }
      final f = log.frames.last;
      expect(f.target!.index, target.index);
      final yp = yawPitchOf(f.pose.orientation);
      expect(yp.yawDeg, closeTo(target.yawDeg + kReplayYawOffsetDeg, 1e-6));
      expect(yp.pitchDeg, closeTo(target.pitchDeg, 1e-6));
      final p = f.pose.position!;
      expect(p.x, closeTo(p1[0], 1e-9));
      expect(p.y, closeTo(p1[1], 1e-9));
      expect(p.z, closeTo(p1[2], 1e-9));
      // Frame times continue after the last stored frame.
      final lastT = before.frames
          .map((e) => e.timestampS)
          .reduce((a, b) => a > b ? a : b);
      expect(
        f.timestampS,
        closeTo(lastT + h.feed.last!.timestampS - continueT, 1e-6),
      );
      expect(f.index, 3);
      // The app pose is in the app yaw of the first session.
      final app = yawPitchOf(h.s.frames.last.appPose);
      expect(app.yawDeg, closeTo(target.yawDeg, 1e-6));
      expect((await h.sessions.loadGuided())!.frameByTarget, hasLength(4));
    });

    test('Quick: the re-anchor turns the yaw', () async {
      h = GuidedHarness(mode: CaptureMode.quick);
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      await h.relaunch();
      h.yawOffsetDeg = kReplayYawOffsetDeg + worldTurnDeg;
      await h.c.resume();
      await h.settle();
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.api.config!.poseSource, PoseSourceMsg.coremotion);
      expect(h.api.config!.lens, LensMsg.ultraWide);
      await holdOnStoredFrame(h, count: 6);
      expect(h.c.confirmReanchor(), isTrue);
      final target = h.s.currentTarget!;
      await h.holdOn(target, maxPoses: 40);
      final f = readLog(dir).frames.last;
      expect(f.target!.index, target.index);
      expect(f.pose.position, isNull);
      expect(
        yawPitchOf(f.pose.orientation).yawDeg,
        closeTo(target.yawDeg + kReplayYawOffsetDeg, 1e-6),
      );
    });

    test(
      'a mode the phone cannot run: modeUnavailable, discard only',
      () async {
        h = GuidedHarness();
        await startAndShoot(h, 2);
        final dir = h.s.sessionDir!;
        await h.relaunch();
        h.api.capability = fakeCapability(arkitHighRes: false);
        await h.c.resume();
        expect(h.s.phase, GuidedPhase.error);
        expect(h.s.error, GuidedError.modeUnavailable);
        expect(h.s.resumeOffer, isNotNull, reason: 'discard stays possible');
        expect(h.api.started, hasLength(1), reason: 'no other mode starts');
        await h.c.start(CaptureMode.quick);
        expect(h.api.started, hasLength(1));

        await h.c.discard();
        expect(Directory(dir).existsSync(), isFalse);
        expect(await h.sessions.loadGuided(), isNull);
        expect(h.s.phase, GuidedPhase.idle);
      },
    );

    test('a permission refused during a shot offers the session; Retry '
        'resumes it (review N5)', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final shot = h.s.frames;
      h.api.queueError(
        FakePanoCall.capture,
        PlatformException(code: PanoCaptureException.permissionDenied),
      );
      await h.holdOn(h.s.currentTarget!, maxPoses: 40, position: a1);
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.permissionDenied);
      expect(h.s.resumeOffer?.frameCount, 2);

      // The screen's Retry with an offer.
      await h.c.resume();
      await h.settle();
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.error, isNull);
      expectSameFrames(h.s.frames, shot);
      expect(h.api.started, hasLength(2));
    });
  });

  group('discard', () {
    test('deletes the folder and clears the record; start works', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      await h.relaunch();
      await h.c.discard();
      expect(Directory(dir).existsSync(), isFalse);
      expect(await h.sessions.loadGuided(), isNull);
      expect(h.s.resumeOffer, isNull);
      expect(h.s.resumeChecked, isTrue);
      await h.start();
      expect(h.api.started, hasLength(2));
      expect(h.s.phase, GuidedPhase.aiming);
    });

    test('keeps a folder a saved asset owns (ownership read again)', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      await h.relaunch();
      expect(h.s.resumeOffer, isNotNull);
      await h.assets.saveAsset(
        ScanAsset(
          id: 'other',
          ownerId: 'user-1',
          name: 'Other',
          status: AssetStatus.ready,
          createdAt: DateTime.utc(2026, 12, 1),
          captureLogDir: dir,
        ),
      );
      await h.c.discard();
      expect(Directory(dir).existsSync(), isTrue);
      expect(await h.sessions.loadGuided(), isNull);
    });

    test('keeps a folder outside the captures root', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final record = (await h.sessions.loadGuided())!;
      await h.c.discard();
      expect(await h.sessions.loadGuided(), isNull);
      // A session folder that lives outside the root (moved there).
      await startAndShoot(h, 2);
      final moved = (await h.sessions.loadGuided())!;
      final outside = '${h.root.path}/elsewhere';
      Directory(moved.sessionDir).renameSync(outside);
      await h.sessions.saveGuided(
        GuidedSessionRecord.fromJson({
          ...moved.toJson(),
          'sessionDir': outside,
        })!,
      );
      await h.relaunch();
      expect(moved.sessionId, isNot(record.sessionId));
      expect(h.s.resumeOffer, isNull);
      expect(h.s.error, GuidedError.resumeUnavailable);
      await h.c.discard();
      expect(Directory(outside).existsSync(), isTrue);
      expect(await h.sessions.loadGuided(), isNull);
    });

    test('a running session stops the plugin and goes', () async {
      h = GuidedHarness();
      await startAndShoot(h, 1);
      final dir = h.s.sessionDir!;
      await h.c.discard();
      expect(h.api.running, isFalse);
      expect(Directory(dir).existsSync(), isFalse);
      expect(await h.sessions.loadGuided(), isNull);
      expect(h.s.phase, GuidedPhase.idle);
    });

    test('a shot in flight cannot bring the record back', () async {
      final quality = Completer<FrameQuality>();
      h = GuidedHarness(evaluate: (path) => quality.future);
      await h.start();
      final dir = h.s.sessionDir!;
      await h.dwell(0, 20, count: 12, position: a1);
      await shootWithoutSettle(h);
      expect(h.s.phase, GuidedPhase.shooting);
      await h.c.discard();
      // A rejected shot saves the record without a folder write.
      quality.complete(darkQuality);
      await h.c.shotDone;
      expect(await h.sessions.loadGuided(), isNull);
      expect(File('$dir/session.json').existsSync(), isFalse);
      expect(h.s.phase, GuidedPhase.idle);
    });

    test('the folder rule: direct child of the root, unowned, no set-aside '
        'collection', () {
      h = GuidedHarness();
      final root = h.captures..createSync(recursive: true);
      Directory mk(String path) => Directory(path)..createSync();
      final outside = mk('${h.root.path}/elsewhere');
      expect(deleteUnownedSessionFolder(outside.path, root, {}), isFalse);
      final nested = Directory('${root.path}/a/b')..createSync(recursive: true);
      expect(deleteUnownedSessionFolder(nested.path, root, {}), isFalse);
      final dotted = '${root.path}/../elsewhere';
      expect(deleteUnownedSessionFolder(dotted, root, {}), isFalse);
      expect(outside.existsSync(), isTrue);
      final owned = mk('${root.path}/1');
      expect(
        deleteUnownedSessionFolder(owned.path, root, {
          '${owned.path}/stitch/panorama.jpg',
        }),
        isFalse,
      );
      final free = mk('${root.path}/2');
      File('${h.root.path}/assets.json.corrupt-1').writeAsStringSync('x');
      expect(deleteUnownedSessionFolder(free.path, root, {}), isFalse);
      File('${h.root.path}/assets.json.corrupt-1').deleteSync();
      expect(deleteUnownedSessionFolder(free.path, root, {}), isTrue);
      expect(free.existsSync(), isFalse);
      expect(owned.existsSync(), isTrue);
    });
  });

  group('lifecycle', () {
    test('aiming: paused suspends, resumed re-anchors', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      await lifecycle(h, AppLifecycleState.paused);
      expect(h.s.phase, GuidedPhase.suspended);
      expect(h.api.running, isFalse);
      expect(await h.sessions.loadGuided(), isNotNull);

      // The new plugin session has a new world.
      h.yawOffsetDeg = kReplayYawOffsetDeg + worldTurnDeg;
      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.api.started, hasLength(2));
      expect(h.api.config!.outputDir, dir);
      await holdOnStoredFrame(h, position: inNewWorld(a1));
      expect(h.c.confirmReanchor(), isTrue);
      final target = h.s.currentTarget!;
      await h.holdOn(target, maxPoses: 40, position: inNewWorld(a1));
      expect(h.s.frames, hasLength(3));
      expect(h.api.lockCalls, hasLength(2));
      final log = readLog(dir);
      expect(log.frames.map((f) => f.index), [0, 1, 2]);
      final f = log.frames.last;
      expect(
        yawPitchOf(f.pose.orientation).yawDeg,
        closeTo(target.yawDeg + kReplayYawOffsetDeg, 1e-6),
      );
      final p = f.pose.position!;
      expect(
        [p.x, p.y, p.z],
        [for (final v in a1) closeTo(v, 1e-9)],
        reason: 'a1 is the pivot anchor of the first world',
      );
    });

    test('a pause during the start ends suspended', () async {
      h = GuidedHarness();
      final starting = h.c.start(CaptureMode.precise);
      h.c.handleLifecycle(AppLifecycleState.paused);
      await starting;
      await h.c.lifecycleDone;
      expect(h.s.phase, GuidedPhase.suspended);
      expect(h.api.running, isFalse);
      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.aiming, reason: 'no frame: no re-anchor');
      expect(h.api.running, isTrue);
    });

    test('a failed restart offers the session again', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final dir = h.s.sessionDir!;
      await lifecycle(h, AppLifecycleState.paused);
      h.api.queueError(
        FakePanoCall.start,
        PlatformException(code: PanoCaptureException.captureFailed),
      );
      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.cameraFailed);
      expect(h.s.resumeOffer!.frameCount, 2);
      expect(Directory(dir).existsSync(), isTrue);
      expect(await h.sessions.loadGuided(), isNotNull);

      await h.c.resume();
      await h.settle();
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.frames, hasLength(2));
      await holdOnStoredFrame(h);
      expect(h.c.confirmReanchor(), isTrue);
      await h.holdOn(h.s.currentTarget!, maxPoses: 40, position: a1);
      expect(h.s.frames, hasLength(3));
    });

    test('no frame yet: resumed aims again with a new yaw origin', () async {
      h = GuidedHarness();
      await h.start();
      await h.dwell(0, 20, count: 1);
      await lifecycle(h, AppLifecycleState.paused);
      expect(h.s.phase, GuidedPhase.suspended);
      h.yawOffsetDeg = kReplayYawOffsetDeg + worldTurnDeg;
      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.aiming);
      expect(h.s.reanchorTarget, isNull);
      await h.dwell(0, 20, count: 1);
      final target = h.s.currentTarget!;
      await h.holdOn(target, maxPoses: 40);
      expect(h.s.frames, hasLength(1));
      final record = (await h.sessions.loadGuided())!;
      expect(record.yawOriginRawDeg, closeTo(h.yawOffsetDeg, 1e-6));
    });

    test('a pause while the first shot is checked: the frame keeps its pose '
        'basis and the resume re-anchors (review M1)', () async {
      final gate = Completer<FrameQuality>();
      var checking = false;
      h = GuidedHarness(
        evaluate: (path) {
          if (checking) return Future.value(goodQuality);
          checking = true;
          return gate.future;
        },
      );
      await h.start();
      await h.dwell(0, 20, count: 12, position: a1);
      final target = h.s.currentTarget!;
      // Hold on the target until the shot fires; its check then waits.
      for (var i = 0; i < 40 && !checking; i++) {
        h.feed.add(h.poseAt(target.yawDeg, target.pitchDeg, position: a1));
        await Future<void>.delayed(Duration.zero);
      }
      expect(checking, isTrue);
      expect(h.s.frames, isEmpty);

      await lifecycle(h, AppLifecycleState.paused);
      expect(h.s.phase, GuidedPhase.suspended);
      // The new session has another yaw origin.
      h.yawOffsetDeg = kReplayYawOffsetDeg + worldTurnDeg;
      h.c.handleLifecycle(AppLifecycleState.resumed);
      for (var i = 0; i < 12; i++) {
        h.feed.add(h.poseAt(0, 20, position: a1));
        await Future<void>.delayed(Duration.zero);
      }
      gate.complete(goodQuality);
      await h.c.lifecycleDone;
      await h.settle();
      // The shot writes its files after the check.
      await h.c.shotDone;

      expect(h.s.frames, hasLength(1));
      expect(
        h.s.frames.single.appYawPitch.yawDeg,
        closeTo(target.yawDeg, 0.5),
        reason: 'the frame keeps the first session yaw origin',
      );
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.s.reanchorTarget, target.index);
    });

    test('results: paused stops the plugin; a re-shoot re-anchors', () async {
      h = GuidedHarness();
      h.stitch.weakTargets = [3];
      await startAndShoot(h, 4);
      await h.c.finish();
      expect(h.s.phase, GuidedPhase.results);
      final shots = h.api.captureCalls.length;

      await lifecycle(h, AppLifecycleState.paused);
      expect(h.s.phase, GuidedPhase.results);
      expect(h.api.running, isFalse);
      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.results, reason: 'resumed: no-op');
      expect(h.api.started, hasLength(1));

      h.stitch.weakTargets = const [];
      h.c.reshootWeak();
      await h.c.lifecycleDone;
      expect(h.s.phase, GuidedPhase.reanchor);
      expect(h.api.started, hasLength(2));
      await holdOnStoredFrame(h);
      expect(h.c.confirmReanchor(), isTrue);
      expect(h.s.targetIndex, 3, reason: 'the weak target first');
      await h.holdOn(h.s.currentTarget!, maxPoses: 40, position: a1);
      expect(h.api.captureCalls, hasLength(shots + 1));
      expect(h.s.frames, hasLength(4), reason: 'the new frame replaces');
      await h.c.finish();
      expect(h.s.phase, GuidedPhase.results);
      expect(h.stitch.calls, hasLength(2));
    });

    test('naming, inactive and hidden: nothing', () async {
      h = GuidedHarness();
      await startAndShoot(h, 2);
      final stops = h.api.stopCalls;
      await lifecycle(h, AppLifecycleState.inactive);
      await lifecycle(h, AppLifecycleState.hidden);
      expect(h.s.phase, GuidedPhase.aiming);
      expect(h.api.running, isTrue);
      expect(h.api.stopCalls, stops);

      await startAndShootMore(h, 2);
      await h.c.finish();
      expect(h.s.phase, GuidedPhase.results);
      await lifecycle(h, AppLifecycleState.inactive);
      await lifecycle(h, AppLifecycleState.hidden);
      expect(h.s.phase, GuidedPhase.results);
      expect(h.api.running, isTrue);
      expect(h.api.stopCalls, stops);

      await h.c.acceptResults();
      expect(h.s.phase, GuidedPhase.naming);
      final started = h.api.started.length;
      final stopped = h.api.stopCalls;
      final shots = h.api.captureCalls.length;
      for (final s in AppLifecycleState.values) {
        await lifecycle(h, s);
      }
      expect(h.s.phase, GuidedPhase.naming);
      expect(h.api.started, hasLength(started));
      expect(h.api.stopCalls, stopped);
      expect(h.api.captureCalls, hasLength(shots));
    });

    test('a shot in flight during a pause ends suspended', () async {
      final quality = Completer<FrameQuality>();
      h = GuidedHarness(evaluate: (path) => quality.future);
      await h.start();
      await h.dwell(0, 20, count: 12, position: a1);
      await shootWithoutSettle(h);
      expect(h.s.phase, GuidedPhase.shooting);

      h.c.handleLifecycle(AppLifecycleState.paused);
      await h.c.lifecycleDone;
      expect(h.s.phase, GuidedPhase.suspended);
      expect(h.api.running, isFalse);
      quality.complete(goodQuality);
      // The shot writes its files after the check: wait for its end, not
      // for a fixed time.
      await h.c.shotDone;
      expect(h.s.phase, GuidedPhase.suspended);
      expect(h.s.frames, hasLength(1));

      await lifecycle(h, AppLifecycleState.resumed);
      expect(h.s.phase, GuidedPhase.reanchor);
    });

    test('a shot in flight at a pause ends before the restart, and the '
        'restart re-anchors (review F1, M1)', () async {
      final quality = Completer<FrameQuality>();
      var calls = 0;
      // The first shot passes at once; the second waits for [quality].
      h = GuidedHarness(
        evaluate: (path) async => ++calls == 1 ? goodQuality : quality.future,
      );
      await startAndShoot(h, 1);
      await wobbleAt(h, a1);
      await shootWithoutSettle(h);
      expect(h.s.phase, GuidedPhase.shooting);

      await lifecycle(h, AppLifecycleState.paused);
      expect(h.s.phase, GuidedPhase.suspended);
      // The restart waits for the shot in flight.
      h.c.handleLifecycle(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(h.api.started, hasLength(1));
      quality.complete(goodQuality);
      await h.c.lifecycleDone;
      await h.settle();
      expect(h.api.started, hasLength(2));
      await h.c.shotDone;

      expect(h.s.frames, hasLength(2));
      expect(
        h.s.phase,
        GuidedPhase.reanchor,
        reason: 'only "Continue" aligns the new session',
      );
    });
  });
}

/// Shoots [n] more targets of a running session at [a1].
Future<void> startAndShootMore(GuidedHarness h, int n) async {
  for (var i = 0; i < n; i++) {
    await h.holdOn(h.s.currentTarget!, maxPoses: 40, position: a1);
    await wobbleAt(h, a1);
  }
}

/// Holds on the current target until the plugin takes a shot; does not
/// wait for the shot to end (the evaluator may hold it).
Future<void> shootWithoutSettle(GuidedHarness h) async {
  final target = h.s.currentTarget!;
  final shots = h.api.captureCalls.length;
  for (var i = 0; i < 40 && h.api.captureCalls.length == shots; i++) {
    h.feed.add(h.poseAt(target.yawDeg, target.pitchDeg, position: a1));
    await Future<void>.delayed(Duration.zero);
  }
}

/// Restored frames equal the frames the first session shot.
void expectSameFrames(List<GuidedFrame> restored, List<GuidedFrame> shot) {
  expect(restored, hasLength(shot.length));
  for (var i = 0; i < shot.length; i++) {
    final r = restored[i], o = shot[i];
    expect(r.targetIndex, o.targetIndex);
    expect(r.framePath, o.framePath);
    expect(r.previewPath, o.previewPath);
    expect(r.lowQuality, o.lowQuality);
    expect(
      [r.k.fx, r.k.fy, r.k.cx, r.k.cy, r.k.width, r.k.height],
      [o.k.fx, o.k.fy, o.k.cx, o.k.cy, o.k.width, o.k.height],
    );
    final a = r.appPose, b = o.appPose;
    final dot = (a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z).abs();
    expect(dot, closeTo(1, 1e-9), reason: 'frame $i app pose');
  }
}
