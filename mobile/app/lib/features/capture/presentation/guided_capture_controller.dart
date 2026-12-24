import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

import '../../../core/providers.dart';
import '../data/capture_providers.dart';
import '../data/pano_capture_provider.dart';
import '../domain/capture_mode.dart';
import 'guided_capture_core.dart';
import 'guided_capture_state.dart';
import 'guided_resume.dart';
import 'guided_run.dart';
import 'guided_save.dart';
import 'guided_session_core.dart';

export 'guided_capture_state.dart';
export 'guided_resume.dart' show GuidedResumeOffer;

/// Guided capture on the `pano_capture` plugin (ExecPlan
/// `ws1-m1-1-capture-ux.md`, C1 and C2). [GuidedCaptureCore] shoots and
/// checks; this class adds the save, the recovery of a stored session
/// (resume offer, re-anchor, discard) and the phase-aware app lifecycle.
final guidedCaptureControllerProvider =
    NotifierProvider.autoDispose<GuidedCaptureController, GuidedCaptureState>(
      GuidedCaptureController.new,
    );

/// Phases that need the camera: a pause suspends them.
const _cameraPhases = {
  GuidedPhase.starting,
  GuidedPhase.aiming,
  GuidedPhase.shooting,
  GuidedPhase.reanchor,
};

class GuidedCaptureController extends GuidedCaptureCore {
  Future<void> _resumeCheck = Future.value();
  Future<void> _lifecycle = Future.value();

  @override
  GuidedCaptureState build() {
    final initial = super.build();
    _resumeCheck = Future.microtask(checkStoredSession);
    return initial;
  }

  /// Completes after checking this owner's saved session.
  Future<void> get resumeCheck => _resumeCheck;

  /// Waits for already queued lifecycle, resume and discard events.
  @visibleForTesting
  Future<void> get lifecycleDone => _lifecycle;

  @override
  Future<bool> mayStart() async {
    await _resumeCheck;
    return ref.mounted && state.resumeOffer == null;
  }

  @override
  Future<void> start(
    CaptureMode mode, {
    String? intoAssetId,
    int? propertyId,
  }) => _serial(
    () => super.start(mode, intoAssetId: intoAssetId, propertyId: propertyId),
  );

