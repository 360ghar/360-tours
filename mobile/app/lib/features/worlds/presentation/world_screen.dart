import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/room_plan_input.dart';
import '../../../core/models/wire_object.dart';
import '../../../core/models/world_input.dart';
import '../../../core/permissions/permission_rationale.dart';
import '../../../core/providers.dart';
import '../../../core/upload/upload_queue.dart';
import '../../../l10n/app_localizations.dart';
import '../../assets/presentation/asset_providers.dart';
import '../../capture/domain/arcore_gate.dart';
import '../data/walkthrough.dart';
import 'recording_review.dart';

class WorldScreen extends ConsumerStatefulWidget {
  const WorldScreen({super.key, this.scan, this.walkthrough = false});
  final bool walkthrough;
  final ({String owner, String path})? scan;
  @override
  ConsumerState<WorldScreen> createState() => _WorldScreenState();
}

class _WorldScreenState extends ConsumerState<WorldScreen>
    with WidgetsBindingObserver {
  static const ar = MethodChannel('tours360/arcore');
  static final gate = ArCoreGate(
    const String.fromEnvironment('ARCORE_ALLOWLIST'),
  );
  bool checking = false;
  bool ready = false;
  final walk = Walkthrough();
  Uint8List? preview;

  bool authorized(String owner) =>
      mounted && consent && ref.read(activeOwnerIdProvider) == owner;

  Future<void> signal(String method) async {
    try {
      if (checking) return await ar.invokeMethod<void>(method);
      if (method == 'cancel') await walk.cancelIos();
    } on Exception {
      // Engine detach cancels the active worker.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) unawaited(signal('cancel'));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(signal('cancel'));
    unawaited(walk.discard());
    super.dispose();
  }

  Future<Map<String, dynamic>?> androidWalk(String owner) async {
    final model = await ar.invokeMethod<String>('device');
    if (model == null || !gate.eligible(model)) {
      throw StateError('Unverified device');
    }
    if (!mounted || !authorized(owner)) return null;
    final granted = await requestCameraWithRationale(
      context,
      ref.read(permissionGateProvider),
    );
    if (!granted || !authorized(owner)) return null;
    WidgetsBinding.instance.addObserver(this);
    setState(() => checking = true);
    ar.setMethodCallHandler((call) async {
      if (authorized(owner) && call.method == 'recording') {
        final sample = call.arguments as Map;
        setState(() {
          preview = sample['bytes'] as Uint8List;
          ready = sample['ready'] == true;
        });
      }
    });
    try {
      final data = await ar.invokeMapMethod<String, dynamic>('record', model);
      if (data == null && authorized(owner)) {
        setState(
          () => error = 'No video saved. Keep the phone in place during the 45° turn and maintain tracking.',
        );
      }
      return data;
    } finally {
      ar.setMethodCallHandler(null);
      WidgetsBinding.instance.removeObserver(this);
      if (mounted) {
        setState(() {
          checking = false;
          ready = false;
          preview = null;
        });
      }
    }
  }

  late String mode = widget.scan != null
      ? 'roomplan'
      : widget.walkthrough
      ? 'record'
      : '360';
  final fields = <String, String>{};
  bool consent = false;
  bool busy = false;
  String? error;

  num number(String name) => num.parse(fields[name]?.trim() ?? '');
  Widget field(String name) => TextFormField(
    key: ValueKey(name),
    initialValue: fields[name],
    enabled: !busy,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    decoration: InputDecoration(labelText: name),
    onChanged: (value) => fields[name] = value,
  );
  Future<void> submit(String owner) async {
    if (busy || !consent) return;
    setState(() {
      busy = true;
      error = null;
    });
    Directory? temp;
    File? recording;
    try {
      final queue = ref.read(uploadQueueProvider);
      late final WorldInput input;
      File? file;
      switch (mode) {
        case 'map':
          input = WorldInput.map(
            int.parse(fields['Floors'] ?? ''),
            int.parse(fields['Unit floor (ground = 0)'] ?? ''),
            number('Latitude'),
            number('Longitude'),
          );
        case 'record':
          if (walk.pending case final saved?) {
            if (saved.owner != owner) return;
            file = recording = saved.file;
            input = saved.input;
            break;
          }
          if (defaultTargetPlatform == TargetPlatform.iOS &&
              !await requestCameraWithRationale(
                context,
                ref.read(permissionGateProvider),
              )) {
            throw StateError('Camera unavailable');
          }
          if (!authorized(owner)) return;
          final data = defaultTargetPlatform == TargetPlatform.android
              ? await androidWalk(owner)
              : await walk.recordIos();
          if (data == null) return;
          recording = File(data.identifier('path'));
          file = recording;
          input = Walkthrough.input(data);
        default:
          input = mode == 'roomplan'
              ? const WorldInput.roomPlan()
              : WorldInput.video(
                  mode,
                  number('Duration in seconds'),
                  lat: mode == 'drone' ? number('Latitude') : null,
                  lng: mode == 'drone' ? number('Longitude') : null,
                );
          if (widget.scan case final scan?) {
            if (scan.owner != owner) return;
            file = File(scan.path);
          } else {
            final files = await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: input.extensions,
              compressionQuality: 0,
            );
            if (!authorized(owner) || files.length != 1) return;
            final picked = files.single;
            final type = input.sourceFor(picked.name);
            if ((picked.lengthSync() ?? 0) > type.maxBytes) {
              throw const FormatException('Size or type');
            }
            temp = await Directory.systemTemp.createTemp('world-');
            file = File('${temp.path}/input.${type.name}');
            var total = 0;
            await picked
                .readAsByteStream()
                .map<List<int>>((chunk) {
                  total += chunk.length;
                  if (!authorized(owner) || total > type.maxBytes) {
                    throw const FormatException('Too large');
                  }
                  return chunk;
                })
                .pipe(file.openWrite());
          }
      }
      if (mode == 'roomplan' &&
          !await supportsRoomPlanBuild(file!, captured: widget.scan != null)) {
        if (mounted && ref.read(activeOwnerIdProvider) == owner) {
          setState(
            () =>
                error = AppLocalizations.of(context).cloudRoomPlanInvalidInput,
          );
        }
        return;
      }
      // Any account transition clears consent, including a sign-out and
      // sign-in as the same person while a native picker is still open.
      if (!authorized(owner)) return;
      if (recording != null) {
        walk.pending = (owner: owner, file: recording, input: input);
        if (input.insufficientMotion) return;
      }
      final id = await queue.submitWorld(owner, input, source: file);
      walk.pending = null;
      if (mounted && authorized(owner)) context.replace('/asset/$id');
    } on Object {
      if (authorized(owner)) {
        setState(
          () => error = walk.pending != null
              ? 'Could not import the video. Retry before leaving to keep this recording.'
              : 'Could not start. Check camera access, file type, coordinates and duration.',
        );
      }
    } finally {
      try {
        if (temp != null) await temp.delete(recursive: true);
        if (recording != null && walk.pending == null) await recording.delete();
      } on FileSystemException {
        // Temporary copies are also removed by the OS.
      }
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(activeOwnerIdProvider, (previous, next) {
      if (previous != next) {
        unawaited(signal('cancel'));
        unawaited(walk.discard());
        setState(() {
          consent = false;
          fields.clear();
          error = null;
          preview = null;
        });
      }
    });
    final owner = ref.watch(activeOwnerIdProvider);
    if (owner == null || widget.scan != null && owner != widget.scan!.owner) {
      return const Scaffold(body: Center(child: Text('Sign in as the owner.')));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Create a private model')),
      body: ListView(
        key: ValueKey(owner),
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.scan == null)
            DropdownButton<String>(
              value: mode,
              isExpanded: true,
              items: [
                for (final entry in {
                  '360': '360° video',
                  'phone': 'Phone video',
                  if (defaultTargetPlatform == TargetPlatform.iOS)
                    'record': 'Record an ARKit walkthrough',
                  if (defaultTargetPlatform == TargetPlatform.android &&
                      gate.devices.isNotEmpty)
                    'record': 'Record an ARCore walkthrough',
                  'drone': 'Drone exterior',
                  'roomplan': 'RoomPlan JSON',
                  'map': 'Map and building',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: busy || walk.pending != null
                  ? null
                  : (v) => setState(() {
                      mode = v!;
                      consent = false;
                      error = null;
                    }),
            )
          else
            const Text('Import this LiDAR scan'),
          if (mode == 'map') ...[
            field('Floors'),
            field('Unit floor (ground = 0)'),
            const Text('Footprints © OpenStreetMap contributors'),
          ],
          if (mode == 'map' || mode == 'drone') ...[
            field('Latitude'),
            field('Longitude'),
          ],
          if (const {'360', 'drone', 'phone'}.contains(mode)) ...[
            if (mode == 'phone')
              Text(AppLocalizations.of(context).capturePhoneFilesGuide)
            else
              const Text('MP4 only. Up to 4 GiB. Duration 2 to 600 seconds.'),
            field('Duration in seconds'),
          ],
          if (mode == 'record')
            Text(AppLocalizations.of(context).captureWalkGuide),
          if (defaultTargetPlatform == TargetPlatform.android &&
              mode == 'record') ...[
            const Text(
              'Turn 45° in place for three seconds. Recording starts only if drift stays within 10 cm.',
            ),
            if (checking) ...[
              if (preview case final bytes?)
                Image.memory(bytes, height: 140, gaplessPlayback: true),
              Text(
                preview != null
                    ? 'Recording — walk slowly.'
                    : 'Checking position…',
              ),
              if (preview != null)
                FilledButton(
                  onPressed: ready ? () => signal('finish') : null,
                  child: const Text('Finish recording'),
                ),
              TextButton(
                onPressed: () => signal('cancel'),
                child: const Text('Discard'),
              ),
            ],
          ],
          if (mode == 'roomplan')
            const Text(
              'Check the room outlines before confirming. The result is an AI visualisation — artist’s impression.',
            ),
          if (walk.pending?.input.insufficientMotion == true)
            RecordingReview(
              walk: walk,
              owner: owner,
              current: () => authorized(owner),
            )
          else ...[
            CheckboxListTile(
              value: consent,
              onChanged: busy
                  ? null
                  : (value) => setState(() => consent = value ?? false),
              title: const Text('I have permission to process this property.'),
              subtitle: const Text(
                'I agree to private cloud upload and processing, including poses or location if supplied. Builds may use credits. Nothing is published automatically.',
              ),
            ),
            if (error != null) Text(error!),
            FilledButton(
              onPressed: busy || !consent ? null : () => submit(owner),
              child: Text(
                busy
                    ? 'Preparing…'
                    : walk.pending != null
                    ? 'Retry import'
                    : mode == 'record'
                    ? 'Open camera'
                    : mode == 'map' || widget.scan != null
                    ? 'Start'
                    : 'Choose file',
              ),
            ),
          ],
          if (walk.pending != null && !busy)
            TextButton(
              onPressed: () {
                unawaited(walk.discard());
                setState(() {
                  error = null;
                  consent = false;
                });
              },
              child: const Text('Discard recording'),
            ),
        ],
      ),
    );
  }
}
