import 'dart:io';

import '../../../core/storage/local_store.dart';

/// Which capture session folders saved records own (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Decision Log "kill window"). The orphan sweep
/// and the guided capture controller use the same rule: a folder is owned
/// when a record names it or names a file under it.

/// Every capture path that a saved record names: asset `panoramaPath`,
/// `thumbnailPath`, `framePaths` and `captureLogDir`, and room
/// `panoramaPath`. Records that the store set aside (`assets_quarantine`,
/// `rooms_quarantine`) count too: they are unreadable now, but can come back
/// and still own their files. A field of the wrong type is skipped, so one
/// bad record does not stop the caller.
Future<Set<String>> referencedCapturePaths(LocalStore store) async {
  Iterable<Map<String, dynamic>> held(List<Map<String, dynamic>> entries) => [
    for (final entry in entries)
      if (entry['record'] is Map)
        Map<String, dynamic>.from(entry['record'] as Map),
  ];
  final assets = [
    ...await store.readAll('assets'),
    ...held(await store.readAll('assets_quarantine')),
  ];
  final rooms = [
    ...await store.readAll('rooms'),
    ...held(await store.readAll('rooms_quarantine')),
  ];
  return {
    for (final a in assets) ...[
      if (a['panoramaPath'] is String) a['panoramaPath'] as String,
      if (a['thumbnailPath'] is String) a['thumbnailPath'] as String,
      if (a['captureLogDir'] is String) a['captureLogDir'] as String,
      if (a['framePaths'] case final List frames)
        for (final f in frames)
          if (f is String) f,
    ],
    for (final r in rooms)
      if (r['panoramaPath'] is String) r['panoramaPath'] as String,
  };
}

/// True when a path of [referenced] equals [dir] or lies under it.
bool isFolderOwned(String dir, Set<String> referenced) {
  var d = dir;
  while (d.length > 1 && d.endsWith('/')) {
    d = d.substring(0, d.length - 1);
  }
  return referenced.any((p) => p == d || p.startsWith('$d/'));
}

/// The collections whose records can own capture folders: assets and rooms,
/// their quarantine collections ([referencedCapturePaths]) and the capture
/// session records (`active`, `active_guided`).
const _owningCollections = [
  'assets',
  'rooms',
  'assets_quarantine',
  'rooms_quarantine',
  'capture_sessions',
];

/// True when [docs] holds a collection file of [_owningCollections] that the
/// store set aside as corrupt (`<name>.json.corrupt-<ts>`). Its records may
/// own capture folders, and nothing can read them yet: delete no capture
/// folder while one waits for restore. Only `assets` and `rooms` files have
/// a restore path (`recoverQuarantined`); a set-aside file of the other
/// collections keeps every folder until it is removed by hand (TD-031).
/// Synchronous, so widget tests can call it.
bool hasSetAsideCollections(Directory docs) {
  if (!docs.existsSync()) return false;
  try {
    for (final e in docs.listSync()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.lastOrNull ?? '';
      if (_owningCollections.any((c) => name.startsWith('$c.json.corrupt-'))) {
        return true;
      }
    }
  } on FileSystemException {
    return true; // cannot tell: keep everything
  }
  return false;
}
