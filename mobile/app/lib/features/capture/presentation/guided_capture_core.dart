import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pano_capture/pano_capture.dart';

import '../data/capture_providers.dart';
import '../domain/auto_shutter.dart';
import 'guided_capture_state.dart';
import 'guided_run.dart';
import 'guided_session_core.dart';

/// The shooting part of the guided capture on the `pano_capture` plugin
/// (ExecPlan `ws1-m1-1-capture-ux.md`, C1): session start, auto-shutter,
/// exposure lock, quality gate on the preview, `session.json` after each
/// frame, preview stitch with re-shoot in the same plugin session. The
/// session work is in [GuidedRun]; this class maps it to state.
///
/// `GuidedCaptureController` (`guided_capture_controller.dart`) extends it
/// with the save, the recovery and the app lifecycle (C2). The split keeps
/// both files under the size limit; the `@protected` members are the seam.
abstract class GuidedCaptureCore extends GuidedSessionCore {
  bool _busy = false;
  bool _finishAfterShot = false;
  Completer<void>? _shot;

  /// Completes when the shot in flight is done (at once with none).
  @protected
  @visibleForTesting
  Future<void> get shotDone => _shot?.future ?? Future.value();

  /// [guidedFirstShotSettleProvider], read once.
  double _settleS = kFirstShotSettleS;

  @override
  GuidedCaptureState build() {
    _settleS = ref.read(guidedFirstShotSettleProvider);
    ref.onDispose(() => run?.dispose());
    return const GuidedCaptureState();
  }

  /// Skips the current target (for example, furniture in the way).
  void skipTarget() {
    final run = this.run;
    if (state.phase != GuidedPhase.aiming || _busy || run == null) return;
    if (run.queue.isEmpty) return;
    unawaited(run.skipCurrent());
    state = state.copyWith(skippedTargets: {...run.skipped}, notice: null);
    onTargetChanged();
  }

  /// Manual shutter. Busy, the step-back prompt, lost tracking and a pivot
  /// `block` stop it; aim error and motion do not.
  void takePhotoNow() {
    final run = this.run;
    final target = state.targetIndex;
    if (state.phase != GuidedPhase.aiming || run == null || target == null) {
      return;
    }
    final block = run.aim.manualBlock(
      busy: _busy,
      stepBack: state.stepBackPending,
    );
    if (block != ShutterBlock.none) {
      state = state.copyWith(shutterBlock: block);
      return;
    }
    unawaited(_shoot(target));
  }

  /// Closes the step-back prompt before the floor shot.
  void confirmStepBack() {
    if (!state.stepBackPending) return;
    run?.aim.rearm();
    state = state.copyWith(stepBackPending: false, prompt: null);
  }

  /// Ends shooting (all targets done, or at least [kMinGuidedFrames]
  /// frames) and runs the preview stitch. The plugin keeps running. Open
  /// targets with no frame count as skipped (the report cannot see a
  /// missing nadir or Quick horizon frame), so the results offer them.
  Future<void> finish() async {
    final run = this.run;
    if (state.phase != GuidedPhase.aiming || _busy || run == null) return;
    if (state.frames.length < kMinGuidedFrames) return;
    final skipping = run.skipOpen();
    final checking = _check();
    await skipping;
    await checking;
  }

  /// Runs the preview stitch again after [GuidedError.stitchFailed].
  Future<void> retryCheck() async {
    if (state.phase != GuidedPhase.error) return;
    if (state.error != GuidedError.stitchFailed) return;
    await _check();
  }

  /// Shoots the [GuidedCaptureState.reshootTargets] again in the same
  /// plugin session (same world frame, no new lock). Each new frame
  /// replaces the old one; the stitch runs again at the end.
  void reshootWeak() {
    final run = this.run;
    if (state.phase != GuidedPhase.results || run == null || !run.live) {
      return;
    }
    if (state.reshootTargets.isEmpty) return;
    run.queue
      ..clear()
      ..addAll(state.reshootTargets);
    state = state.copyWith(phase: GuidedPhase.aiming, reshooting: true);
    onTargetChanged();
  }

  /// Keeps the result: stops the plugin and asks for a name.
  Future<void> acceptResults() async {
    if (state.phase != GuidedPhase.results) return;
    await run?.stop();
    if (!ref.mounted) return;
    state = state.copyWith(phase: GuidedPhase.naming, prompt: null);
  }

  /// One plugin pose: aim, pivot, shutter and the live prompt.
  @override
  void onPose(PoseMsg pose) {
    final run = this.run;
    final phase = state.phase;
    if (run == null || !ref.mounted) return;
    if (phase != GuidedPhase.aiming && phase != GuidedPhase.shooting) return;
    final target = state.currentTarget;
    // A session with no frame waits [_settleS] after its first pose.
    final origin = run.aim.clockOriginS ?? pose.timestampS;
    final settled =
        run.frames.frames.isNotEmpty || pose.timestampS - origin >= _settleS;
    final r = run.aim.update(
      pose,
      target: target,
      busy: _busy,
      stepBackPending: state.stepBackPending,
      armed: phase == GuidedPhase.aiming && !_busy && settled,
    );
    run.initialBearing?.observe(
      pose,
      run.k.sensorOrientationDeg,
      run.aim.yawOriginRawDeg,
    );
    state = state.copyWith(
      cameraPose: r.appPose,
      trackingQuality: r.tracking,
      aimErrorDeg: r.aimErrorDeg,
      shutterBlock: r.block,
      pivotState: r.pivot,
      pivotBackDirection: r.pivotBack,
      prompt: r.prompt,
    );
    if (r.fire && target != null) unawaited(_shoot(target.index));
  }

