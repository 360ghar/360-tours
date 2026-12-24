import 'dart:io';

import '../../../core/storage/capture_paths.dart';
import '../../../core/storage/local_store.dart';
import '../domain/capture_session.dart';
import '../domain/guided_session.dart';
import 'capture_references.dart';

/// Lightweight session metadata only. Production capture uses [forOwner].
/// Older builds used one device-wide key. Keep such a row in place for
/// its owner and give new owners distinct keys, including while signed out.
class CaptureSessionStore {
  CaptureSessionStore(this._store) : _owner = null, _scoped = false;
  CaptureSessionStore._(this._store, this._owner) : _scoped = true;

  static const _collection = 'capture_sessions';
  static const _activeId = 'active';
  static const activeGuidedId = 'active_guided';

  final LocalStore _store;
  final String? _owner;
  final bool _scoped;

  CaptureSessionStore forOwner(String? owner) =>
      CaptureSessionStore._(_store, _validOwner(owner));

  static String? _validOwner(Object? id) =>
      id is String && id.trim().isNotEmpty ? id : null;

  static bool _matches(Map<String, dynamic> row, String key) {
    final id = row['id'];
    final owner = _validOwner(row['ownerId']);
    return id == key || (owner != null && id == '$key:$owner');
  }

  Future<Map<String, dynamic>?> _read(String key) async {
    if (_scoped && _owner == null) return null;
    for (final row in await _store.readAll(_collection)) {
      if (!_matches(row, key)) continue;
      final owner = _validOwner(row['ownerId']);
      if (owner != null && (!_scoped || _owner == owner)) return row;
    }
    return null;
  }

  Future<void> _save(String key, Map<String, dynamic> data) async {
    final owner = _validOwner(data['ownerId']);
    if (_scoped && (_owner == null || _owner != owner)) {
      throw StateError('Capture owner changed');
    }
    final current = await _read(key);
    final id = current?['id'] as String? ?? (_scoped ? '$key:$owner' : key);
    await _store.update(_collection, id, (row) {
      if (row != null &&
          (_validOwner(row['ownerId']) != owner || owner == null)) {
        throw StateError('Capture belongs to a different account');
      }
      return {...data, 'id': id};
    });
  }

  Future<void> _clear(String key) async {
    final row = await _read(key);
    if (row != null) await _store.delete(_collection, row['id'] as String);
  }

  Future<CaptureSession?> load() async {
    final match = await _read(_activeId);
    if (match == null) return null;
    try {
      final session = CaptureSession.fromJson(match);
      if (session.frames.isEmpty && session.skippedTargets.isEmpty) return null;
      return session;
    } on Object {
      return null;
    }
  }

  Future<void> save(CaptureSession session) =>
      _save(_activeId, session.toJson());
  Future<void> clear() => _clear(_activeId);

  /// Signal a corrupt record only after matching the signed-in account.
  Future<GuidedSessionRecord?> loadGuided() async {
    final match = await _read(activeGuidedId);
    if (match == null) return null;
    try {
      final record = GuidedSessionRecord.fromJson(match);
      if (record != null) return record;
    } on Object catch (e) {
      throw FormatException('guided session record is unreadable: $e');
    }
    throw const FormatException('guided session record is unreadable');
  }

  Future<void> saveGuided(GuidedSessionRecord record) =>
      _save(activeGuidedId, record.toJson());
  Future<void> clearGuided() => _clear(activeGuidedId);

  Future<String?> guidedSessionDir() async {
    final dir = (await _read(activeGuidedId))?['sessionDir'];
    return dir is String && dir.isNotEmpty ? dir : null;
  }

  Future<String?> legacyOwnerId() async =>
      _validOwner((await _read(_activeId))?['ownerId']);
  Future<String?> guidedOwnerId() async =>
      _validOwner((await _read(activeGuidedId))?['ownerId']);

  static List<String> _frames(Map<String, dynamic>? row) {
    final frames = row?['frames'];
    if (frames is! List) return const [];
    return [
      for (final f in frames)
        if (f is Map && f['path'] is String) f['path'] as String,
    ];
  }

  Future<List<String>> legacyFramePaths() async =>
      _frames(await _read(_activeId));

