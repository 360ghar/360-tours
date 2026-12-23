import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/models/wire_object.dart';
import '../../../core/models/world_input.dart';
import '../../../core/providers.dart';
import '../../../core/upload/upload_queue.dart';
import '../../assets/presentation/asset_providers.dart';

class WorldScreen extends ConsumerStatefulWidget {
  const WorldScreen({super.key, this.scan});
  final ({String owner, String path})? scan;
  @override
  ConsumerState<WorldScreen> createState() => _WorldScreenState();
}

class _WorldScreenState extends ConsumerState<WorldScreen> {
  static const camera = MethodChannel('tours360/walkthrough');
  late String mode = widget.scan == null ? '360' : 'roomplan';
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
          if (!await Permission.camera.request().isGranted) {
            throw StateError('Camera unavailable');
          }
          if (!mounted || ref.read(activeOwnerIdProvider) != owner) return;
          final data = await camera.invokeMapMethod<String, dynamic>('record');
          if (data == null) return;
          recording = File(data.identifier('path'));
          file = recording;
          final poses = data
              .field<List>('poses')
              .map((p) => Map<String, dynamic>.from(p as Map))
              .toList();
          if (poses.length < 2) {
            throw const FormatException('Insufficient tracking');
          }
          input = WorldInput.video(
            'phone',
            data.field<num>('duration_s'),
            poses: poses,
          );
        default:
          final plan = mode == 'roomplan';
          final ext = plan ? 'json' : 'mp4';
          input = plan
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
              allowedExtensions: [ext],
              compressionQuality: 0,
            );
            if (files.length != 1) return;
            final picked = files.single;
            if (!picked.name.toLowerCase().endsWith('.$ext') ||
                (picked.lengthSync() ?? 0) > (plan ? 16 << 20 : 4 << 30)) {
              throw const FormatException('Size or type');
            }
            temp = await Directory.systemTemp.createTemp('world-');
            file = File('${temp.path}/input.$ext');
            var total = 0;
            await picked
                .readAsByteStream()
                .map<List<int>>((chunk) {
                  total += chunk.length;
                  if (total > (plan ? 16 << 20 : 4 << 30)) {
                    throw const FormatException('Too large');
                  }
                  return chunk;
                })
                .pipe(file.openWrite());
          }
      }
      if (!mounted || ref.read(activeOwnerIdProvider) != owner) return;
      final id = await queue.submitWorld(owner, input, source: file);
      if (mounted && ref.read(activeOwnerIdProvider) == owner) {
        context.replace('/asset/$id');
      }
    } on Object {
      if (mounted) {
        setState(
          () => error = 'Could not start. Check camera access, file type, coordinates and duration.',
        );
      }
    } finally {
      try {
        if (temp != null) await temp.delete(recursive: true);
        if (recording != null) await recording.delete();
      } on FileSystemException {
        // Temporary copies are also removed by the OS.
      }
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(activeOwnerIdProvider);
    if (owner == null || widget.scan != null && owner != widget.scan!.owner) {
      return const Scaffold(body: Center(child: Text('Sign in as the owner.')));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Create a private model')),
      body: ListView(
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
                  if (Platform.isIOS) 'record': 'Record an ARKit walkthrough',
                  'drone': 'Drone exterior',
                  'roomplan': 'RoomPlan JSON',
                  'map': 'Map and building',
                }.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: busy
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
            const Text('MP4 only. Up to 4 GiB and 600 seconds.'),
            field('Duration in seconds'),
          ],
          if (mode == 'record')
            const Text(
              'Record in landscape. Camera poses are saved with the video. No microphone.',
            ),
          if (mode == 'roomplan')
            const Text(
              'Check the room outlines before confirming. The result is an AI visualisation — artist’s impression.',
            ),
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
                  : mode == 'record'
                  ? 'Open camera'
                  : mode == 'map' || widget.scan != null
                  ? 'Start'
                  : 'Choose file',
            ),
          ),
        ],
      ),
    );
  }
}