  @override
  void onCameraLost() {
    unawaited(
      _serial(() async {
        if (!ref.mounted || !_cameraPhases.contains(state.phase)) return;
        final session = run;
        state = state.copyWith(
          phase: GuidedPhase.suspended,
          error: GuidedError.cameraFailed,
          prompt: null,
        );
        // Keep the old pose basis and the files until this exposure settles.
        await shotDone;
        if (ref.mounted && identical(session, run)) await session?.stop();
      }),
    );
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
    final run = this.run, stitch = state.stitch;
    final retry =
        state.phase == GuidedPhase.error &&
        state.error == GuidedError.saveFailed;
    if (state.phase != GuidedPhase.naming && !retry) return null;
    if (run == null ||
        stitch == null ||
        ownerId != owner ||
        run.record.ownerId != ownerId) {
      return null;
    }
    final assets = ref.read(assetRepositoryProvider);
    final queue = ref.read(uploadQueueProvider);
    state = state.copyWith(phase: GuidedPhase.saving, error: null);
    try {
      final id = await saveGuidedCapture(
        assets: assets,
        queue: queue,
        sessions: run.store,
        capturesRoot: ref.read(capturesRootProvider),
        record: run.record,
        frames: run.frames,
        stitch: stitch,
        skippedTargets: {...run.skipped},
        name: name.trim().isEmpty ? defaultName : name.trim(),
        ownerId: ownerId,
        propertyId: propertyId,
      );
      this.run = null;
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

  /// Resumes a session: after a suspend, starts the plugin again (with a
  /// re-anchor when frames exist); with a [GuidedCaptureState.resumeOffer],
  /// opens the stored session in its stored mode and goes to
  /// [GuidedPhase.reanchor]. A mode that cannot run now gives
  /// [GuidedError.modeUnavailable] and keeps the offer, so the user can
  /// only discard it; the mode never changes.
  Future<void> resume() async {
    await _resumeCheck;
    return _serial(_resume);
  }

  Future<void> _resume() async {
    if (!ref.mounted) return;
    if (state.phase == GuidedPhase.suspended) return _restartIfSuspended();
    final offer = state.resumeOffer;
    final phase = state.phase;
    if (!ref.mounted || offer == null || run != null) return;
    if (phase != GuidedPhase.idle && phase != GuidedPhase.error) return;
    final capture = ref.read(panoCaptureProvider);
    if (owner == null || offer.record.ownerId != owner) return;
    final store = ref.read(captureSessionStoreProvider).forOwner(owner);
    state = state.copyWith(
      phase: GuidedPhase.starting,
      mode: offer.mode,
      error: null,
    );
    final cap = await ref.read(captureCapabilityProvider.future);
    if (!ref.mounted) return;
    if (!canRun(offer.mode, cap)) {
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.modeUnavailable,
      );
      return;
    }
    try {
      await checkCamera(cap!.device.platform);
      if (!ref.mounted) return;
      if (offer.record.ownerId != owner) {
        throw StateError('Capture owner changed');
      }
      final opened = await reopenGuidedRun(
        capability: cap,
        onLost: onCameraLost,
        capture: capture,
        store: store,
        offer: offer,
        onPose: onPose,
      );
      if (!ref.mounted || offer.record.ownerId != owner) {
        opened.dispose();
        return;
      }
      run = opened;
      final away = appInBackground;
      state = state.copyWith(
        phase: away ? GuidedPhase.suspended : GuidedPhase.reanchor,
        resumeOffer: null,
        sessionDir: opened.sessionDir,
        plan: opened.plan,
        intrinsics: opened.k,
        coverage: opened.coverage,
        coverageVersion: opened.coverage.version,
        frames: opened.frames.frames,
        skippedTargets: {...opened.skipped},
        reanchorTarget: opened.reanchorTarget,
      );
      if (away) await opened.stop();
    } on Object catch (e) {
      debugPrint('guided capture: resume failed: $e');
      if (!ref.mounted) return;
      state = state.copyWith(phase: GuidedPhase.error, error: guidedErrorOf(e));
    }
  }

  /// "Continue" in [GuidedPhase.reanchor]: aligns the new plugin session to
  /// the stored frame (rate below 0.1 rad/s), then shoots the open (or
  /// queued re-shoot) targets; the next shot locks exposure again. Returns
  /// false and sets the notice [GuidedPrompt.holdStill] while the phone
  /// moves or before enough poses.
  bool confirmReanchor() {
    final run = this.run;
    if (state.phase != GuidedPhase.reanchor || run == null) return false;
    if (!run.confirmReanchor()) {
      state = state.copyWith(notice: GuidedPrompt.holdStill);
      return false;
    }
    state = state.copyWith(
      phase: GuidedPhase.aiming,
      reanchorTarget: null,
      notice: null,
      prompt: null,
    );
    onTargetChanged();
    return true;
  }

  /// Ends the stored or running session: stops the plugin, deletes the
  /// folder only when it is an unowned direct child of the captures root
  /// (ownership read again now), then clears the record.
  Future<void> discard() async {
    cancelOpening();
    await _resumeCheck;
    return _serial(_discard);
  }

  Future<void> _discard() async {
    if (!ref.mounted) return;
    final current = run;
    final record = state.resumeOffer?.record ?? current?.record;
    if (!ref.mounted || record == null) return;
    if (state.phase == GuidedPhase.saving) return;
    if (owner == null || record.ownerId != owner) return;
    final sessions = ref.read(captureSessionStoreProvider).forOwner(owner);
    final store = ref.read(localStoreProvider);
    final root = ref.read(capturesRootProvider);
    run = null;
    await current?.close();
    try {
      await discardGuidedSession(
        record,
        sessions: sessions,
        store: store,
        capturesRoot: root,
      );
    } on Object catch (e) {
      debugPrint('guided capture: discard failed: $e');
    }
    if (ref.mounted) state = const GuidedCaptureState(resumeChecked: true);
  }

  /// A camera phase stops the plugin and waits in [GuidedPhase.suspended];
  /// the record stays. Other phases do nothing.
  Future<void> suspend() async {
    if (!_cameraPhases.contains(state.phase)) return;
    state = state.copyWith(phase: GuidedPhase.suspended, prompt: null);
    await run?.stop();
  }

  /// The app lifecycle, by phase (Decision Log "the app lifecycle is
  /// phase-aware"). `paused`: a camera phase suspends; `checking` and
  /// `results` only stop the plugin (a later [reshootWeak] re-anchors).
  /// `resumed`: a suspended session starts again. `inactive`, `hidden` and
  /// `detached` do nothing. The work runs in order, one step at a time.
  void handleLifecycle(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.paused:
        appInBackground = true;
        unawaited(_serial(_pause));
      case AppLifecycleState.resumed:
        appInBackground = false;
        unawaited(_serial(_restartIfSuspended));
      case AppLifecycleState.inactive ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        break;
    }
  }

