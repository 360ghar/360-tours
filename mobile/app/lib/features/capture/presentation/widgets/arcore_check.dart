import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pano_capture/pano_capture.dart';

import '../../../../core/permissions/permission_rationale.dart';
import '../../domain/arcore_gate.dart';

class ArCoreCheck extends StatefulWidget {
  const ArCoreCheck({
    super.key,
    this.allowlist = const String.fromEnvironment('ARCORE_ALLOWLIST'),
    this.permissions = const PluginPermissionGate(),
  });
  final String allowlist;
  final PermissionGate permissions;

  @override
  State<ArCoreCheck> createState() => _ArCoreCheckState();
}

class _ArCoreCheckState extends State<ArCoreCheck> with WidgetsBindingObserver {
  static const ar = PanoArCore();
  int _generation = 0;
  bool _measuring = false;
  Future<void>? _cancelling;
  bool checking = false;
  String status =
      'Turn at least 45° in place for three seconds. No video is saved.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    if (_measuring && _cancelling == null) unawaited(cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!checking || state != AppLifecycleState.paused) return;
    _generation++;
    if (_measuring) {
      // Keep this tile busy until the native measurement and its cancellation
      // have both settled. A stale completion cannot consume a new tap.
      _cancelling ??= cancel();
      setState(() => status = 'Stopping position check…');
      return;
    }
    setState(() {
      checking = false;
      status = 'Check interrupted. Tap to try again.';
    });
  }

  Future<void> cancel() async {
    try {
      await ar.cancel();
    } on Exception {
      // A detached engine already stops its probe.
    }
  }

  Future<void> start() async {
    if (checking || _measuring) return;
    final generation = ++_generation;
    final gate = ArCoreGate(widget.allowlist);
    var started = false;
    bool active() => mounted && _generation == generation;
    setState(() {
      checking = true;
      status = 'Keep the phone in place and turn slowly.';
    });
    var result = 'Position check failed. Quick capture remains available.';
    try {
      final device = await ar.device();
      if (!mounted || !active()) return;
      if (device == null || !gate.eligible(device)) {
        result = 'This device is outside the tested model list.';
      } else if (await requestCameraWithRationale(
            context,
            widget.permissions,
          ) &&
          active()) {
        started = _measuring = true;
        final sample = await ar.measure(device);
        if (sample != null && gate.accepts(device, sample)) {
          result = 'Position check passed. Drift stayed within 10 cm.';
        }
      }
    } on Exception {
      result = 'Camera or Google Play Services for AR unavailable.';
    } finally {
      if (started) {
        if (_cancelling case final pending?) await pending;
        _cancelling = null;
        _measuring = false;
      }
      if (mounted && (active() || started)) {
        setState(() {
          status = active() ? result : 'Check interrupted. Tap to try again.';
          checking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.screen_rotation),
    title: const Text('ARCore position check'),
    subtitle: Text(status),
    trailing: checking ? const CircularProgressIndicator() : null,
    onTap: checking ? null : start,
  );
}
