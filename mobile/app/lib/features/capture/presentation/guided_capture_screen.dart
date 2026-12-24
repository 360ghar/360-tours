import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/permissions/permission_rationale.dart';
import '../../../core/providers.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/capture_mode.dart';
import '../domain/pose_conversion.dart';
import 'guided_capture_controller.dart';
import 'widgets/capture_review_sheet.dart';
import 'widgets/coverage_sphere.dart';
import 'widgets/guided_cards.dart';
import 'widgets/guided_controls.dart';
import 'widgets/guided_preview.dart';
import 'widgets/guided_results_sheet.dart';
import 'widgets/guided_text.dart';
import 'widgets/mode_picker_sheet.dart';
import 'widgets/pivot_ring.dart';
import 'widgets/world_target_overlay.dart';

/// Guided capture on the `pano_capture` plugin (ExecPlan
/// `ws1-m1-1-capture-ux.md`, U1): live preview, world-fixed target dots,
/// coverage sphere, pivot ring (Precise), prompts, results with re-shoot,
/// then the review sheet. All logic is in [GuidedCaptureController]; the
/// screen maps state to widgets and forwards every app lifecycle change to
/// [GuidedCaptureController.handleLifecycle].
class GuidedCaptureScreen extends ConsumerStatefulWidget {
  const GuidedCaptureScreen({
    super.key,
    required this.mode,
    this.assetId,
    this.propertyId,
    this.resumed = false,
    this.showModeChip = false,
    this.onChangeMode,
    this.onNewCapture,
    this.onStandardCamera,
  });

  final CaptureMode mode;

  /// When set, the capture becomes a new room of this asset.
  final String? assetId;

  /// Property to preselect in the review sheet (new tours only).
  final int? propertyId;

  /// The entry resumed a stored session: the screen does not start one.
  final bool resumed;

  /// Show the mode chip with "Change" until the first photo (the mode came
  /// from the mode store).
  final bool showModeChip;

  /// "Change": the entry ends this session and shows the mode picker.
  final VoidCallback? onChangeMode;

  /// Discard a stored session that cannot go on, then start a new capture.
  final VoidCallback? onNewCapture;
  final VoidCallback? onStandardCamera;

  @override
  ConsumerState<GuidedCaptureScreen> createState() =>
      _GuidedCaptureScreenState();
}

