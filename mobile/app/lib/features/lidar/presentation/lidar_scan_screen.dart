import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lidar_scanner/lidar_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/models/room_plan_input.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../assets/presentation/asset_providers.dart';

final lidarCapabilityProvider = FutureProvider.autoDispose(
  (ref) => LidarScanner.checkCapability(),
);

/// LiDAR room scan via Apple RoomPlan. Unsupported devices get an honest
/// explanation and the guided-photo path instead.
class LidarScanScreen extends ConsumerWidget {
  const LidarScanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(activeOwnerIdProvider);
    if (owner == null || owner.isEmpty) {
      return const Scaffold(body: Center(child: Text('Sign in to scan.')));
    }
    // Remount on account transitions so measurements, native callbacks
    // and a pending export cannot follow a session into another account.
    return _OwnerScan(key: ValueKey(owner), owner: owner);
  }
}

class _OwnerScan extends ConsumerStatefulWidget {
  const _OwnerScan({super.key, required this.owner});
  final String owner;
  @override
  ConsumerState<_OwnerScan> createState() => _LidarScanScreenState();
}

class _LidarScanScreenState extends ConsumerState<_OwnerScan> {
  StreamSubscription<LidarScanEvent>? _events;
  LidarScanEvent? _lastEvent;
  LidarScanResult? _result;
  List<Measurement> _measurements = const [];
  bool _consent = false;
  bool _buildable = false;
  bool _scanning = false;
  bool _stopping = false;
  bool get _current =>
      mounted && ref.read(activeOwnerIdProvider) == widget.owner;
  String? _error;

  @override
  void dispose() {
    _events?.cancel();
    // If the route is popped mid-scan the full-screen native RoomPlan modal
    // is only dismissed via its native Done button; explicitly stop the
    // session so the native side releases the camera capture session.
    if (_scanning && !_stopping) {
      unawaited(LidarScanner.stopScan().then((_) {}).catchError((Object _) {}));
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (!_current || !_consent || _scanning || _stopping) return;
    setState(() {
      _consent = false;
      _buildable = false;
      _lastEvent = null;
      _scanning = true;
      _error = null;
      _result = null;
      _measurements = const [];
    });
    try {
      _events = LidarScanner.scanEvents().listen((e) {
        if (!_current) return;
        setState(() => _lastEvent = e);
        if (e.phase == 'error') {
          _events?.cancel();
          _events = null;
          setState(() {
            _scanning = false;
            _error = e.instruction ?? 'The scan session failed. Try again.';
          });
          return;
        }
        // Native Done button ends the session; collect the result.
        if (e.phase == 'finished' && _scanning) _stop();
      });
      await LidarScanner.startScan();
    } catch (e) {
      if (!_current) return;
      setState(() {
        _scanning = false;
        _error = 'Could not start the scan: $e';
      });
    }
  }

  Future<void> _share() async {
    final result = _result;
    if (!_current || result == null) return;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(result.usdzPath)],
          subject: 'LiDAR room scan',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not share the scan: $e')));
      }
    }
  }

  Future<void> _stop() async {
    if (!_current || _stopping) return;
    _stopping = true;
    try {
      final result = await LidarScanner.stopScan();
      if (!_current) return;
      final source = File(result.roomJsonPath);
      final buildable = await supportsRoomPlanBuild(source, captured: true);
      List<Measurement> measurements = const [];
      // The USDZ export is independent of the optional geometry JSON.
      try {
        if (await source.length() <= 16 << 20) {
          measurements = await LidarScanner.getMeasurements(
            result.roomJsonPath,
          );
        }
      } on Object {
        // Keep the 3D scan available if this RoomPlan version differs.
      }
      if (!_current) return;
      setState(() {
        _scanning = false;
        _result = result;
        _buildable = buildable;
        _measurements = measurements;
      });
    } catch (e) {
      if (!_current) return;
      setState(() {
        _scanning = false;
        _error = 'Scan failed: $e';
      });
    } finally {
      _stopping = false;
      await _events?.cancel();
      _events = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final capability = ref.watch(lidarCapabilityProvider);
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('LiDAR scan')),
      body: capability.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Unsupported(reason: '$e'),
        data: (cap) => !cap.supported || !cap.roomPlanAvailable
            ? _Unsupported(reason: cap.reason ?? 'Not supported here.')
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    _scanning
                        ? 'Walk the room slowly.'
                        : _result != null
                        ? 'Room captured.'
                        : 'True-to-scale room capture.',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _scanning
                        ? (_lastEvent?.instruction ??
                              'Point the camera along the walls; corners '
                                  'matter most.')
                        : 'Uses the LiDAR sensor to build a parametric '
                              'room model with real measurements '
                              '(±2 cm class accuracy).',
                    style: const TextStyle(
                      color: AppColors.inkDim,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_scanning && _lastEvent != null) ...[
                    LinearProgressIndicator(
                      value: _lastEvent!.progress.clamp(0, 1),
                      minHeight: 6,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${_lastEvent!.wallCount} walls detected',
                      style: const TextStyle(
                        color: AppColors.inkDim,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.dangerStrong),
                    ),
                  if (_measurements.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    for (final m in _measurements)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.label,
                                style: const TextStyle(color: AppColors.ink),
                              ),
                            ),
                            Text(
                              '${m.meters.toStringAsFixed(2)} m',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              m.accuracy == 'lidar' ? '±2 cm' : 'estimate',
                              style: const TextStyle(
                                color: AppColors.inkFaint,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (_result != null) ...[
                    if (!_buildable)
                      Text(l.captureLidarMissingGeometry)
                    else
                      OutlinedButton(
                        onPressed: () => context.push(
                          '/world',
                          extra: (
                            owner: widget.owner,
                            path: _result!.roomJsonPath,
                          ),
                        ),
                        child: const Text('Build from this RoomPlan scan'),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _share,
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Share 3D scan'),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (!_scanning)
                    CheckboxListTile(
                      value: _consent,
                      onChanged: (checked) =>
                          setState(() => _consent = checked ?? false),
                      title: Text(l.captureLidarConsent),
                      subtitle: Text(l.captureLidarPrivacy),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _scanning
                          ? _stop
                          : _consent
                          ? _start
                          : null,
                      child: Text(
                        _scanning
                            ? 'Finish scan'
                            : _result != null
                            ? 'Scan again'
                            : 'Start scanning',
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Unsupported extends StatelessWidget {
  const _Unsupported({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(
            'LiDAR not available on this device.',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
          ),
          const SizedBox(height: 10),
          Text(
            reason,
            style: const TextStyle(color: AppColors.inkDim, height: 1.45),
          ),
          const SizedBox(height: 6),
          const Text(
            'iPhone Pro models (12 Pro and later) carry the LiDAR sensor. '
            'The guided photo scan works everywhere and produces the same '
            'shareable tour.',
            style: TextStyle(color: AppColors.inkDim, height: 1.45),
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.go('/capture'),
              child: const Text('Use guided photo scan'),
            ),
          ),
        ],
      ),
    );
  }
}
