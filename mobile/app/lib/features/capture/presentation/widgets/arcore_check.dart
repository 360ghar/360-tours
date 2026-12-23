import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/permissions/permission_rationale.dart';
import '../../domain/arcore_gate.dart';

class ArCoreCheck extends StatefulWidget {
  const ArCoreCheck({super.key});
  @override
  State<ArCoreCheck> createState() => _ArCoreCheckState();
}

class _ArCoreCheckState extends State<ArCoreCheck> with WidgetsBindingObserver {
  static const channel = MethodChannel('tours360/arcore');
  static final gate = ArCoreGate(
    const String.fromEnvironment('ARCORE_ALLOWLIST'),
  );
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
    if (checking) unawaited(cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (checking && state == AppLifecycleState.paused) unawaited(cancel());
  }

  Future<void> cancel() async {
    try {
      await channel.invokeMethod<void>('cancel');
    } on Exception {
      // A detached engine already stops its probe.
    }
  }

  Future<void> start() async {
    if (checking) return;
    setState(() {
      checking = true;
      status = 'Keep the phone in place and turn slowly.';
    });
    var result = 'Position check failed. Quick capture remains available.';
    try {
      final device = await channel.invokeMethod<String>('device');
      if (!mounted) return;
      if (device == null || !gate.eligible(device)) {
        result = 'This device is outside the tested model list.';
      } else if (await requestCameraWithRationale(
            context,
            const PluginPermissionGate(),
          ) &&
          mounted) {
        final sample = await channel.invokeMapMethod<String, dynamic>(
          'measure',
          device,
        );
        if (sample != null && gate.accepts(device, sample)) {
          result = 'Position check passed. Drift stayed within 10 cm.';
        }
      }
    } on Exception {
      result = 'Camera or Google Play Services for AR unavailable.';
    } finally {
      if (mounted) {
        setState(() {
          status = result;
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
