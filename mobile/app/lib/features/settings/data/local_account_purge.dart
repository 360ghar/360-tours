import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/storage/account_caches.dart';
import '../../../core/storage/capture_paths.dart';
import '../../../core/storage/intake_drafts.dart';
import '../../../core/storage/intake_manifest.dart';
import '../../../core/storage/local_store.dart';
import '../../assets/data/local_asset_repository.dart';
import '../../capture/data/capture_providers.dart';
import '../../capture/data/capture_references.dart';
import '../../capture/data/capture_session_store.dart';

/// Deletes the data of an account on this phone after the server deleted the
/// account (ExecPlan `ws7-store-readiness.md`, Decision Log "deletion
/// order"). It makes no backend call: the account is gone, so every
/// authenticated request would fail.
///
/// [capturesRoot] is `<docs>/captures`. A recursive folder delete happens
/// only for a direct child of it ([isDirectChildOf]).
class LocalAccountPurge {
  LocalAccountPurge(
    this._store, {
    required Directory capturesRoot,
    Future<void> Function()? purgeCaches,
  }) : _root = capturesRoot,
       _purgeCaches = purgeCaches ?? purgeAccountCaches;

  final LocalStore _store;
  final Directory _root;
  final Future<void> Function() _purgeCaches;

  /// Deletes, in this order:
  /// (a) each asset of [ownerId] with its records, upload jobs, rooms, room
  ///     panoramas, guided room folders, files and `captureLogDir`; also
  ///     each set-aside (`assets_quarantine`) asset record of [ownerId] and
  ///     the set-aside room records (`rooms_quarantine`) of its assets, with
  ///     their files (with the guards of [_deleteSetAsideFiles]);
  /// (b) the legacy capture session of [ownerId]: its frames, then its
  ///     record;
  /// (c) the guided capture session of [ownerId]: its folder when no
  ///     remaining record owns it, then its record;
  /// (d) the account's local gallery drafts, then the caches of the
  ///     account ([purgeAccountCaches]).
  ///
  /// The session records are device-wide: a record of another account, or
  /// one with no `ownerId` (an older build), stays with its files (TD-032).
  /// The files of (b) and (c) go only when the owned paths could be read
  /// and no collection file waits for restore; else only the record goes
  /// and the orphan sweep checks the files later.
  ///
  /// Each record is read before it is cleared, so its files can be found.
  /// A failed step is logged and the next step runs. Never throws.
  Future<void> purge(String ownerId) async {
    final setAside = (files: <String>[], folders: <String>[]);
    await _step('assets', () => _deleteAssets(ownerId, setAside));
    final sessions = CaptureSessionStore(_store).forOwner(ownerId);
    // Read after (a): the records that remain own their files. Null when
    // the read failed: then no file can be shown to be unowned.
    Set<String>? referenced;
    await _step('references', () async {
      referenced = await referencedCapturePaths(_store)
        ..addAll(await sessions.heldPaths(excludingOwner: ownerId));
    });
    await _step(
      'set-aside files',
      () => _deleteSetAsideFiles(setAside, sessions, referenced),
    );
    await _step(
      'legacy session',
      () => _deleteLegacy(sessions, ownerId, referenced),
    );
    await _step(
      'guided session',
      () => _deleteGuided(sessions, ownerId, referenced),
    );
    await _step('gallery uploads', () async {
      IntakeManifest.purge(_root, ownerId);
    });
    await _step('gallery drafts', () async {
      IntakeDraft.sweep(_root.parent, ownerId, deletingAccount: true);
    });
    await _step('caches', _purgeCaches);
  }

  Future<void> _deleteAssets(String ownerId, _Paths setAside) async {
    // No remote callbacks: deleteAsset then touches only this phone.
    final repo = LocalAssetRepository(_store, capturesRoot: _root);
    // The raw owner field, so a record that does not parse goes too.
    final assets = await _store.readAll('assets');
    final ids = {
      for (final raw in assets)
        if (raw['ownerId'] == ownerId && raw['id'] is String)
          raw['id'] as String,
    };
    // Duplicate IDs in damaged storage make an ID-only delete unsafe. Keep
    // shared rooms and files for the remaining owner and the orphan sweep.
    final shared = {
      for (final raw in assets)
        if (raw['ownerId'] != ownerId && ids.contains(raw['id']))
          raw['id'] as String,
    };
    if (shared.isNotEmpty) {
      await _step(
        'shared asset IDs',
        () => _store.deleteWhere(
          'assets',
          (row) => row['ownerId'] == ownerId && shared.contains(row['id']),
        ),
      );
    }
    for (final id in ids.difference(shared)) {
      await _step('asset $id', () => repo.deleteAsset(id));
    }
    await _step(
      'set-aside assets',
      () => _deleteQuarantined(repo, ownerId, ids, setAside),
    );
  }

