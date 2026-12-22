import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/permissions/permission_rationale.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import 'capture_controller.dart';
import 'widgets/capture_error_text.dart';
import 'widgets/capture_review_sheet.dart';
import 'widgets/target_overlay.dart';

/// Guided 360° capture: full-bleed camera, projected target dots, auto
/// capture on dwell. An agent should get a full room in under 60 seconds.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key, this.assetId, this.propertyId});

  /// When set, the capture becomes a new ROOM inside this existing asset.
  final String? assetId;

  /// Property to preselect for a new tour (`/capture?propertyId=`, the
  /// "Create 360 tour" deep link). Ignored for a room.
  final int? propertyId;

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen>
    with WidgetsBindingObserver {
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    final controller = ref.read(captureControllerProvider.notifier);
    final capture = ref.read(captureControllerProvider);
    final active =
        capture.phase == CapturePhase.aiming ||
        capture.phase == CapturePhase.shooting ||
        capture.phase == CapturePhase.initializing;
    if (lifecycleState == AppLifecycleState.inactive) {
      if (active) controller.pauseCamera();
    } else if (lifecycleState == AppLifecycleState.resumed) {
      if (controller.isCameraPaused && active) {
        controller.initialize();
      }
    }
  }

  Future<void> _start() async {
    final granted = await requestCameraWithRationale(
        context, ref.read(permissionGateProvider));
    if (!mounted) return;
    if (!granted) {
      setState(() => _permissionDenied = true);
      return;
    }
    await ref.read(captureControllerProvider.notifier).initialize();
    if (!mounted) return;
    _presentResumeFlow();
  }

  /// Offer to resume an interrupted session (or explain why it cannot be
  /// resumed). Runs once per screen entry — lifecycle re-initializations
  /// skip it because the offer/error are cleared after presentation.
  Future<void> _presentResumeFlow() async {
    final controller = ref.read(captureControllerProvider.notifier);
    final l = AppLocalizations.of(context);
    var offer = ref.read(captureControllerProvider).resumeOffer;
    if (offer == null) {
      if (ref.read(captureControllerProvider).resumeFailed) {
        controller.dismissResumeError();
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l.captureResumeTitle),
            content: Text(l.captureResumeFailed),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l.captureResumeStartNew),
              ),
            ],
          ),
        );
      }
      return;
    }

    final resume = await showDialog<bool>(
      context: context,
      // Only the explicit Discard button may delete the prior capture —
      // the barrier AND the system Back button must never discard by
      // accident (and must not strand the screen on its spinner).
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l.captureResumeOfferTitle),
          content: Text(l.captureResumeOfferBody(offer.frameCount, offer.total)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l.captureResumeDiscard),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l.captureResumeContinue),
            ),
          ],
        ),
      ),
    );
    if (!mounted || resume == null) return;
    if (resume) {
      await controller.resumeSession();
    } else {
      await controller.discardSession();
    }
  }

  /// Saves through the controller with the localized default name, then
  /// leaves the capture flow.
  Future<void> _save(String name, int? propertyId) async {
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) return;
    final intoAssetId = widget.assetId;
    await ref.read(captureControllerProvider.notifier).saveScan(
          name,
          user.id,
          defaultName: AppLocalizations.of(context).captureUntitledRoom,
          intoAssetId: intoAssetId,
          propertyId: propertyId,
        );
    if (!mounted) return;
    context.go(intoAssetId != null ? '/asset/$intoAssetId/rooms' : '/');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(captureControllerProvider);
    final controller = ref.read(captureControllerProvider.notifier);

    // Tactile confirmation a frame was taken (the shutter is silent with
    // enableAudio:false). Fires on every successful capture, auto or manual —
    // framePaths only grows when a frame is actually saved.
    ref.listen<CaptureState>(captureControllerProvider, (prev, next) {
      if ((prev?.framePaths.length ?? 0) < next.framePaths.length) {
        HapticFeedback.mediumImpact();
      }
    });

    if (_permissionDenied) {
      return _MessageScaffold(
        message: l.captureCameraPermissionRequired,
        actionLabel: l.captureOpenSettings,
        onAction: openAppSettings,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: switch (state.phase) {
        CapturePhase.initializing => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                l.capturePreparing,
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ],
          ),
        ),
        CapturePhase.error => _MessageScaffold(
          message: captureErrorText(
            l,
            state.errorKind ?? CaptureErrorKind.unexpected,
          ),
          actionLabel: l.captureRetry,
          onAction: () => controller.initialize(),
        ),
        CapturePhase.review => CaptureReviewSheet(
          framePaths: state.framePaths,
          missingCount: state.effectivePlan
              .missingTargets(state.capturedTargets.toSet())
              .length,
          lowQualityCount: state.lowQualityTargets.length,
          intoAssetId: widget.assetId,
          // A room joins an existing tour: the property load never gates it.
          initialPropertyId: widget.assetId == null ? widget.propertyId : null,
          onSave: _save,
          onRetakeMissing: controller.retakeMissingAngles,
        ),
        _ => _CaptureBody(state: state, controller: controller),
      },
    );
  }
}

class _CaptureBody extends StatelessWidget {
  const _CaptureBody({required this.state, required this.controller});

  final CaptureState state;
  final CaptureController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final camera = controller.camera;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (camera != null && camera.value.isInitialized) CameraPreview(camera),
        CustomPaint(painter: TargetOverlayPainter(state)),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: l.captureCancel,
                    ),
                    Expanded(
                      child: Text(
                        instructionFor(l, state),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          shadows: [Shadow(blurRadius: 8)],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        '${state.capturedTargets.length} / ${state.total}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Stay-in-place reminder for the first few shots.
              if (state.framePaths.length < 3)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    l.captureStayInPlace,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
              // Capture finished but angles were skipped: the instruction
              // says so — give the aiming UI an explicit jump-to-missing.
              if (state.captureComplete && !state.done)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.tonalIcon(
                    onPressed: controller.retakeMissingAngles,
                    icon: const Icon(Icons.replay, size: 18),
                    label: Text(l.captureRetakeMissingAngles),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 28),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 72),
                    // Manual shutter — always available.
                    GestureDetector(
                      onTap: controller.captureFrame,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                        child: Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 72,
                      child: TextButton(
                        onPressed: controller.skipTarget,
                        child: Text(
                          l.captureSkip,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MessageScaffold extends StatelessWidget {
  const _MessageScaffold({
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.inkDim, fontSize: 16),
                ),
                const SizedBox(height: 20),
                FilledButton(onPressed: onAction, child: Text(actionLabel)),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(AppLocalizations.of(context).captureBack),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