class _GuidedCaptureScreenState extends ConsumerState<GuidedCaptureScreen>
    with WidgetsBindingObserver {
  String _name = '';
  int? _savedPropertyId;

  GuidedCaptureController get _c =>
      ref.read(guidedCaptureControllerProvider.notifier);

  /// Screens that hold the app in portrait. The dots and arrows use a
  /// portrait projection (`PreviewProjector`), so the preview must not
  /// rotate (review PR104-R3). A count: a new screen (a new entry
  /// generation) starts before the old one is disposed.
  static int _portraitHolds = 0;

  @override
  void initState() {
    super.initState();
    if (_portraitHolds++ == 0) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]),
      );
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final gate = ref.read(permissionGateProvider);
      _c.requestAndroidCamera = () async =>
          mounted && await requestCameraWithRationale(context, gate) && mounted;
      _c.requestLocation = () async =>
          mounted &&
          await requestLocationWithRationale(context, gate) &&
          mounted;
      if (widget.resumed) {
        unawaited(_c.resume());
      } else {
        _startIfIdle();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // No preference: the orientations of Info.plist, as before the capture.
    if (--_portraitHolds == 0) {
      unawaited(SystemChrome.setPreferredOrientations(const []));
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _c.handleLifecycle(state);

  /// Starts a new session, unless one runs, waits to resume, or was saved.
  void _startIfIdle() {
    if (!mounted || widget.resumed) return;
    final s = ref.read(guidedCaptureControllerProvider);
    if (s.phase != GuidedPhase.idle && s.phase != GuidedPhase.error) return;
    if (s.resumeOffer != null || s.savedAssetId != null) return;
    unawaited(
      _c.start(
        widget.mode,
        intoAssetId: widget.assetId,
        propertyId: widget.propertyId,
      ),
    );
  }

  Future<void> _save(String name, int? propertyId) async {
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) return;
    _name = name;
    _savedPropertyId = propertyId;
    final id = await _c.save(
      name,
      user.id,
      defaultName: AppLocalizations.of(context).captureUntitledRoom,
      propertyId: propertyId,
    );
    if (!mounted || id == null) return;
    final into = widget.assetId;
    context.go(into != null ? '/asset/$into/rooms' : '/');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(guidedCaptureControllerProvider);
    ref.listen(guidedCaptureControllerProvider, (prev, next) {
      if ((prev?.frames.length ?? 0) < next.frames.length) {
        HapticFeedback.mediumImpact();
      }
    });
    final body = switch (s.phase) {
      GuidedPhase.idle || GuidedPhase.starting => GuidedBusy(
        text: s.savedAssetId == null ? l.guidedStarting : null,
      ),
      GuidedPhase.checking => GuidedBusy(text: l.guidedChecking),
      GuidedPhase.results => GuidedResultsSheet(
        report: s.report!,
        plan: s.plan!,
        skippedTargets: s.skippedTargets,
        reshootTargets: s.reshootTargets,
        onReshoot: _c.reshootWeak,
        onAccept: _c.acceptResults,
      ),
      GuidedPhase.naming || GuidedPhase.saving => CaptureReviewSheet(
        // Previews only: Dart never decodes a 12 MP frame.
        framePaths: [for (final f in s.frames) f.previewPath],
        missingCount: s.skippedTargets.length,
        lowQualityCount: s.lowQualityTargets.length,
        intoAssetId: widget.assetId,
        initialPropertyId: widget.assetId == null ? widget.propertyId : null,
        onSave: _save,
      ),
      GuidedPhase.error => _error(l, s),
      GuidedPhase.suspended when s.error == GuidedError.cameraFailed =>
        GuidedMessage(
          message: l.captureCameraInterrupted,
          actionLabel: l.captureRetry,
          onAction: _c.resume,
        ),
      GuidedPhase.aiming ||
      GuidedPhase.shooting ||
      GuidedPhase.reanchor ||
      GuidedPhase.suspended => _CameraView(
        state: s,
        mode: widget.mode,
        showModeChip: widget.showModeChip,
        onChangeMode: widget.onChangeMode,
      ),
    };
    return Scaffold(backgroundColor: Colors.black, body: body);
  }

  Widget _error(AppLocalizations l, GuidedCaptureState s) {
    final error = s.error ?? GuidedError.cameraFailed;
    final text = guidedErrorText(l, error);
    final canResume = s.resumeOffer != null;
    switch (error) {
      case GuidedError.permissionDenied:
        // Back from Settings, the user starts again here: the lifecycle
        // restarts only a suspended session.
        return GuidedMessage(
          message: text,
          actionLabel: l.captureOpenSettings,
          onAction: openAppSettings,
          secondLabel: l.captureRetry,
          onSecond: canResume ? _c.resume : _startIfIdle,
        );
      case GuidedError.stitchFailed:
        return GuidedMessage(
          message: text,
          actionLabel: l.captureRetry,
          onAction: _c.retryCheck,
        );
      case GuidedError.saveFailed:
        return GuidedMessage(
          message: text,
          actionLabel: l.captureRetry,
          onAction: () => _save(_name, _savedPropertyId),
        );
      case GuidedError.cameraFailed when canResume:
        // A failed restart keeps the files: try again or discard.
        return GuidedMessage(
          message: text,
          actionLabel: l.captureRetry,
          onAction: _c.resume,
          secondLabel: l.captureResumeDiscard,
          onSecond: widget.onNewCapture,
        );
      case GuidedError.modeUnavailable when canResume:
        // The stored mode cannot run now; the mode never changes.
        return GuidedMessage(
          message: text,
          actionLabel: l.captureResumeDiscard,
          onAction: widget.onNewCapture,
        );
      case GuidedError.resumeUnavailable:
        return GuidedMessage(
          message: text,
          actionLabel: l.captureResumeStartNew,
          onAction: widget.onNewCapture,
        );
      case GuidedError.modeUnavailable
          when widget.onStandardCamera != null && s.frames.isEmpty:
        return GuidedMessage(
          message: text,
          actionLabel: l.captureStandardCamera,
          onAction: widget.onStandardCamera!,
        );
      case GuidedError.cameraFailed || GuidedError.modeUnavailable:
        return GuidedMessage(
          message: text,
          actionLabel: l.captureRetry,
          onAction: _startIfIdle,
        );
    }
  }
}