  /// Even records that cannot be offered for resume still own their files.
  Future<Set<String>> heldPaths({
    String? excludingOwner,
    String? excludingId,
  }) async {
    final paths = <String>{};
    for (final row in await _store.readAll(_collection)) {
      if (excludingOwner != null && row['ownerId'] == excludingOwner) continue;
      if (excludingId != null && row['id'] == excludingId) continue;
      if (row['sessionDir'] case final String dir) paths.add(dir);
      paths.addAll(_frames(row));
    }
    return paths;
  }

  Future<Set<String>> otherSessionPaths({required bool guided}) async {
    final row = await _read(guided ? activeGuidedId : _activeId);
    return heldPaths(excludingId: row?['id'] as String?);
  }

  static bool _ownerless(Map<String, dynamic> row) =>
      (row['id'] == _activeId || row['id'] == activeGuidedId) &&
      _validOwner(row['ownerId']) == null;

  Future<bool> hasOwnerless() async =>
      (await _store.readAll(_collection)).any(_ownerless);

  /// Only the explicit "Remove from this phone" action invokes this.
  /// A saved asset, room, set-aside file or any other session wins.
  Future<void> removeOwnerless(Directory root) async {
    for (final row in (await _store.readAll(_collection)).where(_ownerless)) {
      final id = row['id'] as String;
      final held = await referencedCapturePaths(_store)
        ..addAll(await heldPaths(excludingId: id));
      if (!hasSetAsideCollections(root.parent)) {
        if (id == activeGuidedId && row['sessionDir'] is String) {
          final dir = row['sessionDir'] as String;
          if (!isIntakePath(dir) &&
              isDirectChildOf(dir, root) &&
              isSafeCapturePath(dir, root) &&
              !isFolderOwned(dir, held) &&
              Directory(dir).existsSync()) {
            Directory(dir).deleteSync(recursive: true);
          }
        } else if (id == _activeId) {
          for (final path in _frames(row)) {
            final file = File(path);
            if (isIntakePath(path) ||
                !isSafeCapturePath(path, root) ||
                !isDirectChildOf(file.parent.path, root) ||
                isFolderOwned(file.parent.path, held)) {
              continue;
            }
            if (file.existsSync()) file.deleteSync();
          }
        }
      }
      await _store.delete(_collection, id);
    }
  }

  Future<bool> canUseLegacyFrames(
    CaptureSession session,
    Directory root,
  ) async {
    if (!_scoped || _owner == null || session.ownerId != _owner) return false;
    final held = await referencedCapturePaths(_store)
      ..addAll(await otherSessionPaths(guided: false));
    final first = session.frames.firstOrNull;
    if (first == null) return true;
    final dir = File(first.path).parent;
    return !isIntakePath(dir.path) &&
        isDirectChildOf(dir.path, root) &&
        !isFolderOwned(dir.path, held) &&
        session.frames.every(
          (f) =>
              File(f.path).parent.path == dir.path &&
              isSafeCapturePath(f.path, root),
        );
  }

  /// True when every persisted frame file still exists (a wiped app-data
  /// directory makes a session unrecoverable even though the JSON survives).
  static bool framesIntact(CaptureSession session) =>
      session.frames.every((f) => File(f.path).existsSync());

  /// Deletes the session's frame files (used on Discard). Only paths under
  /// [capturesRoot] (`<docs>/captures`) are ever deleted ([isUnder]) —
  /// corrupted session metadata must never be able to remove arbitrary app
  /// files; a path outside the root (including a `.` or `..` segment) is
  /// treated as unrecoverable and skipped.
  static void deleteFrameFiles(
    CaptureSession session, {
    required String capturesRoot,
  }) {
    final root = Directory(capturesRoot);
    for (final f in session.frames) {
      try {
        if (isIntakePath(f.path) || !isSafeCapturePath(f.path, root)) continue;
        final file = File(f.path).absolute;
        if (file.existsSync()) file.deleteSync();
        final dir = file.parent;
        // Only remove the session directory (a direct child of the root)
        // when it is completely empty — a stray file or another capture dir
        // must survive cleanup.
        if (isDirectChildOf(dir.path, root) &&
            dir.existsSync() &&
            dir.listSync().isEmpty) {
          dir.deleteSync();
        }
      } catch (_) {
        // best-effort cleanup
      }
    }
  }
}
