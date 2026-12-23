part of 'local_asset_repository.dart';

/// A tour can remain public until the API confirms removal. Keep the local
/// record, the files and the original request IDs if the connection fails.
extension PendingDeletes on LocalAssetRepository {
  Future<void> retryPendingDeletes(String ownerId) async {
    if (ownerId.isEmpty || _remoteDelete == null) return;
    final rows = await _store.readAll(LocalAssetRepository._assets);
    for (final row in rows) {
      if (row['ownerId'] != ownerId || row['deletePending'] != true) continue;
      final id = row['id'];
      if (id is! String) continue;
      try {
        await _remove(id, ownerId);
      } on Object {
        // The record remains visible. A failed request for one tour must
        // not block a different deletion or prevent the upload sweep.
      }
    }
  }

  Future<void> _remove(String id, String? expectedOwner) {
    final key = (id, expectedOwner);
    return _deleting.putIfAbsent(
      key,
      () => _removeOne(id, expectedOwner).whenComplete(() {
        _deleting.remove(key);
      }),
    );
  }

  Future<void> _removeOne(String id, String? expectedOwner) async {
    final asset = await getAsset(id);
    if (asset == null && expectedOwner != null) return;
    if (expectedOwner != null && asset?.ownerId != expectedOwner) {
      throw StateError('The capture belongs to a different account.');
    }
    final remote = _remoteDelete;
    if (asset != null && remote != null) {
      void checkOwner() {
        final owner = _currentOwnerId;
        if (asset.ownerId.isEmpty ||
            (owner != null && owner() != asset.ownerId)) {
          throw StateError('The capture belongs to a different account.');
        }
      }

      checkOwner();
      await saveAssetMerged(
        asset,
        (stored) => stored.copyWith(deletePending: true),
        requireExisting: true,
      );
      // A create can be in flight. Let it checkpoint the server ID, but
      // do not run a new upload step for this scan.
      await _waitForUpload?.call();
      checkOwner();
      final current = await getAsset(id);
      if (current == null) return;
      if (!current.deletePending || current.ownerId != asset.ownerId) {
        throw StateError('The capture changed during removal.');
      }
      final jobs = await _store.readAll(LocalAssetRepository._uploadQueue);
      final ids = <String>{?current.remoteTourId};
      for (final job in jobs) {
        if (job['assetId'] != id ||
            job['ownerId'] != current.ownerId ||
            (job['id'] != id && job['id'] != 'intake-$id') ||
            !isAssetJob(job)) {
          continue;
        }
        final tourId = job['tourId'];
        if (tourId == null) continue; // The create may not have run yet.
        if (tourId is! String ||
            tourId.trim().isEmpty ||
            tourId.trim() != tourId) {
          throw StateError('Malformed tour receipt.');
        }
        ids.add(tourId);
      }
      if (ids.length > 1 || ids.any((t) => t.trim().isEmpty)) {
        throw StateError('The upload and local tour IDs do not match.');
      }
      checkOwner();
      if (ids.isNotEmpty) {
        try {
          await forApiOwner(
            current.ownerId,
            () => remote(current.copyWith(remoteTourId: ids.single)),
          );
        } on ApiException catch (e) {
          if (e.statusCode != 404) rethrow;
        }
      }
    }
    await _deleteLocal(id, asset);
  }
}
