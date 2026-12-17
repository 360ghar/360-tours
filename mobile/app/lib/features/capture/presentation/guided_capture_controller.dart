import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

import '../../../core/providers.dart';
import '../data/capture_providers.dart';
import '../data/pano_capture_provider.dart';
import '../domain/auto_shutter.dart';
import '../domain/capture_mode.dart';
import 'guided_capture_state.dart';
import 'guided_run.dart';
import 'guided_save.dart';

export 'guided_capture_state.dart';

/// Guided capture on the `pano_capture` plugin (ExecPlan
/// `ws1-m1-1-capture-ux.md`, C1): session, auto-shutter, exposure lock,
/// quality gate on the preview, `session.json` after each frame, preview
/// stitch with re-shoot in the same plugin session, save and upload. The
/// session work is in [GuidedRun]; this class maps it to state.
final guidedCaptureControllerProvider =
    NotifierProvider.autoDispose<GuidedCaptureController, GuidedCaptureState>(
      GuidedCaptureController.new,
    );

class GuidedCaptureController extends Notifier<GuidedCaptureState> {
  /// The running session. A field, because `onDispose` may not read `ref`.
  GuidedRun? _run;
  bool _busy = false;
  bool _finishAfterShot = false;

  @override
  GuidedCaptureState build() {
    ref.onDispose(() => _run?.dispose());
    return const GuidedCaptureState();
  }

