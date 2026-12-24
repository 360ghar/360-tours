import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

import '../../../core/providers.dart';
import '../data/capture_providers.dart';
import '../data/pano_capture_provider.dart';
import '../domain/capture_mode.dart';
import 'guided_capture_state.dart';
import 'guided_resume.dart';
import 'guided_run.dart';

/// Opens a capture only after checking the signed-in account, stored
/// session, camera capability and permissions.
abstract class GuidedSessionCore extends Notifier<GuidedCaptureState> {
  @protected
  void onPose(PoseMsg pose);
  @protected
  void onTargetChanged();

  /// The running session. A field, because `onDispose` may not read `ref`.
  @protected
  GuidedRun? run;

  /// The app is in the background (`AppLifecycleState.paused`). A session
  /// that finishes its start then stops at once and waits in
  /// [GuidedPhase.suspended].
  @protected
  bool appInBackground = false;

  /// The launch check ([checkGuidedResume]): an offer, a cleared record
  /// with [GuidedError.resumeUnavailable], or nothing. A check that fails
  /// (a storage error) also gives [GuidedError.resumeUnavailable], but the
  /// record stays: the next launch checks it again, and a new capture
  /// replaces it.
  @protected
  Future<void> checkStoredSession() async {
    if (!ref.mounted) return;
    final ownerId = owner;
    var check = GuidedResumeCheck.none;
    try {
      check = await checkGuidedResume(
        sessions: ref.read(captureSessionStoreProvider).forOwner(ownerId),
        store: ref.read(localStoreProvider),
        capturesRoot: ref.read(capturesRootProvider),
      );
    } on Object catch (e) {
      // A storage error must not hide a saved capture as "no session".
      debugPrint('guided capture: resume check failed: $e');
      check = const GuidedResumeCheck(unavailable: true);
    }
    if (!ref.mounted) return;
    if (ownerId != owner) check = GuidedResumeCheck.none;
    state = state.copyWith(resumeChecked: true, resumeOffer: check.offer);
    if (check.unavailable && state.phase == GuidedPhase.idle) {
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.resumeUnavailable,
      );
    }
  }

  /// Runs before [start]; false stops it (a stored session waits).
  @protected
  Future<bool> mayStart() async => true;

  /// True when [cap] is known and [mode] can run with it.
  @protected
  bool canRun(CaptureMode mode, CapabilityMsg? cap) =>
      cap != null && modeBlocksOf(cap)[mode]!.isEmpty;

  @protected
  String? get owner => ref.read(authRepositoryProvider).currentUser?.id;

  @protected
  void onCameraLost();

  /// The active screen owns the rationale dialog and its context.
  Future<bool> Function()? requestAndroidCamera;
  Future<bool> Function()? requestLocation;
  int _generation = 0;

  @protected
  void cancelOpening() {
    _generation++;
  }

  @protected
  Future<void> checkCamera(String platform) async {
    if (platform == 'android' && await requestAndroidCamera?.call() != true) {
      throw const PanoCaptureException(PanoCaptureException.permissionDenied);
    }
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
    if (!await mayStart() || !ref.mounted) return;
    final phase = state.phase;
    final restart = phase == GuidedPhase.error && run == null;
    if (phase != GuidedPhase.idle && !restart) return;
    state = GuidedCaptureState(
      phase: GuidedPhase.starting,
      mode: mode,
      resumeChecked: true,
    );
    final capture = ref.read(panoCaptureProvider);
    final root = ref.read(capturesRootProvider);
    final ownerId = owner;
    final generation = _generation;
    bool current() =>
        ref.mounted && generation == _generation && owner == ownerId;
    final store = ref.read(captureSessionStoreProvider).forOwner(ownerId);
    final cap = await ref.read(captureCapabilityProvider.future);
    if (!ref.mounted) return;
    if (!canRun(mode, cap)) {
      state = state.copyWith(
        phase: GuidedPhase.error,
        error: GuidedError.modeUnavailable,
      );
      return;
    }
    try {
      await checkCamera(cap!.device.platform);
      if (!ref.mounted) return;
      if (ownerId == null || !current()) {
        throw StateError('Capture owner changed');
      }
      final opened = await GuidedRun.open(
        capture: capture,
        store: store,
        root: root,
        mode: mode,
        capability: cap,
        onLost: onCameraLost,
        requestLocation: requestLocation,
        current: current,
        onPose: onPose,
        intoAssetId: intoAssetId,
        propertyId: propertyId,
        ownerId: ownerId,
      );
      if (!ref.mounted || ownerId != owner) {
        opened.dispose();
        return;
      }
      run = opened;
      final away = appInBackground;
      state = state.copyWith(
        phase: away ? GuidedPhase.suspended : GuidedPhase.aiming,
        sessionDir: opened.sessionDir,
        plan: opened.plan,
        intrinsics: opened.k,
        coverage: opened.coverage,
      );
      if (away) {
        await opened.stop();
      } else {
        onTargetChanged();
      }
    } on Object catch (e) {
      if (!current()) {
        if (ref.mounted) state = const GuidedCaptureState(resumeChecked: true);
        return;
      }
      debugPrint('guided capture: start failed: $e');
      if (!ref.mounted) return;
      state = state.copyWith(phase: GuidedPhase.error, error: guidedErrorOf(e));
    }
  }
}

/// The [GuidedError] of a failed plugin start.
GuidedError guidedErrorOf(Object e) => switch (e) {
  PanoCaptureException(code: PanoCaptureException.permissionDenied) =>
    GuidedError.permissionDenied,
  PanoCaptureException(code: PanoCaptureException.unsupported) =>
    GuidedError.modeUnavailable,
  _ => GuidedError.cameraFailed,
};