  Future<void> _shoot(int target) async {
    final run = this.run;
    if (_busy || run == null) return;
    _busy = true;
    final done = _shot = Completer<void>();
    final evaluate = ref.read(frameQualityEvaluatorProvider);
    state = state.copyWith(phase: GuidedPhase.shooting, notice: null);
    try {
      if (!run.lockTried) {
        final lock = await run.lockOnce();
        if (_gone(run)) return;
        state = state.copyWith(lockResult: lock, lockFailed: lock == null);
      }
      final out = await run.shoot(target, evaluate);
      if (_gone(run)) return;
      if (!out.accepted) {
        run.aim.rearm();
        state = state.copyWith(
          phase: _afterShot,
          notice: GuidedPrompt.frameRejected,
          lastRejection: out.rejection,
        );
        return;
      }
      state = state.copyWith(
        phase: _afterShot,
        frames: run.frames.frames,
        skippedTargets: {...run.skipped},
        coverageVersion: run.coverage.version,
        lastRejection: null,
      );
      onTargetChanged();
    } on Object catch (e) {
      debugPrint('guided capture: shot of target $target failed: $e');
      if (_gone(run)) return;
      if (e is PanoCaptureException &&
          e.code == PanoCaptureException.permissionDenied) {
        await run.stop();
        if (_gone(run)) return;
        // As a failed restart: Retry resumes the offer, or starts again.
        this.run = null;
        state = state.copyWith(
          phase: GuidedPhase.error,
          error: GuidedError.permissionDenied,
          resumeOffer: run.frames.frames.isEmpty ? null : run.offer(),
        );
        return;
      }
      run.aim.rearm();
      state = state.copyWith(
        phase: _afterShot,
        frames: run.frames.frames,
        skippedTargets: {...run.skipped},
        coverageVersion: run.coverage.version,
        notice: GuidedPrompt.captureFailed,
      );
      // The frame was kept, but `session.json` or the record failed.
      if (!run.queue.contains(target)) onTargetChanged();
    } finally {
      _busy = false;
      done.complete();
      if (_finishAfterShot) {
        _finishAfterShot = false;
        unawaited(finish());
      }
    }
  }

  /// The notifier is gone, or [run] is no longer the session (a discard
  /// or a failed restart replaced it): drop the result.
  bool _gone(GuidedRun run) => !ref.mounted || !identical(this.run, run);

  /// The phase after a shot: [GuidedPhase.shooting] goes back to aiming.
  /// Any other phase was set during the shot and stays: a suspend (a
  /// restart waits for the shot, see [shotDone]).
  GuidedPhase get _afterShot =>
      state.phase == GuidedPhase.shooting ? GuidedPhase.aiming : state.phase;

  /// After a shot or a skip: re-arm, and move to the next open target. An
  /// empty queue finishes (enough frames) or opens the skipped targets
  /// again.
  @override
  void onTargetChanged() {
    final run = this.run!;
    run.aim.rearm();
    run.resetRejects();
    if (run.queue.isEmpty) {
      if (state.frames.length >= kMinGuidedFrames) {
        state = state.copyWith(targetIndex: null, stepBackPending: false);
        if (_busy) {
          _finishAfterShot = true;
        } else {
          unawaited(finish());
        }
        return;
      }
      run.queue.addAll(run.skipped.toList()..sort());
      state = state.copyWith(notice: GuidedPrompt.needMoreShots);
    }
    final next = run.plan.targets[run.queue.first];
    state = state.copyWith(
      targetIndex: next.index,
      stepBackPending: next.isNadir,
    );
  }

  /// Preview stitch → results, or [GuidedError.stitchFailed] (files and
  /// record stay).
  Future<void> _check() async {
    final run = this.run;
    if (run == null) return;
    final runner = ref.read(previewStitchRunnerProvider);
    state = state.copyWith(
      phase: GuidedPhase.checking,
      error: null,
      targetIndex: null,
      skippedTargets: {...run.skipped},
      stepBackPending: false,
      prompt: null,
      notice: null,
    );
    try {
      final result = await run.stitch(runner);
      if (_gone(run)) return;
      final reshoot = {...result.report.weakTargets, ...run.skipped}.toList()
        ..sort();
      state = state.copyWith(
        phase: GuidedPhase.results,
        stitch: result,
        reshootTargets: reshoot,
        reshooting: false,
      );
    } on Object catch (e) {
      debugPrint('guided capture: preview stitch failed: $e');
      if (_gone(run)) return;
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.stitchFailed,
      );
    }
  }
}
