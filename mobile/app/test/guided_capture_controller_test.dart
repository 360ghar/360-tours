import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/capture_providers.dart';
import 'package:tours360/features/capture/domain/auto_shutter.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/frame_quality.dart';
import 'package:tours360/features/capture/domain/pivot_monitor.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';

import 'support/fake_pano_capture.dart';
import 'support/guided_capture_harness.dart';
import 'support/pose_replay.dart';

/// Guided capture controller with a fake plugin and pose replay (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Validation C1). No camera, no ARKit.

CaptureLog readLog(GuidedHarness h) =>
    decodeCaptureLog(File('${h.s.sessionDir}/session.json').readAsStringSync());

void main() {
  late GuidedHarness h;

  tearDown(() => h.dispose());

  for (final orientation in [90, 270]) {
    test(
      'Android $orientation Quick replay writes the log and preview',
      () async {
        h = GuidedHarness(
          mode: CaptureMode.quick,
          capability: fakeAndroidCapability(orientation),
          intrinsics: smallUltraWideK()..sensorOrientationDeg = orientation,
        );
        await h.start();
        expect(h.s.phase, GuidedPhase.aiming);
        expect(h.api.config!.poseSource, PoseSourceMsg.gameRotationVector);
        expect(h.api.config!.lens, LensMsg.ultraWide);
        await h.shootAll();
        expect(h.s.phase, GuidedPhase.results);
        expect(h.stitch.calls.single, hasLength(h.s.total));
        final log = readLog(h);
        expect(log.mode, CaptureLogMode.motionUltrawide);
        expect(log.device.platform, 'android');
        expect(log.frames, hasLength(h.s.total));
        for (final frame in log.frames) {
          expect(
            frame.pose.trackingBackend,
            TrackingBackend.gameRotationVector,
          );
          expect(frame.pose.position, isNull);
        }
        expect(
          yawPitchOf(log.frames.first.pose.orientation).yawDeg,
          closeTo(kReplayYawOffsetDeg, 0.2),
        );
      },
    );
  }

  test('Android refuses Precise despite an inconsistent host flag', () async {
    h = GuidedHarness(
      capability: fakeAndroidCapability(90)..arkitHighRes = true,
    );
    await h.start();
    expect(h.s.error, GuidedError.modeUnavailable);
    expect(h.api.started, isEmpty);
  });

  group('Precise replay', () {
    test('one frame per target, lock first, session.json after each '
        'frame', () async {
      h = GuidedHarness();
      await h.start();
      expect(h.s.phase, GuidedPhase.aiming);
      expect(h.s.targetIndex, 0);
      expect(h.s.total, 25);
      expect(h.api.config!.poseSource, PoseSourceMsg.arkit);
      expect(h.api.config!.lens, LensMsg.wide);
      expect(h.api.config!.outputDir, h.s.sessionDir);
      expect(
        Directory(h.s.sessionDir!).parent.path,
        h.captures.path,
        reason: 'one folder per session under <docs>/captures',
      );
      // The record exists before the first frame, with the signed-in
      // account as its owner (the account purge reads it; review F4).
      expect((await h.sessions.loadGuided())!.frameByTarget, isEmpty);
      expect(await h.sessions.guidedOwnerId(), harnessUser.id);

      final replay = PoseReplay.load(kPrecisePanFixturePath);
      var accepted = 0;
      for (final pose in replay.toPoseMsgs()) {
        await h.feedPose(pose);
        if (h.s.frames.length != accepted) {
          accepted = h.s.frames.length;
          // session.json decodes after each accepted frame.
          final log = readLog(h);
          expect(log.frames, hasLength(accepted));
          expect(log.mode, CaptureLogMode.arkitMain);
          final record = (await h.sessions.loadGuided())!;
          expect(record.frameByTarget, hasLength(accepted));
        }
      }

      // The fixture holds on targets 0…5: one frame each, in order.
      expect([for (final f in h.s.frames) f.targetIndex], [0, 1, 2, 3, 4, 5]);
      expect(h.api.captureCalls, hasLength(6));
      expect(h.s.targetIndex, 6);

      // Lock with 50 Hz antibanding once, before the first shot.
      expect(h.api.lockCalls, hasLength(1));
      expect(h.api.lockCalls.single.antibanding50Hz, isTrue);
      expect(h.s.lockResult?.antibanding50Hz, isTrue);
      final log = readLog(h);
      expect(log.frames.first.exposure!.locked, isTrue);

      // Previews sized from K; the gate and the stitch read only them.
      final pls = previewLongSideFor(h.k);
      expect(h.api.captureCalls.every((c) => c.previewLongSide == pls), true);
      for (final f in h.s.frames) {
        expect(File(f.framePath).existsSync(), isTrue);
        expect(File(f.previewPath).existsSync(), isTrue);
      }

      // Raw yaw in session.json, app yaw in the frame book-keeping.
      final first = log.frames.first;
      expect(first.target!.index, 0);
      final rawYaw = yawPitchOf(first.pose.orientation).yawDeg;
      expect(rawYaw, closeTo(kReplayYawOffsetDeg, 0.2));
      expect(h.s.frames.first.appYawPitch.yawDeg, closeTo(0, 0.2));
      expect(log.frames.first.pose.position, isNotNull);
      final record = (await h.sessions.loadGuided())!;
      // The fixture stores 6-decimal quaternions (T3): yaw within 1e-3.
      expect(record.yawOriginRawDeg, closeTo(kReplayYawOffsetDeg, 1e-3));
      expect(record.pivotAnchor, isNotNull);
      expect(record.nextFrameIndex, 6);

      // The fixture ends on a 5 cm drift: the pivot blocks.
      expect(h.s.pivotState, PivotState.block);
      expect(h.s.shutterBlock, ShutterBlock.pivot);
      expect(h.s.prompt, GuidedPrompt.moveBack);
    });

    test('a pivot block stops the auto and manual shutter', () async {
      h = GuidedHarness();
      await h.start();
      // A level pose 20° above target 0 sets the yaw origin and does not
      // fire; 12 of them fill the window, so the first frame anchors P0.
      await h.dwell(0, 20, count: 12);
      await h.holdOn(h.s.currentTarget!);
      expect(h.s.frames, hasLength(1));
      expect((await h.sessions.loadGuided())!.pivotAnchor, isNotNull);

      // The statistic is a 1.5 s window mean: it passes 4 cm only after
      // more than a second at 5 cm. Drift while aimed away from the target.
      final target = h.s.currentTarget!;
      final shots = h.api.captureCalls.length;
      await h.dwell(
        target.yawDeg + 30,
        target.pitchDeg,
        count: 50,
        position: const [0.05, 0, 0],
      );
      expect(h.s.pivotState, PivotState.block);
      await h.holdOn(target, maxPoses: 20, position: const [0.05, 0, 0]);
      expect(h.api.captureCalls, hasLength(shots), reason: 'no shot 5 cm off');
      expect(h.s.frames, hasLength(1));
      expect(h.s.pivotState, PivotState.block);
      expect(h.s.shutterBlock, ShutterBlock.pivot);
      expect(h.s.prompt, GuidedPrompt.moveBack);
      expect(h.s.pivotBackDirection![0], lessThan(-0.9));
      h.c.takePhotoNow();
      await h.settle();
      expect(h.api.captureCalls, hasLength(shots));
      expect(h.s.shutterBlock, ShutterBlock.pivot);

      // Back at the capture point the window mean returns and the shot
      // comes.
      await h.holdOn(target, maxPoses: 80);
      expect(h.s.frames, hasLength(2));
      expect(h.s.frames.last.targetIndex, target.index);
    });

    test('the nadir waits for the step-back prompt', () async {
      h = GuidedHarness();
      await h.start();
      await h.holdOn(h.s.currentTarget!);
      await h.wobble();
      await h.holdOn(h.s.currentTarget!);
      await h.wobble();
      await h.holdOn(h.s.currentTarget!);
      await h.wobble();
      await h.holdOn(h.s.currentTarget!);
      expect(h.s.frames, hasLength(4));
      while (!h.s.currentTarget!.isNadir) {
        h.c.skipTarget();
      }
      expect(h.s.stepBackPending, isTrue);
      final nadir = h.s.currentTarget!;
      await h.holdOn(nadir, maxPoses: 30);
      expect(h.s.frames, hasLength(4), reason: 'no shot before confirm');
      expect(h.s.shutterBlock, ShutterBlock.stepBack);
      expect(h.s.prompt, GuidedPrompt.stepBack);
      h.c.takePhotoNow();
      await h.settle();
      expect(h.s.frames, hasLength(4));

      h.c.confirmStepBack();
      expect(h.s.stepBackPending, isFalse);
      await h.holdOn(nadir, maxPoses: 30);
      expect(h.s.frames.last.targetIndex, nadir.index);
      // The last open target is done: the stitch runs.
      expect(h.s.phase, GuidedPhase.results);
      expect(h.stitch.calls, hasLength(1));
    });

    test('a rejected shot deletes both files; the third is kept as low '
        'quality', () async {
      h = GuidedHarness();
      h.qualities.addAll([darkQuality, darkQuality]);
      await h.start();
      final target = h.s.currentTarget!;

      await h.holdOn(target);
      expect(h.s.frames, isEmpty);
      expect(h.s.notice, GuidedPrompt.frameRejected);
      expect(h.s.lastRejection, FrameRejectionReason.tooDark);
      expect(h.s.targetIndex, target.index);
      final dir = h.s.sessionDir!;
      expect(File('$dir/frames/0000.jpg').existsSync(), isFalse);
      expect(File('$dir/preview/0000.jpg').existsSync(), isFalse);

      await h.holdOn(target);
      expect(h.s.frames, isEmpty);
      expect(File('$dir/frames/0001.jpg').existsSync(), isFalse);

      // Hysteresis: the third rejection is accepted with a flag.
      h.qualities.add(darkQuality);
      await h.holdOn(target);
      expect(h.s.frames, hasLength(1));
      expect(h.s.frames.single.lowQuality, isTrue);
      expect(h.s.frames.single.frameIndex, 2);
      expect(h.s.lowQualityTargets, {target.index});
      expect((await h.sessions.loadGuided())!.lowQualityTargets, {
        target.index,
      });
      expect(readLog(h).frames.single.index, 2);
      expect(h.s.targetIndex, target.index + 1);
    });

    test('the plugin keeps running in checking and results; '
        'acceptResults stops it', () async {
      h = GuidedHarness();
      await h.start();
      for (var i = 0; i < 4; i++) {
        await h.holdOn(h.s.currentTarget!);
        await h.wobble();
      }
      expect(h.s.canFinish, isTrue);
      final finishing = h.c.finish();
      expect(h.s.phase, GuidedPhase.checking);
      expect(h.api.stopCalls, 0);
      await finishing;
      expect(h.s.phase, GuidedPhase.results);
      expect(h.api.stopCalls, 0);
      expect(h.api.running, isTrue);
      // The stitch reads previews with the full-frame K and raw poses.
      final inputs = h.stitch.calls.single;
      expect(inputs, hasLength(4));
      expect(inputs.first.imagePath, contains('/preview/'));
      expect(
        h.stitch.options.single.yawOriginDeg,
        closeTo(kReplayYawOffsetDeg, 1e-6),
      );
      // An early finish: the targets never shot count as skipped and are
      // offered for a re-shoot.
      final open = [for (var i = 4; i < h.s.total; i++) i];
      expect(h.s.skippedTargets, open.toSet());
      expect(h.s.reshootTargets, open);
      expect((await h.sessions.loadGuided())!.skippedTargets, open.toSet());

      await h.c.acceptResults();
      expect(h.s.phase, GuidedPhase.naming);
      expect(h.api.stopCalls, 1);
      expect(h.api.running, isFalse);
    });

    test('a throwing stitch gives stitchFailed; retryCheck recovers', () async {
      h = GuidedHarness();
      await h.start();
      for (var i = 0; i < 4; i++) {
        await h.holdOn(h.s.currentTarget!);
        await h.wobble();
      }
      h.stitch.error = StateError('preview 0003 does not decode');
      await h.c.finish();
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.stitchFailed);
      // Files and record stay.
      expect(h.s.frames.every((f) => File(f.previewPath).existsSync()), true);
      expect((await h.sessions.loadGuided())!.frameByTarget, hasLength(4));
      expect(h.api.stopCalls, 0);

      h.stitch.error = null;
      await h.c.retryCheck();
      expect(h.s.phase, GuidedPhase.results);
      expect(h.s.error, isNull);
      expect(h.stitch.calls, hasLength(2));
    });

    test('skips are recorded and offered for a re-shoot', () async {
      h = GuidedHarness();
      await h.start();
      // Target 0 is where the phone first faces: one level pose sets the
      // yaw origin before the skip.
      await h.dwell(0, 20, count: 1);
      h.c.skipTarget();
      expect(h.s.skippedTargets, {0});
      expect(h.s.targetIndex, 1);
      for (var i = 0; i < 4; i++) {
        await h.holdOn(h.s.currentTarget!);
        await h.wobble();
      }
      expect((await h.sessions.loadGuided())!.skippedTargets, {0});
      await h.c.finish();
      expect(h.s.reshootTargets, [0, for (var i = 5; i < h.s.total; i++) i]);
    });

    test('the default quality evaluator runs off the UI isolate', () async {
      h = GuidedHarness(realEvaluator: true);
      final evaluate = h.container.read(frameQualityEvaluatorProvider);
      await h.start();
      await h.holdOn(h.s.currentTarget!);
      expect(h.s.frames, hasLength(1), reason: 'the fake preview is sharp');
      final q = await evaluate(h.s.frames.single.previewPath);
      expect(q.sharpness, greaterThan(FrameQualityGate.kMinSharpness));
    });
  });

  group('Quick', () {
    test('CoreMotion poses, ultra-wide lens, no pivot', () async {
      h = GuidedHarness(mode: CaptureMode.quick);
      await h.start();
      expect(h.s.total, 19);
      expect(h.api.config!.poseSource, PoseSourceMsg.coremotion);
      expect(h.api.config!.lens, LensMsg.ultraWide);
      for (var i = 0; i < 3; i++) {
        await h.holdOn(h.s.currentTarget!);
        await h.wobble();
      }
      expect([for (final f in h.s.frames) f.targetIndex], [0, 1, 2]);
      expect(h.s.pivotState, PivotState.unknown);
      expect(h.s.pivotBackDirection, isNull);
      final log = readLog(h);
      expect(log.mode, CaptureLogMode.motionUltrawide);
      expect(log.frames.first.pose.position, isNull);
      expect(log.frames.first.pose.trackingBackend, TrackingBackend.coremotion);
      expect((await h.sessions.loadGuided())!.pivotAnchor, isNull);
      // Frame app yaw matches the target.
      expect(h.s.frames[1].appYawPitch.yawDeg, closeTo(60, 0.5));
    });
  });

  group('start', () {
    test(
      'a mode the phone cannot run is an error; no mode is picked',
      () async {
        h = GuidedHarness(capability: fakeCapability(arkitHighRes: false));
        await h.c.start(CaptureMode.precise);
        expect(h.s.phase, GuidedPhase.error);
        expect(h.s.error, GuidedError.modeUnavailable);
        expect(h.s.mode, CaptureMode.precise);
        expect(h.api.started, isEmpty);
        expect(await h.sessions.loadGuided(), isNull);
      },
    );

    test('a refused permission is an error and leaves no folder', () async {
      h = GuidedHarness();
      h.api.queueError(
        FakePanoCall.start,
        PlatformException(code: PanoCaptureException.permissionDenied),
      );
      await h.c.start(CaptureMode.precise);
      expect(h.s.phase, GuidedPhase.error);
      expect(h.s.error, GuidedError.permissionDenied);
      expect(await h.sessions.loadGuided(), isNull);
      final left = h.captures.existsSync()
          ? h.captures.listSync()
          : const <FileSystemEntity>[];
      expect(left, isEmpty);
    });

    test('the first auto-shot waits for the settle time; later shots do '
        'not', () async {
      h = GuidedHarness(firstShotSettleS: kFirstShotSettleS);
      await h.start();
      final first = h.s.currentTarget!;
      // 30 Hz poses on target: none fires before 1.5 s after the first pose.
      final settlePoses = (kFirstShotSettleS * 30).floor();
      await h.dwell(first.yawDeg, first.pitchDeg, count: settlePoses);
      expect(h.api.captureCalls, isEmpty);
      expect(h.api.lockCalls, isEmpty, reason: 'no lock before the settle');
      await h.holdOn(first);
      expect(h.s.frames.single.targetIndex, first.index);

      // The next target fires on its hold (the 0.2 s rate window after the
      // turn), with no new settle wait.
      final second = h.s.currentTarget!;
      expect(await h.holdOn(second), lessThan(settlePoses ~/ 3));
      expect(h.s.frames, hasLength(2));

      // The manual shutter does not wait.
      final h2 = GuidedHarness(firstShotSettleS: kFirstShotSettleS);
      addTearDown(h2.dispose);
      await h2.start();
      final t0 = h2.s.currentTarget!;
      await h2.dwell(t0.yawDeg, t0.pitchDeg, count: 2);
      h2.c.takePhotoNow();
      await h2.settle();
      expect(h2.s.frames.single.targetIndex, t0.index);
    });

    test('a failed capture keeps the target and shows a notice', () async {
      h = GuidedHarness();
      await h.start();
      h.api.queueError(
        FakePanoCall.capture,
        PlatformException(code: PanoCaptureException.captureFailed),
      );
      final target = h.s.currentTarget!;
      await h.holdOn(target);
      expect(h.s.frames, isEmpty);
      expect(h.s.notice, GuidedPrompt.captureFailed);
      expect(h.s.phase, GuidedPhase.aiming);
      await h.wobble();
      await h.holdOn(target);
      expect(h.s.frames.single.targetIndex, target.index);
    });
  });
}