  /// Starts a session in [mode] in a new `<captures>/<epochMs>/` folder.
  /// [intoAssetId] makes the capture a new room of that asset. A mode the
  /// phone cannot run gives [GuidedError.modeUnavailable]; no other mode
  /// is tried.
  Future<void> start(
    CaptureMode mode, {
    String? intoAssetId,
    int? propertyId,
  }) async {
    final phase = state.phase;
    final restart = phase == GuidedPhase.error && _run == null;
    if (phase != GuidedPhase.idle && !restart) return;
    state = GuidedCaptureState(phase: GuidedPhase.starting, mode: mode);
    final capture = ref.read(panoCaptureProvider);
    final root = ref.read(capturesRootProvider);
    final store = ref.read(captureSessionStoreProvider);
    final cap = await ref.read(captureCapabilityProvider.future);
    if (!ref.mounted) return;
    if (cap == null ||
        modeBlockReasons(
          mode,
          arkitHighRes: cap.arkitHighRes,
          ultraWideAvailable: cap.ultraWideAvailable,
          motionAvailable: cap.motionAvailable,
          osVersion: cap.device.osVersion,
        ).isNotEmpty) {
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.modeUnavailable,
      );
      return;
    }
    try {
      final run = await GuidedRun.open(
        capture: capture,
        store: store,
        root: root,
        mode: mode,
        capability: cap,
        onPose: _onPose,
        intoAssetId: intoAssetId,
        propertyId: propertyId,
      );
      if (!ref.mounted) {
        run.dispose();
        return;
      }
      _run = run;
      state = state.copyWith(
        phase: GuidedPhase.aiming,
        sessionDir: run.sessionDir,
        plan: run.plan,
        intrinsics: run.k,
        coverage: run.coverage,
      );
      _onTargetChanged();
    } on Object catch (e) {
      debugPrint('guided capture: start failed: $e');
      if (!ref.mounted) return;
      state = state.copyWith(phase: GuidedPhase.error, error: _errorOf(e));
    }
  }

  /// Skips the current target (for example, furniture in the way).
  void skipTarget() {
    final run = _run;
    if (state.phase != GuidedPhase.aiming || _busy || run == null) return;
    if (run.queue.isEmpty) return;
    unawaited(run.skipCurrent());
    state = state.copyWith(skippedTargets: {...run.skipped}, notice: null);
    _onTargetChanged();
  }

  /// Manual shutter. Busy, the step-back prompt, lost tracking and a pivot
  /// `block` stop it; aim error and motion do not.
  void takePhotoNow() {
    final run = _run;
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
    _run?.aim.rearm();
    state = state.copyWith(stepBackPending: false, prompt: null);
  }

  /// Ends shooting (all targets done, or at least [kMinGuidedFrames]
  /// frames) and runs the preview stitch. The plugin keeps running. Open
  /// targets with no frame count as skipped (the report cannot see a
  /// missing nadir or Quick horizon frame), so the results offer them.
  Future<void> finish() async {
    final run = _run;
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
    final run = _run;
    if (state.phase != GuidedPhase.results || run == null || !run.live) {
      return;
    }
    if (state.reshootTargets.isEmpty) return;
    run.queue
      ..clear()
      ..addAll(state.reshootTargets);
    state = state.copyWith(phase: GuidedPhase.aiming, reshooting: true);
    _onTargetChanged();
  }

  /// Keeps the result: stops the plugin and asks for a name.
  Future<void> acceptResults() async {
    if (state.phase != GuidedPhase.results) return;
    await _run?.stop();
    if (!ref.mounted) return;
    state = state.copyWith(phase: GuidedPhase.naming, prompt: null);
  }

  /// Saves the capture as a new tour (or a room) and queues the upload;
  /// clears the guided record last. [defaultName] (localized by the
  /// screen) replaces an empty [name]. Returns the asset id, or null.
  Future<String?> save(
    String name,
    String ownerId, {
    required String defaultName,
    int? propertyId,
  }) async {
    final run = _run, stitch = state.stitch;
    final retry =
        state.phase == GuidedPhase.error &&
        state.error == GuidedError.saveFailed;
    if (state.phase != GuidedPhase.naming && !retry) return null;
    if (run == null || stitch == null) return null;
    // Read the providers before any await: the notifier is autoDispose.
    final assets = ref.read(assetRepositoryProvider);
    final queue = ref.read(uploadQueueProvider);
    state = state.copyWith(phase: GuidedPhase.saving, error: null);
    try {
      final id = await saveGuidedCapture(
        assets: assets,
        queue: queue,
        sessions: run.store,
        record: run.record,
        frames: run.frames,
        stitch: stitch,
        skippedTargets: {...run.skipped},
        name: name.trim().isEmpty ? defaultName : name.trim(),
        ownerId: ownerId,
        propertyId: propertyId,
      );
      _run = null;
      if (ref.mounted) {
        state = state.copyWith(phase: GuidedPhase.idle, savedAssetId: id);
      }
      return id;
    } on Object catch (e) {
      debugPrint('guided capture: save failed: $e');
      if (ref.mounted) {
        state = state.copyWith(
          phase: GuidedPhase.error,
          error: GuidedError.saveFailed,
        );
      }
      return null;
    }
  }

  void _onPose(PoseMsg pose) {
    final run = _run;
    final phase = state.phase;
    if (run == null || !ref.mounted) return;
    if (phase != GuidedPhase.aiming && phase != GuidedPhase.shooting) return;
    final target = state.currentTarget;
    final r = run.aim.update(
      pose,
      target: target,
      busy: _busy,
      stepBackPending: state.stepBackPending,
      armed: phase == GuidedPhase.aiming && !_busy,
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
    final run = _run;
    if (_busy || run == null) return;
    _busy = true;
    final evaluate = ref.read(frameQualityEvaluatorProvider);
    state = state.copyWith(phase: GuidedPhase.shooting, notice: null);
    try {
      if (!run.lockTried) {
        final lock = await run.lockOnce();
        if (!ref.mounted) return;
        state = state.copyWith(lockResult: lock, lockFailed: lock == null);
      }
      final out = await run.shoot(target, evaluate);
      if (!ref.mounted) return;
      if (!out.accepted) {
        run.aim.rearm();
        state = state.copyWith(
          phase: GuidedPhase.aiming,
          notice: GuidedPrompt.frameRejected,
          lastRejection: out.rejection,
        );
        return;
      }
      state = state.copyWith(
        phase: GuidedPhase.aiming,
        frames: run.frames.frames,
        skippedTargets: {...run.skipped},
        coverageVersion: run.coverage.version,
        lastRejection: null,
      );
      _onTargetChanged();
    } on Object catch (e) {
      debugPrint('guided capture: shot of target $target failed: $e');
      if (!ref.mounted) return;
      if (e is PanoCaptureException &&
          e.code == PanoCaptureException.permissionDenied) {
        await run.stop();
        if (!ref.mounted) return;
        state = state.copyWith(
          phase: GuidedPhase.error,
          error: GuidedError.permissionDenied,
        );
        return;
      }
      run.aim.rearm();
      state = state.copyWith(
        phase: GuidedPhase.aiming,
        frames: run.frames.frames,
        skippedTargets: {...run.skipped},
        coverageVersion: run.coverage.version,
        notice: GuidedPrompt.captureFailed,
      );
      // The frame was kept, but `session.json` or the record failed.
      if (!run.queue.contains(target)) _onTargetChanged();
    } finally {
      _busy = false;
      if (_finishAfterShot) {
        _finishAfterShot = false;
        unawaited(finish());
      }
    }
  }

  /// After a shot or a skip: re-arm, and move to the next open target. An
  /// empty queue finishes (enough frames) or opens the skipped targets
  /// again.
  void _onTargetChanged() {
    final run = _run!;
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
    final run = _run;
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
      if (!ref.mounted) return;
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
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.stitchFailed,
      );
    }
  }

  static GuidedError _errorOf(Object e) => switch (e) {
    PanoCaptureException(code: PanoCaptureException.permissionDenied) =>
      GuidedError.permissionDenied,
    PanoCaptureException(code: PanoCaptureException.unsupported) =>
      GuidedError.modeUnavailable,
    _ => GuidedError.cameraFailed,
  };
}
