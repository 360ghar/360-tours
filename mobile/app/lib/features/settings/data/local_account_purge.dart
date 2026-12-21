import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/storage/account_caches.dart';
import '../../../core/storage/capture_paths.dart';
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
  ///     panoramas, guided room folders, files and `captureLogDir`;
  /// (b) the legacy capture session of [ownerId]: its frames, then its
  ///     record;
  /// (c) the guided capture session of [ownerId]: its folder when no
  ///     remaining record owns it, then its record;
  /// then the caches of the account ([purgeAccountCaches]).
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
    await _step('assets', () => _deleteAssets(ownerId));
    final sessions = CaptureSessionStore(_store);
    // Read after (a): the records that remain own their files. Null when
    // the read failed: then no file can be shown to be unowned.
    Set<String>? referenced;
    await _step('references', () async {
      referenced = await referencedCapturePaths(_store);
    });
    await _step(
      'legacy session',
      () => _deleteLegacy(sessions, ownerId, referenced),
    );
    await _step(
      'guided session',
      () => _deleteGuided(sessions, ownerId, referenced),
    );
    await _step('caches', _purgeCaches);
  }

  Future<void> _deleteAssets(String ownerId) async {
    // No remote callbacks: deleteAsset then touches only this phone.
    final repo = LocalAssetRepository(_store, capturesRoot: _root);
    // The raw owner field, so a record that does not parse goes too.
    final ids = [
      for (final raw in await _store.readAll('assets'))
        if (raw['ownerId'] == ownerId && raw['id'] is String)
          raw['id'] as String,
    ];
    for (final id in ids) {
      await _step('asset $id', () => repo.deleteAsset(id));
    }
  }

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
        !session.frames.any((f) => referenced.contains(f.path)) &&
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
        referenced != null &&
        isDirectChildOf(dir, _root) &&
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
