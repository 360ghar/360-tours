import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import 'capture_paths.dart';

/// Local-only selection. An upload handoff must retire the draft marker
/// before a queued asset can own the files. Never sweep unmarked folders.
class IntakeDraft {
  IntakeDraft(Directory documents, this.ownerId)
    : root = Directory('${documents.path}/intake') {
    if (ownerId.isEmpty) throw ArgumentError('Missing owner');
  }

  final String ownerId;
  final Directory root;
  final String assetId = const Uuid().v4();
  late final Directory directory = Directory('${root.path}/$assetId');
  static const _schema = 'tours360.intake-draft/1';
  static final _active = <String>{};
  static final _copyName = RegExp(
    r'^[0-9]{3,}\.(jpg|jpeg|png|webp|heic|heif|part)$',
  );
  static final _id = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  );
  bool _created = false;
  bool _closed = false;

  static File _marker(Directory dir) => File('${dir.path}/.draft.json');

  /// A process kill may leave a local selection. Only this account's
  /// well-formed drafts are eligible. A normal launch skips every active
  /// route. Account deletion invalidates even an open selection.
  static void sweep(
    Directory documents,
    String ownerId, {
    bool deletingAccount = false,
  }) {
    final root = Directory('${documents.path}/intake');
    if (ownerId.isEmpty ||
        !isSafeCapturePath(root.path, documents) ||
        !root.existsSync()) {
      return;
    }
    for (final candidate
        in root.listSync(followLinks: false).whereType<Directory>()) {
      if (!deletingAccount && _active.contains(candidate.path)) continue;
      _remove(root, candidate, ownerId);
    }
  }

  static bool validId(String id) => _id.hasMatch(id);

  static bool owned(Directory root, Directory dir, String ownerId) {
    final id = dir.path.split('/').last;
    final marker = _marker(dir);
    if (!_id.hasMatch(id) ||
        !isDirectChildOf(dir.path, root) ||
        !isSafeCapturePath(marker.path, root) ||
        !marker.existsSync() ||
        marker.lengthSync() > 1024) {
      return false;
    }
    final json = jsonDecode(marker.readAsStringSync());
    return json is Map &&
        json['schema'] == _schema &&
        json['owner_id'] == ownerId &&
        json['asset_id'] == id;
  }

  static void _remove(Directory root, Directory dir, String ownerId) {
    try {
      if (!owned(root, dir, ownerId)) return;
      final marker = _marker(dir);
      final files = dir
          .listSync(followLinks: false)
          .where((f) => f.path != marker.path)
          .toList();
      // Leave the entire folder intact if it also holds a manifest,
      // subfolder, symbolic link or another unrecognised file.
      if (files.any(
        (f) =>
            f is! File ||
            (f.uri.pathSegments.last != '.queue.tmp' &&
                !_copyName.hasMatch(f.path.split('/').last)),
      )) {
        return;
      }
      for (final file in files) {
        file.deleteSync();
      }
      marker.deleteSync();
      dir.deleteSync();
    } on FileSystemException {
      // A later sweep retries a partially removed draft.
    } on FormatException {
      // A damaged marker cannot prove ownership.
    }
  }

  void _ensure() {
    if (_closed) throw StateError('Selection closed');
    if (_created) return;
    if (!isSafeCapturePath(root.path, root.parent) ||
        !isSafeCapturePath(directory.path, root) ||
        FileSystemEntity.typeSync(directory.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw const FileSystemException('Invalid intake directory');
    }
    directory.createSync(recursive: true);
    _marker(directory).createSync(exclusive: true);
    _marker(directory).writeAsStringSync(
      jsonEncode({'schema': _schema, 'owner_id': ownerId, 'asset_id': assetId}),
      flush: true,
    );
    _created = true;
    _active.add(directory.path);
  }

  File file(String name) {
    _ensure();
    final file = File('${directory.path}/$name');
    if (!_copyName.hasMatch(name) ||
        !isSafeCapturePath(file.path, root) ||
        !owned(root, directory, ownerId)) {
      throw const FileSystemException('Invalid intake file');
    }
    return file;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    if (!_created) return;
    _active.remove(directory.path);
    _remove(root, directory, ownerId);
  }
}
