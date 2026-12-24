import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../data/capture_mode_store.dart';
import '../data/capture_providers.dart';
import '../data/pano_capture_provider.dart';
import '../domain/capture_mode.dart';
import 'capture_access.dart';
import 'capture_screen.dart';
import 'guided_capture_controller.dart';
import 'guided_capture_screen.dart';
import 'widgets/guided_cards.dart';
import 'widgets/mode_picker_sheet.dart';

/// `/capture?assetId=&propertyId=` (ExecPlan `ws1-m1-1-capture-ux.md`, U1).
///
/// Opens the legacy [CaptureScreen] when the kill switch
/// (`guidedCaptureEnabledProvider`) is off, when the plugin capability is
/// unknown, or when neither mode can run.
/// Otherwise the guided flow: a stored guided session first (resume or
/// discard), then the mode rule. The stored mode, when it can run, opens
/// [GuidedCaptureScreen] with a "Change" chip; with no stored mode, or a
/// stored mode that cannot run, [ModePickerSheet] asks. The app never picks
/// a mode, also when only one can run: only a tap saves the mode.
class CaptureEntryScreen extends ConsumerWidget {
  const CaptureEntryScreen({super.key, this.assetId, this.propertyId});

  /// When set, the capture becomes a new room of this asset.
  final String? assetId;

  /// Property to preselect for a new tour.
  final int? propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => CaptureAccess(
    child: _CaptureChoice(assetId: assetId, propertyId: propertyId),
  );
}

class _CaptureChoice extends ConsumerWidget {
  const _CaptureChoice({this.assetId, this.propertyId});
  final String? assetId;
  final int? propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final legacy = CaptureScreen(assetId: assetId, propertyId: propertyId);
    // Decide the legacy cases before the guided controller exists: its
    // launch check reads the store and can clear a stored record.
    if (!ref.watch(guidedCaptureEnabledProvider)) return legacy;
    return ref
        .watch(captureCapabilityProvider)
        .when(
          loading: () =>
              const Scaffold(backgroundColor: Colors.black, body: GuidedBusy()),
          error: (_, _) => legacy,
          data: (cap) {
            if (cap == null) return legacy;
            final blocks = modeBlocksOf(cap);
            if (blocks.values.every((r) => r.isNotEmpty)) return legacy;
            if (cap.device.platform == 'android') {
              blocks.removeWhere((_, reasons) => reasons.isNotEmpty);
            }
            return _GuidedEntry(
              android: cap.device.platform == 'android',
              blocks: blocks,
              assetId: assetId,
              propertyId: propertyId,
            );
          },
        );
  }
}

enum _Step { checking, picker, capture, standard }

class _GuidedEntry extends ConsumerStatefulWidget {
  const _GuidedEntry({
    required this.android,
    required this.blocks,
    required this.assetId,
    required this.propertyId,
  });

  final bool android;
  final Map<CaptureMode, List<ModeBlockReason>> blocks;
  final String? assetId;
  final int? propertyId;

  @override
  ConsumerState<_GuidedEntry> createState() => _GuidedEntryState();
}

class _GuidedEntryState extends ConsumerState<_GuidedEntry> {
  _Step _step = _Step.checking;
  CaptureMode? _mode;
  bool _fromStore = false;
  bool _resumed = false;

  /// The room parent and property of the capture: the route's, or the
  /// stored session's after a resume.
  late String? _assetId = widget.assetId;
  late int? _propertyId = widget.propertyId;

  /// A new value builds a new [GuidedCaptureScreen] (a new session).
  int _generation = 0;

  GuidedCaptureController get _c =>
      ref.read(guidedCaptureControllerProvider.notifier);

  bool _runs(CaptureMode m) => widget.blocks[m]?.isEmpty ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  /// The stored guided session first, then the mode rule.
  Future<void> _begin() async {
    await _c.resumeCheck;
    if (!mounted) return;
    final s = ref.read(guidedCaptureControllerProvider);
    final offer = s.resumeOffer;
    if (offer != null) return _offerResume(offer);
    if (s.error == GuidedError.resumeUnavailable) await _showResumeFailed();
    await _chooseMode();
  }

  Future<void> _offerResume(GuidedResumeOffer offer) async {
    final l = AppLocalizations.of(context);
    final resume = await showDialog<bool>(
      context: context,
      // Only the Discard button may delete the stored capture.
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l.captureResumeOfferTitle),
          content: Text(
            l.captureResumeOfferBody(offer.frameCount, offer.total),
          ),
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
    if (!resume) return _newCapture();
    // The stored session keeps its mode, room parent and property; the
    // mode store does not change.
    setState(() {
      _mode = offer.mode;
      _fromStore = false;
      _resumed = true;
      _assetId = offer.record.intoAssetId;
      _propertyId = offer.record.propertyId;
      _generation++;
      _step = _Step.capture;
    });
  }

  Future<void> _showResumeFailed() async {
    final l = AppLocalizations.of(context);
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

  /// The stored mode when it can run (with the "Change" chip); else the
  /// picker. A stored mode that cannot run is never replaced on its own.
  Future<void> _chooseMode() async {
    final stored = await ref.read(captureModeStoreProvider).load();
    if (!mounted) return;
    setState(() {
      _resumed = false;
      _assetId = widget.assetId;
      _propertyId = widget.propertyId;
      if (stored != null && _runs(stored)) {
        _mode = stored;
        _fromStore = true;
        _generation++;
        _step = _Step.capture;
      } else {
        _step = _Step.picker;
      }
    });
  }

  /// A user tap: the only place that saves the mode.
  Future<void> _pick(CaptureMode mode) async {
    if (!_runs(mode)) return;
    await ref.read(captureModeStoreProvider).save(mode);
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _fromStore = false;
      _generation++;
      _step = _Step.capture;
    });
  }

  // A host may discover missing Camera2 metadata only after binding
  // the lens. Forget the cached capability, retaining the user's saved mode.
  Future<void> _fallback() async {
    await _c.discard();
    if (!mounted) return;
    setState(() => _step = _Step.standard);
    ref.invalidate(captureCapabilityProvider);
  }

  /// "Change" before the first photo: end this session, ask again.
  Future<void> _changeMode() async {
    await _c.discard();
    if (mounted) setState(() => _step = _Step.picker);
  }

  /// Discard the current or stored session, then the mode rule.
  Future<void> _newCapture() async {
    await _c.discard();
    if (mounted) await _chooseMode();
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the autoDispose controller alive from the resume check to the
    // end of the capture.
    ref.watch(guidedCaptureControllerProvider);
    switch (_step) {
      case _Step.standard:
        return CaptureScreen(assetId: _assetId, propertyId: _propertyId);
      case _Step.checking:
        return const Scaffold(
          backgroundColor: Colors.black,
          body: GuidedBusy(),
        );
      case _Step.picker:
        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              SafeArea(
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: AppLocalizations.of(context).captureCancel,
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: ModePickerSheet(blocks: widget.blocks, onPick: _pick),
              ),
            ],
          ),
        );
      case _Step.capture:
        return GuidedCaptureScreen(
          key: ValueKey(_generation),
          mode: _mode!,
          assetId: _assetId,
          propertyId: _propertyId,
          resumed: _resumed,
          showModeChip: _fromStore,
          onChangeMode: _changeMode,
          onNewCapture: _newCapture,
          onStandardCamera: widget.android && !_resumed ? _fallback : null,
        );
    }
  }
}
