import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/permissions/permission_rationale.dart';
import '../../../core/theme/app_theme.dart';
import 'capture_lab_controller.dart';

/// Capture lab (dev tool, tours v2 WS1 M1.0). Numeric guidance only, no
/// camera preview: aim at the target, then press Capture. Finish writes the
/// capture log and opens the share sheet with the session zip.
class CaptureLabScreen extends ConsumerStatefulWidget {
  const CaptureLabScreen({super.key});

  @override
  ConsumerState<CaptureLabScreen> createState() => _CaptureLabScreenState();
}

class _CaptureLabScreenState extends ConsumerState<CaptureLabScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(captureLabControllerProvider.notifier).loadCapability(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(captureLabControllerProvider);
    final c = ref.read(captureLabControllerProvider.notifier);
    final idle = s.phase == CaptureLabPhase.idle;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Capture lab')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RadioGroup<CaptureLabMode>(
            groupValue: s.mode,
            onChanged: (m) {
              if (m != null) c.selectMode(m);
            },
            child: Column(
              children: [
                for (final mode in CaptureLabMode.values)
                  RadioListTile<CaptureLabMode>(
                    key: ValueKey('mode-${mode.name}'),
                    value: mode,
                    enabled: idle && s.unavailableReason(mode) == null,
                    title: Text(mode.label),
                    subtitle: s.unavailableReason(mode) == null
                        ? null
                        : Text(
                            s.unavailableReason(mode)!,
                            style: const TextStyle(color: AppColors.inkDim),
                          ),
                  ),
              ],
            ),
          ),
          SwitchListTile(
            title: const Text('Tripod reference capture'),
            value: s.tripodReference,
            onChanged: idle ? c.setTripodReference : null,
          ),
          const SizedBox(height: 12),
          if (idle)
            FilledButton(
              onPressed: s.mode != null && s.unavailableReason(s.mode!) == null
                  ? () => c.start(
                      requestAndroidCamera: () => requestCameraWithRationale(
                        context,
                        ref.read(permissionGateProvider),
                      ),
                    )
                  : null,
              child: const Text('Start'),
            ),
          if (s.phase == CaptureLabPhase.starting)
            const Center(child: CircularProgressIndicator()),
          if (s.phase == CaptureLabPhase.running ||
              s.phase == CaptureLabPhase.busy)
            _RunningPanel(state: s, controller: c),
          if (s.phase == CaptureLabPhase.done) ...[
            Text(
              s.zipPath == null ? 'Not saved.' : 'Saved ${s.zipPath}',
              style: const TextStyle(color: AppColors.ink),
            ),
            const SizedBox(height: 12),
            if (s.zipPath != null)
              FilledButton.tonal(
                onPressed: c.shareAgain,
                child: const Text('Share again'),
              )
            else if (s.frameCount > 0)
              FilledButton.tonal(
                onPressed: c.retryExport,
                child: const Text('Save and share again'),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: c.reset,
              child: const Text('New session'),
            ),
          ],
          if (s.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                s.error!,
                key: const ValueKey('lab-error'),
                style: const TextStyle(color: AppColors.dangerStrong),
              ),
            ),
        ],
      ),
    );
  }
}

class _RunningPanel extends StatelessWidget {
  const _RunningPanel({required this.state, required this.controller});

  final CaptureLabState state;
  final CaptureLabController controller;

  String _deg(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)}°';

  @override
  Widget build(BuildContext context) {
    final s = state;
    final target = s.currentTarget;
    final busy = s.phase == CaptureLabPhase.busy;
    final dYaw = target == null || s.yawDeg == null
        ? null
        : _wrap(s.yawDeg! - target.yaw);
    final dPitch = target == null || s.pitchDeg == null
        ? null
        : s.pitchDeg! - target.pitch;
    const style = TextStyle(color: AppColors.ink, fontSize: 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          target == null
              ? 'All ${s.targets.length} targets done'
              : 'Target ${s.targetIndex + 1}/${s.targets.length}  '
                    'yaw ${_deg(target.yaw)}  pitch ${_deg(target.pitch)}',
          style: style,
        ),
        Text(
          'You  yaw ${_deg(s.yawDeg)}  pitch ${_deg(s.pitchDeg)}'
          '  (Δ ${_deg(dYaw)}, ${_deg(dPitch)})',
          style: style,
        ),
        Text(
          'Tracking ${s.trackingQuality ?? '—'}  ·  frames ${s.frameCount}'
          '${s.locked ? '  ·  locked' : ''}',
          style: const TextStyle(color: AppColors.inkDim),
        ),
        if (s.lockSummary != null)
          Text(s.lockSummary!, style: const TextStyle(color: AppColors.inkDim)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: busy || s.locked ? null : controller.lock,
              child: const Text('Lock'),
            ),
            FilledButton(
              onPressed: busy ? null : controller.capture,
              child: const Text('Capture'),
            ),
            OutlinedButton(
              onPressed: busy || target == null ? null : controller.skip,
              child: const Text('Skip'),
            ),
            FilledButton.tonal(
              onPressed: busy || s.frameCount == 0 ? null : controller.finish,
              child: const Text('Finish & share'),
            ),
            TextButton(
              onPressed: busy ? null : controller.reset,
              child: const Text('Discard'),
            ),
          ],
        ),
      ],
    );
  }

  static double _wrap(double deg) {
    var d = deg % 360;
    if (d > 180) d -= 360;
    return d;
  }
}