  /// Deletes the set-aside records of [ownerId] (unreadable now, but a
  /// later build can restore them) and adds their paths to [setAside].
  /// [_deleteSetAsideFiles] deletes those files later, with guards: the
  /// paths of an unreadable record are not trusted.
  Future<void> _deleteQuarantined(
    LocalAssetRepository repo,
    String ownerId,
    Set<String> assetIds,
    _Paths setAside,
  ) async {
    Map<String, dynamic>? recordOf(Map<String, dynamic> entry) =>
        entry['record'] is Map
        ? Map<String, dynamic>.from(entry['record'] as Map)
        : null;
    final files = setAside.files;
    final folders = setAside.folders;
    final assets = await _store.readAll('assets_quarantine');
    final keepAssets = <Map<String, dynamic>>[];
    for (final entry in assets) {
      final a = recordOf(entry);
      if (a == null || a['ownerId'] != ownerId) {
        keepAssets.add(entry);
        continue;
      }
      if (a['id'] is String) assetIds.add(a['id'] as String);
      for (final key in ['panoramaPath', 'thumbnailPath']) {
        if (a[key] is String) files.add(a[key] as String);
      }
      if (a['framePaths'] case final List frames) {
        files.addAll(frames.whereType<String>());
      }
      if (a['captureLogDir'] case final String dir) folders.add(dir);
    }
    // Use the raw owner IDs from both collections, even when getAsset
    // moved a corrupt record into quarantine during this purge.
    await _step(
      'owned upload jobs',
      () => repo.deleteOwnedUploadJobs(ownerId, assetIds),
    );
    if (keepAssets.length != assets.length) {
      await _store.writeAll('assets_quarantine', keepAssets);
    }
    final removedIds = assetIds.difference({...await _liveAssetIds()});
    final rooms = await _store.readAll('rooms_quarantine');
    final keepRooms = <Map<String, dynamic>>[];
    for (final entry in rooms) {
      final r = recordOf(entry);
      if (r == null || !removedIds.contains(r['assetId'])) {
        keepRooms.add(entry);
        continue;
      }
      if (r['panoramaPath'] case final String pano) {
        files.add(pano);
        // A guided room's panorama is `<session>/stitch/panorama.jpg`.
        final stitch = File(pano).parent;
        if (stitch.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ==
            'stitch') {
          folders.add(stitch.parent.path);
        }
      }
    }
    if (keepRooms.length != rooms.length) {
      await _store.writeAll('rooms_quarantine', keepRooms);
    }
    // The live rooms of a set-aside asset without a remaining live record.
    for (final id in removedIds) {
      await _step('set-aside asset $id', () => repo.deleteAsset(id));
    }
  }

  /// Deletes the files of the set-aside records that [_deleteQuarantined]
  /// removed, with the guards of the session deletes: nothing when the
  /// owned paths could not be read ([referenced] null) or a set-aside
  /// collection file exists; a file only under the captures root, a folder
  /// only as a direct child of it; never a path that a remaining record or
  /// a capture session record owns (its whole capture folder counts).
  Future<void> _deleteSetAsideFiles(
    _Paths setAside,
    CaptureSessionStore sessions,
    Set<String>? referenced,
  ) async {
    if (setAside.files.isEmpty && setAside.folders.isEmpty) return;
    if (referenced == null || hasSetAsideCollections(_root.parent)) return;
    final held = {...referenced, ...await sessions.heldPaths()};
    final root = _root.absolute.path;
    bool owned(String path) {
      final p = File(path).absolute.path;
      // Not provably inside the root: treat it as owned.
      if (held.contains(p) || !p.startsWith('$root/')) return true;
      final rest = p.substring(root.length + 1);
      final slash = rest.indexOf('/');
      return slash > 0 &&
          isFolderOwned('$root/${rest.substring(0, slash)}', held);
    }

    for (final path in setAside.files) {
      if (isIntakePath(path) || !isUnder(path, _root) || owned(path)) continue;
      try {
        await File(path).delete();
      } on FileSystemException {
        // already gone
      }
    }
    for (final dir in setAside.folders) {
      if (isIntakePath(dir) ||
          !isDirectChildOf(dir, _root) ||
          isFolderOwned(dir, held)) {
        continue;
      }
      try {
        await Directory(dir).delete(recursive: true);
      } on FileSystemException {
        // already gone
      }
    }
  }

  Future<List<String>> _liveAssetIds() async => [
    for (final raw in await _store.readAll('assets'))
      if (raw['id'] is String) raw['id'] as String,
  ];

  Future<void> _deleteLegacy(
    CaptureSessionStore sessions,
    String ownerId,
    Set<String>? referenced,
  ) async {
    if (await sessions.legacyOwnerId() != ownerId) return;
    final session = await sessions.load();
    // A record of another account can own the frames (a kill between its
    // save and the session clear): then only the session record goes.
    if (session != null &&
        referenced != null &&
        !session.frames.any(
          (f) =>
              isFolderOwned(File(f.path).parent.path, referenced) ||
              referenced.any((path) => isUnder(f.path, Directory(path))),
        ) &&
        !hasSetAsideCollections(_root.parent)) {
      CaptureSessionStore.deleteFrameFiles(session, capturesRoot: _root.path);
    }
    await sessions.clear();
  }

  Future<void> _deleteGuided(
    CaptureSessionStore sessions,
    String ownerId,
    Set<String>? referenced,
  ) async {
    if (await sessions.guidedOwnerId() != ownerId) return;
    // The raw `sessionDir`, so the folder of a record that does not parse
    // (`loadGuided` throws FormatException) goes too. The same guards as the
    // guided discard apply: a set-aside collection file can hold records
    // that own the folder.
    final dir = await sessions.guidedSessionDir();
    if (dir != null &&
        !isIntakePath(dir) &&
        referenced != null &&
        isDirectChildOf(dir, _root) &&
        isSafeCapturePath(dir, _root) &&
        !isFolderOwned(dir, referenced) &&
        !hasSetAsideCollections(_root.parent)) {
      try {
        await Directory(dir).delete(recursive: true);
      } on FileSystemException {
        // already gone
      }
    }
    await sessions.clearGuided();
  }

  Future<void> _step(String name, Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (e) {
      debugPrint('Account purge: $name failed: $e');
    }
  }
}

/// The purge over the app's [LocalStore] and `<docs>/captures`.
final localAccountPurgeProvider = Provider<LocalAccountPurge>(
  (ref) => LocalAccountPurge(
    ref.watch(localStoreProvider),
    capturesRoot: ref.watch(capturesRootProvider),
  ),
);

/// Paths of removed set-aside records, deleted after the owned paths are
/// read.
typedef _Paths = ({List<String> files, List<String> folders});
