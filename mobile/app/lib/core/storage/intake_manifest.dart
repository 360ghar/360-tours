import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../models/wire_object.dart';
import 'capture_paths.dart';
import 'intake_drafts.dart';

/// Implemented by an accepted local picker result. The queue never needs a
/// provider grant, an original filename or a dependency on a feature widget.
abstract interface class IntakeSource {
  int get index;
  File? get file;
  bool get accepted;
  int get sizeBytes;
}

/// The pending marker is the commit point of an approved upload. Before it
/// exists a selection is disposable. After it exists startup recovers the
/// same IDs, even if the directory move or either store write was interrupted.
class IntakeManifest {
  IntakeManifest._(this.directory, this._data, this.items);
  final Directory directory;
  final WireObject _data;
  final List<WireObject> items;

  static const _schema = 'tours360.gallery/1';
  static const _pending = '.queue.json';
  static const _saved = '.manifest.json';
  static const _marker = '.draft.json';
  static const _scratch = '.queue.tmp';
  static const _types = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'heic': 'image/heic',
    'heif': 'image/heif',
  };

  String get id => _data.identifier('asset_id');
  String get owner => _data.identifier('owner_id');
  String get flow => _data.identifier('receipt');
  String get assembly => _data.identifier('assembly');
  ScanAsset get asset => ScanAsset(
    id: id,
    ownerId: owner,
    name: _data.identifier('name'),
    createdAt: DateTime.parse(_data.identifier('created_at')),
    galleryUpload: true,
    status: AssetStatus.uploading,
    panoramaPath: items.first.identifier('path'),
  );
  static File _at(Directory d, String name) => File('${d.path}/$name');
  static Directory _destination(Directory root, String id) =>
      Directory('${root.path}/intake-$id');

  static Never _invalid() =>
      throw const FileSystemException('Invalid private selection');

  static WireObject _item(
    Directory directory,
    int index,
    String name,
    int size,
  ) {
    final ext = name.split('.').last;
    final type = _types[ext];
    if (type == null ||
        index < 1 ||
        name != '${index.toString().padLeft(3, '0')}.$ext' ||
        size <= 0 ||
        size > 200 * 1024 * 1024) {
      _invalid();
    }
    return {
      'index': index,
      'fileName': name,
      'sizeBytes': size,
      'contentType': type,
      'path': _at(directory, name).path,
    };
  }

  static IntakeManifest claim(
    Directory root,
    ScanAsset asset,
    List<IntakeSource> sources,
  ) {
    final drafts = Directory('${root.parent.path}/intake');
    final from = Directory('${drafts.path}/${asset.id}');
    final to = _destination(root, asset.id);
    if (asset.ownerId.isEmpty ||
        asset.name.trim().isEmpty ||
        asset.remoteTourId != null ||
        asset.published ||
        !IntakeDraft.owned(drafts, from, asset.ownerId) ||
        !isSafeCapturePath(to.path, root) ||
        FileSystemEntity.typeSync(to.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      _invalid();
    }
    final input = <WireObject>[];
    final expected = {_marker};
    for (final source in sources) {
      final file = source.file;
      if (!source.accepted ||
          file == null ||
          !isDirectChildOf(file.path, from) ||
          !isSafeCapturePath(file.path, from) ||
          !file.existsSync()) {
        _invalid();
      }
      final name = file.uri.pathSegments.last;
      if (!expected.add(name)) _invalid();
      if (file.lengthSync() != source.sizeBytes) _invalid();
      final item = _item(from, source.index, name, source.sizeBytes);
      input.add({
        'index': source.index,
        'fileName': name,
        'sizeBytes': item['sizeBytes'],
      });
    }
    if (input.isEmpty ||
        from
            .listSync(followLinks: false)
            .any(
              (f) => f is! File || !expected.contains(f.uri.pathSegments.last),
            )) {
      _invalid();
    }
    final data = jsonEncode({
      'schema': _schema,
      'owner_id': asset.ownerId,
      'asset_id': asset.id,
      'created_at': asset.createdAt.toIso8601String(),
      'name': asset.name,
      'share_by_link': true,
      'receipt': const Uuid().v4(),
      'assembly': const Uuid().v4(),
      'items': input,
    });
    if (utf8.encode(data).length > 2 * 1024 * 1024) _invalid();
    root.createSync(recursive: true);
    final temp = _at(from, _scratch)..createSync(exclusive: true);
    try {
      temp.writeAsStringSync(data, flush: true);
      temp.renameSync(_at(from, _pending).path);
    } on FileSystemException {
      if (temp.existsSync()) temp.deleteSync();
      rethrow;
    }
    return _move(root, from, asset.ownerId);
  }

  static IntakeManifest _move(Directory root, Directory from, String owner) {
    final to = _destination(
      root,
      from.uri.pathSegments.where((s) => s.isNotEmpty).last,
    );
    if (!IntakeDraft.owned(from.parent, from, owner) ||
        !isSafeCapturePath(to.path, root) ||
        FileSystemEntity.typeSync(to.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      _invalid();
    }
    root.createSync(recursive: true);
    from.renameSync(to.path);
    return _read(to, owner, _pending);
  }

  static IntakeManifest _read(Directory dir, String owner, String marker) {
    final file = _at(dir, marker);
    if (owner.isEmpty ||
        !isSafeCapturePath(file.path, dir.parent) ||
        !file.existsSync() ||
        file.lengthSync() > 2 * 1024 * 1024) {
      _invalid();
    }
    final data = jsonDecode(file.readAsStringSync()) as WireObject;
    final id = data.identifier('asset_id');
    if (data['schema'] != _schema ||
        data['share_by_link'] != true ||
        data['owner_id'] != owner ||
        !IntakeDraft.validId(id) ||
        !IntakeDraft.validId(data.identifier('receipt')) ||
        !IntakeDraft.validId(data.identifier('assembly')) ||
        dir.path != _destination(dir.parent, id).path) {
      _invalid();
    }
    final ids = <int>{};
    final items = data.objects('items', (row) {
      final index = row.field<int>('index');
      if (!ids.add(index)) _invalid();
      return _item(
        dir,
        index,
        row.identifier('fileName'),
        row.field<int>('sizeBytes'),
      );
    });
    if (items.isEmpty) _invalid();
    final result = IntakeManifest._(dir, data, items);
    if (marker == _pending && _at(dir, _marker).existsSync()) {
      final draft = _at(dir, _marker);
      if (!isSafeCapturePath(draft.path, dir)) _invalid();
      draft.deleteSync();
    }
    return result;
  }

  /// Mark the job durable only after both local writes finish.
  void finish() {
    final pending = _at(directory, _pending);
    if (pending.existsSync()) pending.renameSync(_at(directory, _saved).path);
  }

  /// Re-derive and verify the path for each transfer. A serialized job
  /// cannot direct a PUT at a file outside this selection.
  static File source(Directory root, WireObject job, WireObject item) {
    final id = job.identifier('assetId');
    if (!IntakeDraft.validId(id)) _invalid();
    final dir = _destination(root, id);
    final manifest = _read(dir, job.identifier('ownerId'), _saved);
    final trusted = manifest.items
        .where((i) => i['index'] == item['index'])
        .singleOrNull;
    if (manifest.flow != job['flowId'] ||
        trusted == null ||
        trusted.entries.any((e) => item[e.key] != e.value)) {
      _invalid();
    }
    final file = File(trusted.identifier('path'));
    if (!isSafeCapturePath(file.path, root) ||
        !file.existsSync() ||
        file.lengthSync() != trusted['sizeBytes']) {
      _invalid();
    }
    return file;
  }

  static Iterable<IntakeManifest> recover(Directory root, String owner) sync* {
    final drafts = Directory('${root.parent.path}/intake');
    for (final parent in [root, drafts]) {
      if (!isSafeCapturePath(parent.path, parent.parent) ||
          !parent.existsSync()) {
        continue;
      }
      for (final dir
          in parent.listSync(followLinks: false).whereType<Directory>()) {
        try {
          final file = _at(dir, _pending);
          if (!isSafeCapturePath(file.path, parent) || !file.existsSync()) {
            continue;
          }
          yield parent == root
              ? _read(dir, owner, _pending)
              : _move(root, dir, owner);
        } on Object {
          // Corrupt, foreign and linked folders never authorize uploads.
          continue;
        }
      }
    }
  }

  static void remove(Directory root, String id, String owner) {
    if (!IntakeDraft.validId(id)) return;
    final dir = _destination(root, id);
    try {
      final marker = _at(dir, _saved).existsSync() ? _saved : _pending;
      final manifest = _read(dir, owner, marker);
      manifest.finish();
      final paths = manifest.items
          .map((item) => item.identifier('path'))
          .toSet();
      final saved = _at(dir, _saved);
      final files = dir
          .listSync(followLinks: false)
          .where((f) => f.path != saved.path)
          .toList();
      if (files.any((f) => f is! File || !paths.contains(f.path))) return;
      for (final f in files) {
        f.deleteSync();
      }
      saved.deleteSync();
      dir.deleteSync();
    } on Object {
      // A missing or damaged manifest does not prove ownership.
    }
  }

  static void purge(Directory root, String owner) {
    // Include a handoff interrupted before its first local store write.
    for (final pending in recover(root, owner)) {
      remove(root, pending.id, owner);
    }
    if (!isSafeCapturePath(root.path, root.parent) || !root.existsSync()) {
      return;
    }
    for (final dir
        in root.listSync(followLinks: false).whereType<Directory>()) {
      final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (name.startsWith('intake-')) remove(root, name.substring(7), owner);
    }
  }
}
