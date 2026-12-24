import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/intake_dtos.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/upload_state.dart';
import 'package:tours360/core/models/wire_enums.dart';
import 'package:tours360/core/storage/intake_drafts.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/core/upload/upload_sweep.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/presentation/capture_recovery.dart';
import 'package:tours360/features/intake/data/intake_files.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';
import 'package:tours360/features/settings/data/local_account_purge.dart';

import 'fakes.dart';
import 'support/gallery_api.dart';
import 'support/pano_samples.dart';

void main() {
  late Directory docs, root;
  late InMemoryStore store;
  late LocalAssetRepository repo;
  late UploadQueue queue;
  late GalleryApi api;
  late IntakeFiles selection;
  late ScanAsset asset;
  String? owner;
  UploadQueue makeQueue() => UploadQueue(
    store,
    api,
    capturesRoot: root,
    storage: api.storage,
    getAsset: repo.getAsset,
    saveAsset: repo.saveAsset,
    saveAssetMerged: (a, merge) =>
        repo.saveAssetMerged(a, merge, requireExisting: true),
    getRooms: repo.getRooms,
    currentOwnerId: () => owner,
    connectivityChanges: const Stream.empty(),
  );

  setUp(() async {
    owner = 'owner';
    docs = Directory.systemTemp.createTempSync('gallery-queue');
    addTearDown(() => docs.deleteSync(recursive: true));
    root = Directory('${docs.path}/captures');
    store = InMemoryStore();
    api = GalleryApi();
    repo = LocalAssetRepository(store, capturesRoot: root);
    selection = IntakeFiles(docs, ownerId: 'owner');
    addTearDown(selection.close);
    asset = ScanAsset(
      id: selection.assetId,
      ownerId: 'owner',
      name: 'My gallery',
      status: AssetStatus.uploading,
      createdAt: DateTime.utc(2026),
    );
    queue = makeQueue();
    addTearDown(() => queue.dispose());
  });

  Future<IntakeItem> add(IntakeFiles files) => files.add(
    PickedFile(
      name: 'private name.png',
      openRead: () => Stream.value(png(400, 200)),
    ),
  );
  Future<ScanAsset> current() async => (await repo.getAsset(asset.id))!;
  Future<Map<String, dynamic>> job() async =>
      (await store.readAll('upload_queue')).single;
  Future<void> run([int count = 1]) async {
    final items = [for (int i = 0; i < count; i++) await add(selection)];
    await queue.enqueueIntake(asset, items);
    selection.close();
    await queue.pump();
  }

  Future<void> wake() async {
    await store.upsert('upload_queue', {
      ...await job(),
      'nextRetryAt': 0,
      'nextPollAt': 0,
    });
    await queue.pump();
  }

  Future<void> restart() async {
    await queue.dispose();
    queue = makeQueue();
    await sweepStuckUploads(
      store: store,
      ownerId: owner!,
      queue: queue,
      api: api,
    );
  }

  test(
    'one PUT, verified image, assembly and publication of a new unlisted draft',
    () async {
      await run();
      final saved = await current();
      expect(saved.status, AssetStatus.ready);
      expect(saved.captureLogDir, isNull);
      expect(saved.remoteTourId, 'tour');
      expect(saved.remoteSceneId, 'scene-k-0');
      expect(saved.panoramaUrl, 'https://cdn.test/k-0');
      expect(saved.published, isTrue);
      expect(File(saved.panoramaPath!).existsSync(), isTrue);
      expect(
        api.calls,
        containsAllInOrder([
          'createUploadTour',
          'createUploadTicket',
          'completeUpload',
          'scenesFromUploads',
          'poll:job:k-0',
          'getTour',
          'assembleTour',
          'poll:assembly',
          'publish:tour',
        ]),
      );
      final ticket = api.sent('createUploadTicket').single;
      expect(ticket, [
        'tour',
        TourUploadKind.panoOriginal,
        '001.png',
        'image/png',
        png(400, 200).length,
      ]);
      expect(api.storage.singles, ['k-0']);
      final row = await job();
      expect(row['id'], 'intake-${asset.id}');
      expect(row['kind'], 'intake');
      expect(row['step'], 'done');
      expect(jsonEncode(row), isNot(contains('secret=')));
      expect(jsonEncode(row), isNot(contains('private name')));
      await queue.enqueue(saved);
      await restart();
      expect(api.sent('createUploadTour'), hasLength(1));
      expect(api.calls, isNot(contains('putCloudinary')));
    },
  );

  test('a cached gallery link cannot survive remote unpublish', () async {
    await run();
    final saved = await current();
    api.draftShareCode = saved.shareCode;
    await expectLater(queue.verifyShare(saved), throwsStateError);
    expect(api.calls.where((s) => s == 'publish:tour'), hasLength(1));
  });

  test('a gallery share requires the original web image', () async {
    await run();
    final saved = (await current()).copyWith(shareCode: null);
    await repo.saveAsset(saved);
    await queue.verifyShare(saved);
    api.stale = true;
    api.tourScenes
      ..clear()
      ..add(api.scene('k-0', ready: true));
    await expectLater(queue.verifyShare(saved), throwsStateError);
  });

  for (final stage in [
    'createUploadTour',
    'createUploadTicket',
    'put',
    'completeUpload',
    'scenesFromUploads',
    'assembleTour',
  ]) {
    test(
      'restart after $stage waits for owner and replays only the same operation',
      () async {
        void stop(String op) {
          if (op == stage) owner = 'other';
        }

        api.after = stop;
        api.storage.onPut = (_) async => stop('put');
        await run();
        final paused = List.of(api.calls);
        await restart();
        expect(await queue.watchJob(asset.id).first, isNull);
        expect(api.calls, paused);
        owner = 'owner';
        api.after = null;
        api.storage.onPut = null;
        await restart();
        expect((await current()).published, isTrue);
        expect(api.storage.singles, hasLength(1));
        expect(
          api.sent('createUploadTour').map((args) => args.last).toSet(),
          hasLength(1),
        );
        expect(
          api.sent('assembleTour').map((args) => args.last).toSet(),
          hasLength(1),
        );
        expect(api.remote, hasLength(1));
        expect(api.calls, isNot(contains('abortUpload')));
      },
    );
  }

  test(
    'kill between parts resumes with a fresh URL and the saved ETag',
    () async {
      api.multipart = true;
      final bytes = png(400, 200).length;
      final first = (bytes / 2).ceil();
      int attempted = 0;
      api.storage.onPut = (_) async {
        if (++attempted == 2) {
          throw const ApiException(
            fromStorage: true,
            code: 'MISSING_ETAG',
            message: 'missing',
          );
        }
      };
      await run();
      final row = await job();
      expect(row['items'][0]['etags'], {'1': '"tag-0"'});
      expect(row['nextRetryAt'], isNotNull);
      expect(api.sent('completeUpload'), isEmpty);
      expect(jsonEncode(row), isNot(contains('secret=')));
      api.storage.onPut = null;
      await restart();
      await wake();
      expect(api.storage.parts.map((p) => p.offset), [0, first, first]);
      expect(api.sent('refreshUpload'), hasLength(1));
      final receipt =
          api.sent('completeUpload').single.last as List<UploadPartEtag>;
      expect(receipt.map((r) => r.etag), ['"tag-0"', '"tag-$first"']);
      expect((await current()).published, isTrue);
    },
  );

  test(
    'a signed single PUT is reconciled before renewing the ticket',
    () async {
      api.storage.onPut = (_) async {
        if (api.ticketData.length == 1) {
          api.storage.singles.clear();
          throw const ApiException(
            statusCode: 403,
            fromStorage: true,
            message: 'Expired',
          );
        }
      };
      await run();
      expect((await job())['step'], 'inUpload');
      await wake();
      expect(api.sent('completeUpload').map((call) => call[1]), ['k-0', 'k-1']);
      expect(api.sent('createUploadTicket'), hasLength(2));
      expect(api.calls, isNot(contains('abortUpload')));
      expect((await current()).published, isTrue);
    },
  );

  test('a 422 on completion skips just the declined original', () async {
    api.deniedUploads['k-0'] = const ApiException(
      statusCode: 422,
      code: 'INSTA360_EXPORT_REQUIRED',
      message: 'unsupported',
    );
    await run(2);
    expect((await job())['items'][0]['errorCode'], 'INSTA360_EXPORT_REQUIRED');
    expect(api.remote.keys, ['k-1']);
    expect((await current()).published, isTrue);
  });

  for (final status in [401, 403]) {
    test(
      'expired multipart grant $status renews without parking the account',
      () async {
        api.multipart = true;
        api.storage.onPut = (_) async {
          if (api.storage.parts.length == 2) {
            throw ApiException(
              statusCode: status,
              fromStorage: true,
              message: 'Expired private URL',
            );
          }
        };
        await run();
        expect((await job())['step'], 'inUpload');
        await wake();
        expect(api.sent('refreshUpload'), hasLength(1));
        expect(api.storage.parts.where((p) => p.offset == 0), hasLength(1));
        expect((await current()).published, isTrue);
      },
    );
  }

  test(
    '51 files, partial rejection and a lost batch replay by original key',
    () async {
      api.rejects['k-3'] = 'NOT_A_PANORAMA';
      api.lostBatch = true;
      await run(51);
      expect((await job())['derivePosted'], isTrue);
      await restart();
      await wake();
      final batches = api
          .sent('scenesFromUploads')
          .map((args) => args[1] as List<FromUploadItemBody>)
          .toList();
      expect(batches.map((b) => b.length), [50, 50, 1]);
      expect(batches[0].map((i) => i.key), batches[1].map((i) => i.key));
      expect(api.remote, hasLength(50));
      expect(api.storage.singles, hasLength(51));
      expect((await job())['items'][3]['errorCode'], 'NOT_A_PANORAMA');
      expect((await current()).status, AssetStatus.ready);
      expect((await current()).published, isTrue);
    },
  );

  for (final status in ['NOT_A_PANORAMA', 'INSTA360_EXPORT_REQUIRED']) {
    test('a server $status rejection does not fail a good upload', () async {
      api.rejects['k-0'] = status;
      await run(2);
      expect((await job())['items'][0]['errorCode'], status);
      expect((await current()).remoteSceneId, 'scene-k-1');
      expect((await current()).published, isTrue);
    });
  }

  for (final reason in [
    'all rejected',
    'wrong index',
    'stale original',
    'unchecked privacy',
    'worker failed',
  ]) {
    test(
      '$reason cannot expose the originals or charge for assembly',
      () async {
        if (reason == 'all rejected') api.rejects['k-0'] = 'NOT_A_PANORAMA';
        if (reason == 'wrong index') api.badIndex = true;
        if (reason == 'stale original') api.stale = true;
        if (reason == 'unchecked privacy') api.stalePrivacy = true;
        if (reason == 'worker failed') {
          api.errors['k-0'] = 'PRIVACY_UNAVAILABLE';
        }
        await run();
        expect((await current()).status, AssetStatus.failed);
        expect((await current()).published, isFalse);
        expect(api.sent('assembleTour'), isEmpty);
        expect(api.calls, isNot(contains('publish:tour')));
        expect(jsonEncode(await job()), isNot(contains('private info')));
      },
    );
  }

  test('a lost publish reply cannot undo a later unpublish', () async {
    api.failPublishOnce = true;
    await run();
    expect((await job())['step'], 'publish');
    expect((await current()).published, isFalse);
    // The owner received a link, then unpublished on another device.
    api.draftShareCode = 'previousCode';
    await restart();
    await wake();
    await queue.retry(asset.id);
    await queue.pump();
    expect((await job())['errorCode'], 'VISIBILITY_CHANGED');
    expect((await current()).published, isFalse);
    expect(api.calls, isNot(contains('publish:tour')));
    expect(api.sent('assembleTour'), hasLength(1));
  });

  test('409 waits 30 seconds and replays assembly with one receipt', () async {
    api.assemblyError = const ApiException(
      statusCode: 409,
      code: 'SCENES_PROCESSING',
      message: 'processing',
    );
    await run();
    final row = await job();
    expect(row['step'], 'inAssemble');
    final wait = DateTime.fromMillisecondsSinceEpoch(row['nextPollAt'])
        .difference(DateTime.now())
        .inSeconds;
    expect(wait, inInclusiveRange(25, 30));
    expect((await current()).published, isFalse);
    api.assemblyError = null;
    await wake();
    expect(api.sent('assembleTour').map((a) => a.last).toSet(), hasLength(1));
    expect((await current()).status, AssetStatus.ready);
  });

  for (final reason in [
    'QUOTA_EXCEEDED',
    'SCENE_NOT_READY',
    'ASSEMBLY_FAILED',
  ]) {
    test('$reason preserves ready scenes and allows sharing', () async {
      if (reason == 'ASSEMBLY_FAILED') {
        api.failedAssembly = true;
      } else {
        api.assemblyError = ApiException(
          statusCode: reason == 'QUOTA_EXCEEDED' ? 402 : 409,
          code: reason,
          message: 'Non-fatal',
        );
      }
      await run();
      expect((await job())['assembleErrorCode'], reason);
      expect((await current()).published, isTrue);
      expect((await current()).status, AssetStatus.ready);
    });
  }

  for (final collection in ['assets', 'upload_queue']) {
    test(
      'private manifest survives a crash before saving $collection',
      () async {
        store.refuseUpsert = (key, _) => key == collection;
        await expectLater(run(), throwsA(isA<FileSystemException>()));
        selection.close();
        final dir = Directory('${root.path}/intake-${asset.id}');
        expect(dir.existsSync(), isTrue);
        expect(File('${dir.path}/.draft.json').existsSync(), isFalse);
        IntakeDraft.sweep(docs, 'owner');
        await sweepOrphanedCaptures(
          store: store,
          docsDir: docs,
          maxAge: Duration.zero,
        );
        expect(File('${dir.path}/001.png').existsSync(), isTrue);
        store.refuseUpsert = null;
        owner = 'other';
        await restart();
        expect(api.calls, isEmpty);
        owner = 'owner';
        await restart();
        expect((await current()).published, isTrue);
        expect(api.sent('createUploadTour'), hasLength(1));
      },
    );
  }

  test('a foreign selection cannot be added to this account', () async {
    final other = IntakeFiles(docs, ownerId: 'other');
    addTearDown(other.close);
    final mine = await add(selection);
    final foreign = await add(other);
    await expectLater(
      queue.enqueueIntake(asset, [mine, foreign]),
      throwsA(anything),
    );
    expect(foreign.file!.existsSync(), isTrue);
    expect(await store.readAll('upload_queue'), isEmpty);
    expect(api.calls, isEmpty);
  });

  test('cancel reconciles a lost completion and avoids aborting a committed object', () async {
    api.after = (name) {
      if (name == 'completeUpload') owner = 'other';
    };
    await run();
    expect(api.confirmed, hasLength(1));
    await queue.cancelIntake(asset.id);
    expect((await job())['step'], 'inUpload');
    owner = 'owner';
    api.after = null;
    await queue.cancelIntake(asset.id);
    await queue.pump();
    expect(api.sent('completeUpload'), hasLength(2));
    expect(api.sent('abortUpload'), isEmpty);
    expect(api.sent('scenesFromUploads'), isEmpty);
    expect((await current()).published, isFalse);
  });

  test(
    'a failed abort can only retry cancellation, never resume uploading',
    () async {
      api.multipart = true;
      api.storage.onPut = (_) async {
        if (api.storage.parts.length == 2) {
          throw const ApiException(
            fromStorage: true,
            code: 'MISSING_ETAG',
            message: 'Missing receipt',
          );
        }
      };
      await run();
      api.after = (name) {
        if (name == 'abortUpload') {
          throw const FormatException('failed cancellation');
        }
      };
      await queue.cancelIntake(asset.id);
      await queue.pump();
      final failed = GalleryState.fromJob(await current(), await job());
      expect(failed.stage, GalleryStage.failed);
      expect(failed.retryCancellation, isTrue);
      expect(failed.canRetry, isTrue);
      api.after = null;
      await queue.retry(asset.id);
      await queue.pump();
      expect(api.sent('abortUpload'), hasLength(2));
      expect(api.sent('scenesFromUploads'), isEmpty);
      expect(
        GalleryState.fromJob(await current(), await job()).stage,
        GalleryStage.stopped,
      );
      await queue.retry(asset.id);
      await queue.pump();
      expect(api.sent('abortUpload'), hasLength(2));
    },
  );

  test(
    'cancel after an incomplete multipart upload aborts only that transfer',
    () async {
      api.multipart = true;
      api.storage.onPut = (_) async {
        if (api.storage.parts.length == 2) {
          throw const ApiException(
            fromStorage: true,
            code: 'MISSING_ETAG',
            message: 'Missing receipt',
          );
        }
      };
      await run();
      await queue.cancelIntake(asset.id);
      await queue.pump();
      expect(api.sent('abortUpload').single, ['tour', 'k-0', 'mp-k-0']);
      expect(api.sent('completeUpload'), isEmpty);
      expect(api.sent('scenesFromUploads'), isEmpty);
      expect((await job())['errorCode'], 'CANCELLED');
    },
  );

  test(
    'concurrent retries after an unavailable store resume one draft',
    () async {
      api.storageError = const ApiException(
        code: 'R2_NOT_CONFIGURED',
        statusCode: 503,
        message: 'private detail',
      );
      await run();
      expect((await job())['errorCode'], 'R2_NOT_CONFIGURED');
      api.storageError = null;
      await Future.wait([queue.retry(asset.id), queue.retry(asset.id)]);
      await queue.pump();
      expect(api.sent('createUploadTour'), hasLength(1));
      expect(api.storage.singles, hasLength(1));
      expect(api.sent('assembleTour'), hasLength(1));
      expect((await current()).published, isTrue);
    },
  );

  for (final mode in ['remove', 'delete', 'purge']) {
    test('$mode removes all and only this intake folder', () async {
      api.pending = true;
      await run(2);
      final target = File((await current()).panoramaPath!).parent;
      final other = IntakeFiles(docs, ownerId: 'other');
      addTearDown(other.close);
      final foreign = await add(other);
      final outside = File('${docs.path}/outside');
      outside.writeAsStringSync('keep');
      await repo.saveAsset(
        (await current()).copyWith(
          thumbnailPath: foreign.file!.path,
          framePaths: [outside.path],
        ),
      );
      final remote = <String>[];
      if (mode == 'purge') {
        await LocalAccountPurge(
          store,
          capturesRoot: root,
          purgeCaches: () async {},
        ).purge('owner');
      } else if (mode == 'delete') {
        final deleting = LocalAssetRepository(
          store,
          capturesRoot: root,
          remoteDelete: (a) async => remote.add(a.remoteTourId!),
        );
        await deleting.deleteAsset(asset.id);
      } else {
        await repo.deleteAsset(asset.id);
      }
      expect(remote, mode == 'delete' ? ['tour'] : <String>[]);
      await restart();
      expect(await repo.getAsset(asset.id), isNull);
      expect(await store.readAll('upload_queue'), isEmpty);
      expect(target.existsSync(), isFalse);
      expect(foreign.file!.existsSync(), isTrue);
      expect(outside.existsSync(), isTrue);
      expect(api.calls, isNot(contains('publish:tour')));
    });
  }
}
