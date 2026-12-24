import 'dart:io';
import 'dart:typed_data';

import '../../../core/storage/intake_drafts.dart';
import '../../../core/storage/intake_manifest.dart';
import '../domain/intake_rules.dart';
import '../domain/pano_probe.dart';
import 'intake_picker.dart';

/// Only an accepted item with a completed private copy is eligible.
class IntakeItem implements IntakeSource {
  const IntakeItem(this.index, this.probe, this.verdict, this.file);
  @override
  final int index;
  final PanoProbe probe;
  final IntakeVerdict verdict;
  @override
  final File? file;
  @override
  bool get accepted => verdict.accepted && file != null;
  @override
  int get sizeBytes => probe.sizeBytes;
}

/// Sequential bounded copies. No user-provided name becomes a path.
class IntakeFiles {
  IntakeFiles(Directory documents, {required String ownerId})
    : _draft = IntakeDraft(documents, ownerId);

  final IntakeDraft _draft;
  String get assetId => _draft.assetId;
  final _items = <int, IntakeItem>{};
  int _count = 0;
  bool _closed = false;

  void _check() {
    if (_closed) throw StateError('Selection closed');
  }

  static String _extension(PanoProbe probe) {
    final ext = probe.fileName.trimRight().toLowerCase().split('.').last;
    if (probe.format == PanoFormat.unknown ||
        (probe.format == PanoFormat.heic && ext == 'heif')) {
      return ext;
    }
    return probe.format.extension;
  }

  Future<IntakeItem> add(PickedFile source) async {
    _check();
    final index = ++_count;
    final number = index.toString().padLeft(3, '0');
    final name = source.name.replaceAll('\\', '/').split('/').last;
    final expected = source.sizeBytes;
    final prefix = BytesBuilder();
    final head = Uint8List(0);
    int total = 0;
    File? part;
    RandomAccessFile? output;
    Uint8List? header;

    IntakeItem item(PanoProbe probe, File? file) =>
        _items[index] = IntakeItem(index, probe, classify(probe), file);
    PanoProbe probe(Uint8List bytes, int size) =>
        probePano(bytes, fileName: name, sizeBytes: size);
    final early = probe(head, expected ?? 0);
    if (classify(early) == IntakeVerdict.rejectInsta360 ||
        classify(early) == IntakeVerdict.rejectTooLarge) {
      return item(early, null);
    }

    Future<void> begin(Uint8List bytes) async {
      _check();
      final file = _draft.file('$number.part');
      file.createSync(exclusive: true);
      part = file;
      output = await file.open(mode: FileMode.writeOnly);
      _check();
      await output!.writeFrom(bytes);
    }

    try {
      await for (final chunk in source.openRead()) {
        _check();
        total += chunk.length;
        if (total > kMaxPanoramaBytes) return item(probe(head, total), null);
        if (expected != null && expected > 0 && total > expected) {
          throw const FileSystemException('Picked file changed');
        }
        var offset = 0;
        if (header == null) {
          final remaining = kPanoProbeBytes - prefix.length;
          offset = chunk.length < remaining ? chunk.length : remaining;
          prefix.add(chunk.sublist(0, offset));
          if (prefix.length < kPanoProbeBytes) continue;
          header = prefix.takeBytes();
          final checked = probe(header, expected ?? total);
          if (!classify(checked).accepted) return item(checked, null);
          await begin(header);
        }
        if (offset < chunk.length) await output!.writeFrom(chunk, offset);
      }
      _check();
      if (total == 0 ||
          (expected != null && expected > 0 && total != expected)) {
        throw const FileSystemException('Incomplete file');
      }
      header ??= prefix.takeBytes();
      final checked = probe(header, total);
      if (!classify(checked).accepted) return item(checked, null);
      if (output == null) await begin(header);
      await output!.flush();
      await output!.close();
      output = null;
      _check();
      final target = _draft.file('$number.${_extension(checked)}');
      if (target.existsSync()) {
        throw const FileSystemException('Duplicate intake file');
      }
      final saved = part!.renameSync(target.path);
      part = null;
      return item(checked, saved);
    } finally {
      try {
        await output?.close();
      } finally {
        if (!_closed &&
            part != null &&
            _draft.file('$number.part').existsSync()) {
          part!.deleteSync();
        }
      }
    }
  }

  void remove(IntakeItem item) {
    _check();
    if (!identical(_items[item.index], item)) throw StateError('Unknown item');
    final file = item.file;
    if (file != null) {
      final safe = _draft.file(file.path.split('/').last);
      if (safe.path != file.path) throw StateError('Wrong folder');
      if (safe.existsSync()) safe.deleteSync();
    }
    _items.remove(item.index);
  }

  void close() {
    _closed = true;
    _items.clear();
    _draft.close();
  }
}