  /// Re-shoots in the same plugin session; after a pause in `results` the
  /// plugin starts again and the re-shoot goes through the re-anchor.
  @override
  void reshootWeak() {
    final run = this.run;
    if (state.phase != GuidedPhase.results || run == null || run.live) {
      return super.reshootWeak();
    }
    if (state.reshootTargets.isEmpty) return;
    run.queue
      ..clear()
      ..addAll(state.reshootTargets);
    state = state.copyWith(reshooting: true);
    unawaited(_serial(_restart));
  }

  @override
  void onPose(PoseMsg pose) {
    if (state.phase != GuidedPhase.reanchor) return super.onPose(pose);
    final run = this.run;
    if (run == null || !ref.mounted) return;
    run.addReanchorPose(pose);
    state = state.copyWith(
      trackingQuality: pose.trackingQuality,
      prompt: run.reanchorStill ? null : GuidedPrompt.holdStill,
    );
  }

  /// Runs [step] after the steps queued before it: a pause, a restart, a
  /// resume and a discard never overlap.
  Future<void> _serial(Future<void> Function() step) =>
      _lifecycle = _lifecycle.then((_) => step()).catchError((Object e) {
        debugPrint('guided capture: session step failed: $e');
      });

  Future<void> _pause() async {
    if (!ref.mounted) return;
    final phase = state.phase;
    if (_cameraPhases.contains(phase)) return suspend();
    if (phase == GuidedPhase.checking || phase == GuidedPhase.results) {
      await run?.stop();
    }
  }

  Future<void> _restartIfSuspended() async {
    if (ref.mounted && state.phase == GuidedPhase.suspended && run != null) {
      await _restart();
    }
  }

  /// Starts the plugin again on [run]: [GuidedPhase.reanchor] when frames
  /// exist, else [GuidedPhase.aiming] with a new yaw origin. A failed start
  /// keeps the files and offers the session again (resume or discard).
  Future<void> _restart() async {
    final run = this.run;
    if (run == null || !ref.mounted || run.record.ownerId != owner) return;
    // A shot in flight ends first, in the old pose basis; a frame it keeps
    // makes this restart a re-anchor (review PR104-M1).
    await shotDone;
    if (!ref.mounted || !identical(this.run, run)) return;
    state = state.copyWith(
      phase: GuidedPhase.starting,
      prompt: null,
      error: null,
    );
    try {
      await checkCamera(run.frames.device.platform);
      if (!ref.mounted || !identical(this.run, run)) return;
      await run.restart(onPose, onCameraLost);
    } on Object catch (e) {
      debugPrint('guided capture: restart failed: $e');
      if (!ref.mounted || !identical(this.run, run)) return;
      this.run = null;
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: guidedErrorOf(e),
        resumeOffer: run.frames.frames.isEmpty ? null : run.offer(),
      );
      return;
    }
    if (!ref.mounted || !identical(this.run, run)) {
      // Disposed or discarded during the start.
      await run.stop();
      return;
    }
    if (appInBackground) {
      state = state.copyWith(phase: GuidedPhase.suspended);
      await run.stop();
      return;
    }
    final target = run.reanchorTarget;
    state = state.copyWith(
      phase: target == null ? GuidedPhase.aiming : GuidedPhase.reanchor,
      reanchorTarget: target,
    );
    if (target == null) onTargetChanged();
  }
}
