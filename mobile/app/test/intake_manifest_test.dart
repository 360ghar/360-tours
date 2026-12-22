import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/storage/intake_drafts.dart';
import 'package:tours360/core/storage/intake_manifest.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/presentation/capture_recovery.dart';
import 'package:tours360/features/intake/data/intake_files.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';
import 'package:tours360/features/settings/data/local_account_purge.dart';

import 'fakes.dart';
import 'support/pano_samples.dart';

void main() {
  late Directory docs, root;
  late IntakeFiles selection;
  late IntakeItem photo;
  late ScanAsset asset;
  late InMemoryStore store;

  setUp(() async {
    docs = Directory.systemTemp.createTempSync('intake-test');
    addTearDown(() => docs.deleteSync(recursive: true));
    root = Directory('${docs.path}/captures');
    selection = IntakeFiles(docs, ownerId: 'one');
    addTearDown(selection.close);
    photo = await selection.add(
      PickedFile(
        name: 'home.jpg',
        openRead: () => Stream.value(jpeg(4000, 2000)),
      ),
    );
    asset = ScanAsset(
      id: selection.assetId,
      ownerId: 'one',
      name: 'Home',
      createdAt: DateTime.now(),
      galleryUpload: true,
    );
    store = InMemoryStore();
  });

  IntakeManifest claim() => IntakeManifest.claim(root, asset, [photo]);

  test(
    'startup recovers only the approved owner even before the directory move',
    () async {
      final marker = File('${photo.file!.parent.path}/.draft.json');
      final draft = marker.readAsStringSync();
      final manifest = claim();
      final file = File('${manifest.directory.path}/.draft.json');
      file.writeAsStringSync(draft);
      manifest.directory.renameSync(photo.file!.parent.path);
      selection.close();
      IntakeDraft.sweep(docs, 'one');
      expect(photo.file!.existsSync(), isTrue);
      expect(IntakeManifest.recover(root, 'two'), isEmpty);
      final recovered = IntakeManifest.recover(root, 'one').single;
      expect(recovered.flow, manifest.flow);
      expect(recovered.assembly, manifest.assembly);
      expect(recovered.items.single['fileName'], '001.jpg');
      expect(File(recovered.asset.panoramaPath!).existsSync(), isTrue);
      expect(file.existsSync(), isFalse);
    },
  );

  test('a linked file never reaches a manifest or a signed PUT', () async {
    final original = photo.file!;
    final other = original.renameSync('${docs.path}/foreign.jpg');
    Link(original.path).createSync(other.path);
    expect(claim, throwsA(isA<FileSystemException>()));
    selection.close();
    expect(other.existsSync(), isTrue);
  });

  test(
    'restored paths are compared to the original selection before use',
    () async {
      final manifest = claim()..finish();
      final path = File(manifest.asset.panoramaPath!);
      final item = manifest.items.single;
      final job = {
        'assetId': asset.id,
        'ownerId': asset.ownerId,
        'flowId': manifest.flow,
      };
      expect(IntakeManifest.source(root, job, item).path, path.path);
      final other = File('${docs.path}/other.jpg')
        ..writeAsBytesSync(path.readAsBytesSync());
      for (final entry in [
        (job, {...item, 'path': other.path}),
        ({...job, 'ownerId': 'two'}, item),
        ({...job, 'flowId': 'wrong'}, item),
        ({...job, 'assetId': '../other'}, item),
      ]) {
        expect(
          () => IntakeManifest.source(root, entry.$1, entry.$2),
          throwsA(isA<FileSystemException>()),
        );
      }
      path.deleteSync();
      Link(path.path).createSync(other.path);
      expect(
        () => IntakeManifest.source(root, job, item),
        throwsA(isA<FileSystemException>()),
      );
      IntakeManifest.remove(root, asset.id, 'one');
      expect(other.existsSync(), isTrue);
    },
  );

  test(
    'another user or an ownerless capture cannot remove gallery originals',
    () async {
      final manifest = claim()..finish();
      final folder = manifest.directory.path;
      final file = File(manifest.asset.panoramaPath!);
      final foreign = ScanAsset(
        id: 'other',
        ownerId: 'two',
        name: 'Scan',
        createdAt: DateTime.now(),
        panoramaPath: file.path,
        captureLogDir: folder,
        framePaths: [file.path],
      );
      final repo = LocalAssetRepository(store, capturesRoot: root);
      await repo.saveAsset(foreign);
      await repo.deleteAsset(foreign.id);
      await store.upsert('capture_sessions', {
        'id': 'active_guided',
        'sessionDir': folder,
      });
      await CaptureSessionStore(store).removeOwnerless(root);
      await sweepOrphanedCaptures(
        store: store,
        docsDir: docs,
        maxAge: Duration.zero,
      );
      await LocalAccountPurge(
        store,
        capturesRoot: root,
        purgeCaches: () async {},
      ).purge('two');
      expect(file.existsSync(), isTrue);
      await LocalAccountPurge(
        store,
        capturesRoot: root,
        purgeCaches: () async {},
      ).purge('one');
      expect(file.existsSync(), isFalse);
    },
  );

  test('damaged ownership proof prevents both recovery and cleanup', () async {
    final manifest = claim();
    final marker = File('${manifest.directory.path}/.queue.json');
    final row = jsonDecode(marker.readAsStringSync()) as Map;
    marker.writeAsStringSync(jsonEncode({...row, 'asset_id': 'wrong'}));
    expect(IntakeManifest.recover(root, 'one'), isEmpty);
    IntakeManifest.remove(root, asset.id, 'one');
    expect(File(manifest.asset.panoramaPath!).existsSync(), isTrue);
  });
}
