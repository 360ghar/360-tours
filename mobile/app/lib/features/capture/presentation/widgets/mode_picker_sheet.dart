import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/capture_mode.dart';

/// The localized name of [mode].
String captureModeName(AppLocalizations l, CaptureMode mode) => switch (mode) {
  CaptureMode.precise => l.modePrecise,
  CaptureMode.quick => l.modeQuick,
};

/// The one-line explanation of [mode].
String captureModeExplanation(AppLocalizations l, CaptureMode mode) =>
    switch (mode) {
      CaptureMode.precise => l.modePreciseExplanation,
      CaptureMode.quick => l.modeQuickExplanation,
    };

/// The localized text of [reason]. The native `CapabilityMsg.reason` never
/// reaches the UI (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log).
String modeBlockReasonText(AppLocalizations l, ModeBlockReason reason) =>
    switch (reason) {
      ModeBlockReason.needsIos16 => l.modeBlockNeedsIos16,
      ModeBlockReason.arkitUnavailable => l.modeBlockArkitUnavailable,
      ModeBlockReason.noUltraWideCamera => l.modeBlockNoUltraWideCamera,
      ModeBlockReason.noMotionSensors => l.modeBlockNoMotionSensors,
    };

/// The capture mode choice: both options, each with a one-line
/// explanation, no preselection and no "recommended" label. A mode that
/// cannot run is disabled and shows its reasons. Only a tap on an enabled
/// option calls [onPick]; the caller saves the mode. When one mode can run,
/// the picker still shows and waits for the tap (no default mode).
class ModePickerSheet extends StatelessWidget {
  const ModePickerSheet({
    super.key,
    required this.blocks,
    required this.onPick,
  });

  /// Block reasons per mode; an empty list means the mode can run.
  final Map<CaptureMode, List<ModeBlockReason>> blocks;
  final ValueChanged<CaptureMode> onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Material(
      color: AppColors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        // Large text, Hindi or a short screen can make the options taller
        // than the view: they scroll, so every mode stays reachable.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.modePickerTitle,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.modePickerBody,
                style: const TextStyle(fontSize: 14, color: AppColors.inkDim),
              ),
              const SizedBox(height: 16),
              for (final mode in CaptureMode.values) ...[
                _ModeOption(
                  mode: mode,
                  reasons: blocks[mode] ?? const [],
                  onTap: () => onPick(mode),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.mode,
    required this.reasons,
    required this.onTap,
  });

  final CaptureMode mode;
  final List<ModeBlockReason> reasons;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final enabled = reasons.isEmpty;
    final ink = enabled ? AppColors.ink : AppColors.inkFaint;
    return Material(
      color: AppColors.surfaceRaised,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('mode-option-${mode.wire}'),
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                mode == CaptureMode.precise
                    ? Icons.center_focus_strong
                    : Icons.panorama_wide_angle,
                color: enabled ? AppColors.accentDim : AppColors.inkFaint,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      captureModeName(l, mode),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      captureModeExplanation(l, mode),
                      style: TextStyle(fontSize: 14, color: ink),
                    ),
                    for (final reason in reasons)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          modeBlockReasonText(l, reason),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.danger,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (enabled)
                const Icon(Icons.chevron_right, color: AppColors.inkDim),
            ],
          ),
        ),
      ),
    );
  }
}