/// The live camera with its overlays and controls.
class _CameraView extends ConsumerWidget {
  const _CameraView({
    required this.state,
    required this.mode,
    required this.showModeChip,
    required this.onChangeMode,
  });

  final GuidedCaptureState state;
  final CaptureMode mode;
  final bool showModeChip;
  final VoidCallback? onChangeMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = state;
    final c = ref.read(guidedCaptureControllerProvider.notifier);
    final plan = s.plan, k = s.intrinsics, pose = s.cameraPose;
    final view = pose == null ? null : yawPitchFromLogPose(pose);
    final status = s.phase == GuidedPhase.suspended
        ? l.guidedPaused
        : guidedStatusText(l, s);
    final lock = guidedLockText(l, s);
    final aiming = s.phase == GuidedPhase.aiming;
    final reanchor = s.phase == GuidedPhase.reanchor;
    final chip =
        showModeChip && onChangeMode != null && s.frames.isEmpty && aiming;
    final reanchorFrame = s.frames
        .where((f) => f.targetIndex == s.reanchorTarget)
        .firstOrNull;
    return Stack(
      fit: StackFit.expand,
      children: [
        ref.watch(guidedPreviewBuilderProvider)(context),
        if (plan != null && k != null && !reanchor)
          WorldTargetOverlay(
            plan: plan,
            intrinsics: k,
            cameraPose: pose,
            currentTarget: s.targetIndex,
            capturedTargets: s.capturedTargets,
            aimErrorDeg: s.aimErrorDeg,
          ),
        if (mode.hasPosition && !reanchor)
          Center(
            child: PivotRing(
              sensorOrientationDeg: k?.sensorOrientationDeg ?? 90,
              state: s.pivotState,
              backDirection: s.pivotBackDirection,
              cameraPose: pose,
            ),
          ),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: l.captureCancel,
                    ),
                    Expanded(
                      child: Text(
                        status ?? '',
                        key: const Key('guided-status'),
                        textAlign: TextAlign.center,
                        style: guidedShadowed(17, FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${s.frameCount} / ${s.total}',
                      key: const Key('guided-counter'),
                      style: guidedShadowed(15, FontWeight.w500),
                    ),
                  ],
                ),
              ),
              if (lock != null)
                Text(lock, style: guidedShadowed(13, FontWeight.w400)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    if (chip)
                      ActionChip(
                        key: const Key('guided-mode-chip'),
                        avatar: const Icon(Icons.tune, size: 18),
                        label: Text(
                          '${captureModeName(l, mode)} · ${l.modeChipChange}',
                        ),
                        onPressed: onChangeMode,
                      ),
                    const Spacer(),
                    if (s.coverage != null)
                      CoverageSphere(
                        grid: s.coverage!,
                        coverageVersion: s.coverageVersion,
                        yawDeg: view?.yawDeg ?? 0,
                        pitchDeg: view?.pitchDeg ?? 0,
                      ),
                  ],
                ),
              ),
              const Spacer(),
              if (aiming || s.phase == GuidedPhase.shooting)
                GuidedControls(state: s, controller: c),
            ],
          ),
        ),
        if (aiming && s.stepBackPending)
          GuidedCard(
            title: l.guidedStepBackTitle,
            body: l.guidedStepBackBody,
            actionLabel: l.guidedStepBackReady,
            onAction: c.confirmStepBack,
          ),
        if (reanchor)
          GuidedCard(
            title: l.guidedReanchorTitle,
            body: l.guidedReanchorBody,
            imagePath: reanchorFrame?.previewPath,
            note: s.notice == GuidedPrompt.holdStill ? l.guidedHoldStill : null,
            actionLabel: l.guidedReanchorContinue,
            onAction: c.confirmReanchor,
          ),
      ],
    );
  }
}
