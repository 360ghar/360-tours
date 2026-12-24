import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/storage/local_store.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/data/capture_providers.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/capture_session.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/guided_session.dart';
import 'package:tours360/features/settings/data/local_account_purge.dart';
import 'package:tours360/features/settings/presentation/account_deletion_controller.dart';

import 'fakes.dart';
import 'support/pose_replay.dart';

/// Account deletion on this phone (ExecPlan `ws7-store-readiness.md`, W2):
/// the purge with real files under a temp captures root, and the
/// controller's order (DELETE, purge, done, sign-out). Plain `test()`, so
/// the file I/O runs outside the fake-async zone of `testWidgets`.
void main() {
  const owner = 'u1';
  const other = 'u2';
  const user = AppUser(id: owner, email: 'a@example.com');

  late Directory docs;
  late Directory root;
  late InMemoryStore store;
  late int cachePurges;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('account_deletion');
    root = Directory('${docs.path}/captures')..createSync();
    store = InMemoryStore();
    cachePurges = 0;
  });

  tearDown(() => docs.deleteSync(recursive: true));

  File file(String path) => File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync([1]);

  /// A capture session folder with a frame, a preview and `session.json`.
  Directory session(String path) {
    for (final f in ['frames/0000.jpg', 'preview/0000.jpg', 'session.json']) {
      file('$path/$f');
    }
    return Directory(path);
  }

  LocalAccountPurge purgeOf() => LocalAccountPurge(
    store,
    capturesRoot: root,
    purgeCaches: () async => cachePurges++,
  );

  ScanAsset guidedAsset(String id, String ownerId, String logDir) {
    session(logDir);
    return ScanAsset(
      id: id,
      ownerId: ownerId,
      name: id,
      status: AssetStatus.ready,
      createdAt: DateTime(2026, 12, 17),
      panoramaPath: file('$logDir/stitch/panorama.jpg').path,
      thumbnailPath: file('$logDir/stitch/thumb.jpg').path,
      framePaths: ['$logDir/frames/0000.jpg'],
      captureLogDir: logDir,
      remoteTourId: 'tour-$id',
    );
  }

  Future<void> saveRoom(String id, String assetId, String pano) => store.upsert(
    'rooms',
    {...Room(id: id, assetId: assetId, name: id, panoramaPath: pano).toJson()},
  );

  Future<void> saveLegacySession(
    List<String> framePaths, {
    String? ownerId = owner,
  }) => CaptureSessionStore(store).save(
    CaptureSession(
      id: 'legacy',
      createdAt: DateTime(2026, 12, 17),
      profile: CameraProfile.fallbackWide,
      targetIndex: framePaths.length,
      ownerId: ownerId,
      frames: [
        for (final (i, p) in framePaths.indexed)
          CapturedFrameRecord(
            targetIndex: i,
            path: file(p).path,
            orientation: const FrameOrientation(yaw: 0, pitch: 0),
          ),
      ],
    ),
  );

  Future<void> saveGuided(String sessionDir, {String? ownerId = owner}) =>
      CaptureSessionStore(store).saveGuided(
        GuidedSessionRecord(
          ownerId: ownerId,
          sessionId: 'g1',
          sessionDir: sessionDir,
          mode: CaptureMode.quick,
          createdAt: DateTime.utc(2026, 12, 17),
          plan: planFor(kMainLensK),
          frameByTarget: const {0: 0},
          yawOriginRawDeg: 0,
        ),
      );

  /// Two accounts on one phone. The owner has a guided asset with a guided
  /// room and a legacy room, a legacy asset, upload jobs, an active legacy
  /// session and an active guided session. The other account has a guided
  /// asset with a guided room and an upload job.
  Future<void> seedTwoAccounts() async {
    await store.upsert(
      'assets',
      guidedAsset('a1', owner, '${root.path}/1000').toJson(),
    );
    session('${root.path}/2000');
    await saveRoom(
      'r1',
      'a1',
      file('${root.path}/2000/stitch/panorama.jpg').path,
    );
    await saveRoom('r2', 'a1', file('${root.path}/3000/panorama.jpg').path);
    await store.upsert(
      'assets',
      ScanAsset(
        id: 'a2',
        ownerId: owner,
        name: 'legacy',
        status: AssetStatus.ready,
        createdAt: DateTime(2026, 12, 16),
        panoramaPath: file('${docs.path}/panoramas/a2.jpg').path,
        thumbnailPath: file('${docs.path}/panoramas/a2_thumb.jpg').path,
        framePaths: [
          file('${root.path}/4000/frame_0.jpg').path,
          file('${root.path}/4000/frame_1.jpg').path,
        ],
      ).toJson(),
    );
    await store.upsert(
      'assets',
      guidedAsset('b1', other, '${root.path}/7000').toJson(),
    );
    session('${root.path}/8000');
    await saveRoom(
      'rb',
      'b1',
      file('${root.path}/8000/stitch/panorama.jpg').path,
    );
    await store.writeAll('upload_queue', [
      {'id': 'job-a1', 'ownerId': owner, 'assetId': 'a1', 'step': 'presign'},
      {
        'id': 'job-r1',
        'ownerId': owner,
        'assetId': 'a1',
        'kind': 'room',
        'step': 'presign',
      },
      {'id': 'job-b1', 'ownerId': other, 'assetId': 'b1', 'step': 'presign'},
    ]);
    await saveLegacySession([
      '${root.path}/5000/frame_0.jpg',
      '${root.path}/5000/frame_1.jpg',
    ]);
    session('${root.path}/6000');
    await saveGuided('${root.path}/6000');
    file('${docs.path}/outside/keep.jpg');
  }

  Future<List<String>> ids(String collection) async => [
    for (final r in await store.readAll(collection)) r['id'] as String,
  ];

  bool exists(String path) =>
      FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;

  /// Every file and record of the owner is gone; the other account and the
  /// files outside the captures root stay.
  Future<void> expectOwnerPurged() async {
    expect(await ids('assets'), ['b1']);
    expect(await ids('rooms'), ['rb']);
    expect(await ids('upload_queue'), ['job-b1']);
    expect(await store.readAll('capture_sessions'), isEmpty);
    for (final gone in [
      '${root.path}/1000', // captureLogDir with the asset files
      '${root.path}/2000', // guided room session folder
      '${root.path}/3000/panorama.jpg', // legacy room panorama
      '${docs.path}/panoramas/a2.jpg',
      '${docs.path}/panoramas/a2_thumb.jpg',
      '${root.path}/4000/frame_0.jpg',
      '${root.path}/4000/frame_1.jpg',
      '${root.path}/5000', // legacy session frames (empty folder goes)
      '${root.path}/6000', // active guided session folder
    ]) {
      expect(exists(gone), isFalse, reason: gone);
    }
    for (final kept in [
      '${root.path}/7000/frames/0000.jpg',
      '${root.path}/7000/stitch/panorama.jpg',
      '${root.path}/8000/stitch/panorama.jpg',
      '${docs.path}/outside/keep.jpg',
      root.path,
    ]) {
      expect(exists(kept), isTrue, reason: kept);
    }
  }

  group('LocalAccountPurge', () {
    test(
      'deletes only the matching private gallery drafts after a kill',
      () async {
        Directory draft(int i, String owner) {
          final id = 'aabbccdd-1010-4321-a321-00000000000$i';
          final dir = Directory('${docs.path}/intake/$id')
            ..createSync(recursive: true);
          File('${dir.path}/.draft.json').writeAsStringSync(
            jsonEncode({
              'schema': 'tours360.intake-draft/1',
              'owner_id': owner,
              'asset_id': id,
            }),
          );
          file('${dir.path}/001.jpg');
          file('${dir.path}/002.part');
          return dir;
        }

        final mine = draft(1, 'me');
        final other = draft(2, 'someone-else');
        final untrusted = draft(3, 'me');
        final unrelated = draft(4, 'me');
        final untouched = file('${docs.path}/outside.jpg');
        Link('${untrusted.path}/003.jpg').createSync(untouched.path);
        file('${unrelated.path}/manifest.json');
        await purgeOf().purge('me');
        expect(mine.existsSync(), isFalse);
        expect(other.listSync(), hasLength(3));
        expect(untrusted.listSync(), hasLength(4));
        expect(unrelated.listSync(), hasLength(4));
        expect(untouched.existsSync(), isTrue);
      },
    );
    test('deletes the records and files of the owner only', () async {
      await seedTwoAccounts();

      await purgeOf().purge(owner);

      await expectOwnerPurged();
      expect(cachePurges, 1);
    });

    test(
      'a corrupt duplicate cannot delete a live foreign asset or job',
      () async {
        final foreign = guidedAsset('same', other, '${root.path}/foreign');
        await store.writeAll('assets', [
          foreign.toJson(),
          {'id': 'same', 'ownerId': owner},
        ]);
        await store.writeAll('upload_queue', [
          {'id': 'other', 'assetId': 'same', 'ownerId': other},
          {'id': 'mine', 'assetId': 'same', 'ownerId': owner},
        ]);
        await purgeOf().purge(owner);
        expect(await store.readAll('assets'), [foreign.toJson()]);
        expect(await ids('upload_queue'), ['other']);
        expect(exists('${root.path}/foreign'), isTrue);
      },
    );

    test(
      'owner cleanup preserves a concurrent upsert for another account',
      () async {
        const queue = 'upload_queue';
        const replacement = {'id': 'job', 'assetId': 'same', 'ownerId': other};
        await store.upsert(queue, {
          'id': 'job',
          'assetId': 'same',
          'ownerId': owner,
        });
        await Future.wait([
          LocalAssetRepository(store).deleteOwnedUploadJobs(owner, {'same'}),
          store.upsert(queue, replacement),
        ]);
        expect(await store.readAll(queue), [replacement]);
      },
    );

    test(
      'corrupt and quarantined assets purge only matching owned jobs',
      () async {
        final disk = LocalStore(docs);
        await disk.writeAll('assets', [
          {'id': 'corrupt', 'ownerId': owner},
        ]);
        await disk.writeAll('assets_quarantine', [
          {
            'id': 'q',
            'record': {'id': 'held', 'ownerId': owner},
          },
        ]);
        final keep = [
          {'id': 'same-id', 'assetId': 'corrupt', 'ownerId': other},
          {'id': 'foreign', 'assetId': 'held', 'ownerId': other},
          {'id': 'ownerless', 'assetId': 'held'},
          {'id': 'unrelated', 'assetId': 'different', 'ownerId': owner},
        ];
        await disk.writeAll('upload_queue', [
          {
            'id': 'same-id',
            'assetId': 'corrupt',
            'ownerId': owner,
            'kind': 'world',
          },
          {'id': 'intake-held', 'assetId': 'held', 'ownerId': owner},
          ...keep,
        ]);
        await LocalAccountPurge(
          disk,
          capturesRoot: root,
          purgeCaches: () async {},
        ).purge(owner);
        expect(await disk.readAll('assets'), isEmpty);
        expect(await disk.readAll('assets_quarantine'), isEmpty);
        expect(await LocalStore(docs).readAll('upload_queue'), keep);
      },
    );

    test('set-aside records of the owner go with their files; those of '
        'another account stay (review F18)', () async {
      session('${root.path}/9000');
      session('${root.path}/9100');
      file('${root.path}/9100/stitch/panorama.jpg');
      session('${root.path}/9900');
      final outside = file('${docs.path}/outside/keep.jpg');
      Map<String, dynamic> held(Map<String, dynamic> record) => {
        'id': 'q-${record['id']}',
        'reason': 'FormatException',
        'quarantinedAt': 1,
        'record': record,
      };
      await store.writeAll('assets_quarantine', [
        held({
          ...guidedAsset('q1', owner, '${root.path}/9000').toJson(),
          // A path outside the documents folder is not trusted.
          'thumbnailPath': '${docs.path}/../not_ours.jpg',
        }),
        held(guidedAsset('q2', other, '${root.path}/9900').toJson()),
      ]);
      await store.writeAll('rooms_quarantine', [
        held(
          Room(
            id: 'qr1',
            assetId: 'q1',
            name: 'qr1',
            panoramaPath: '${root.path}/9100/stitch/panorama.jpg',
          ).toJson(),
        ),
      ]);
      await saveRoom('r9', 'q1', '${root.path}/9200/panorama.jpg');
      file('${root.path}/9200/panorama.jpg');

      await purgeOf().purge(owner);

      final heldAssets = await store.readAll('assets_quarantine');
      expect([for (final e in heldAssets) (e['record'] as Map)['id']], ['q2']);
      expect(await store.readAll('rooms_quarantine'), isEmpty);
      expect(await ids('rooms'), isNot(contains('r9')));
      expect(Directory('${root.path}/9000').existsSync(), isFalse);
      expect(Directory('${root.path}/9100').existsSync(), isFalse);
      expect(File('${root.path}/9200/panorama.jpg').existsSync(), isFalse);
      expect(Directory('${root.path}/9900').existsSync(), isTrue);
      expect(outside.existsSync(), isTrue);
    });

    test('set-aside paths that another record owns, or outside the '
        'captures root, stay (review F18)', () async {
      await seedTwoAccounts();
      final storeFile = file('${docs.path}/rooms.json');
      await store.writeAll('assets_quarantine', [
        {
          'id': 'q-bad',
          'reason': 'FormatException',
          'quarantinedAt': 1,
          'record': {
            ...guidedAsset('q3', owner, '${root.path}/7000').toJson(),
            'panoramaPath': storeFile.path,
            'thumbnailPath': null,
            'framePaths': ['${root.path}/7000/frames/0000.jpg'],
          },
        },
      ]);

      await purgeOf().purge(owner);

      expect(await store.readAll('assets_quarantine'), isEmpty);
      expect(storeFile.existsSync(), isTrue);
      await expectOwnerPurged();
    });

    test('folders outside the captures root stay', () async {
      final log = session('${docs.path}/outside_log');
      await store.upsert('assets', {
        ...guidedAsset('a3', owner, log.path).toJson(),
        // Only the folder matters here: asset files are deleted anywhere.
        'panoramaPath': null,
        'thumbnailPath': null,
        'framePaths': <String>[],
      });
      await saveLegacySession(['${docs.path}/outside_legacy/frame_0.jpg']);
      final guided = session('${docs.path}/outside_guided');
      // A `..` segment must not reach the documents folder.
      await saveGuided('${root.path}/../outside_guided');

      await purgeOf().purge(owner);

      expect(await ids('assets'), isEmpty);
      expect(await store.readAll('capture_sessions'), isEmpty);
      expect(exists('${log.path}/frames/0000.jpg'), isTrue);
      expect(exists('${docs.path}/outside_legacy/frame_0.jpg'), isTrue);
      expect(exists('${guided.path}/session.json'), isTrue);
    });

    test('a guided folder that a remaining record owns stays', () async {
      await store.upsert(
        'assets',
        guidedAsset('b1', other, '${root.path}/7000').toJson(),
      );
      // A kill between the other account's save and its record clear.
      await saveGuided('${root.path}/7000');

      await purgeOf().purge(owner);

      expect(await ids('assets'), ['b1']);
      expect(await store.readAll('capture_sessions'), isEmpty);
      expect(exists('${root.path}/7000/frames/0000.jpg'), isTrue);
    });

    test(
      'a remaining parent-folder reference protects legacy frames',
      () async {
        final frame = file('${root.path}/7100/frames/001.jpg').path;
        await store.upsert('assets', {
          ...guidedAsset('b1', other, '${root.path}/7100').toJson(),
          'framePaths': <String>[],
          'panoramaPath': null,
          'thumbnailPath': null,
        });
        await saveLegacySession([frame]);
        await purgeOf().purge(owner);
        expect(await store.readAll('capture_sessions'), isEmpty);
        expect(exists(frame), isTrue);
      },
    );

    test('legacy frames that a remaining record owns stay', () async {
      final frame = '${root.path}/7000/frames/0000.jpg';
      await store.upsert(
        'assets',
        guidedAsset('b1', other, '${root.path}/7000').toJson(),
      );
      await saveLegacySession([frame]);

      await purgeOf().purge(owner);

      expect(await store.readAll('capture_sessions'), isEmpty);
      expect(exists(frame), isTrue);
    });

    test('an unreadable guided record: its folder goes, the record is '
        'cleared', () async {
      session('${root.path}/6000');
      await store.upsert('capture_sessions', {
        'id': CaptureSessionStore.activeGuidedId,
        'sessionDir': '${root.path}/6000',
        'version': 99,
        'ownerId': owner,
      });
      await expectLater(
        CaptureSessionStore(store).loadGuided(),
        throwsFormatException,
      );

      await purgeOf().purge(owner);

      expect(exists('${root.path}/6000'), isFalse);
      expect(await store.readAll('capture_sessions'), isEmpty);
    });

    test('the sessions of another account stay with their files '
        '(review F4)', () async {
      await saveLegacySession([
        '${root.path}/5000/frame_0.jpg',
      ], ownerId: other);
      session('${root.path}/6000');
      await saveGuided('${root.path}/6000', ownerId: other);

      await purgeOf().purge(owner);

      expect(await ids('capture_sessions'), [
        'active',
        CaptureSessionStore.activeGuidedId,
      ]);
      expect(exists('${root.path}/5000/frame_0.jpg'), isTrue);
      expect(exists('${root.path}/6000/session.json'), isTrue);
    });

    test('sessions with no owner (an older build) stay with their files '
        '(review F4)', () async {
      await saveLegacySession(['${root.path}/5000/frame_0.jpg'], ownerId: null);
      session('${root.path}/6000');
      await saveGuided('${root.path}/6000', ownerId: null);

      await purgeOf().purge(owner);

      expect(await store.readAll('capture_sessions'), hasLength(2));
      expect(exists('${root.path}/5000/frame_0.jpg'), isTrue);
      expect(exists('${root.path}/6000/session.json'), isTrue);
    });

    test('a failed read of the owned paths keeps the session files, the '
        'records go (review F3)', () async {
      store = _FailingStore('rooms_quarantine');
      await saveLegacySession(['${root.path}/5000/frame_0.jpg']);
      session('${root.path}/6000');
      await saveGuided('${root.path}/6000');

      await purgeOf().purge(owner);

      expect(await store.readAll('capture_sessions'), isEmpty);
      expect(exists('${root.path}/5000/frame_0.jpg'), isTrue);
      expect(exists('${root.path}/6000/session.json'), isTrue);
      expect(cachePurges, 1);
    });

    test('a set-aside collection file keeps the legacy frames', () async {
      await saveLegacySession(['${root.path}/5000/frame_0.jpg']);
      file('${docs.path}/assets_quarantine.json.corrupt-1765880000000');

      await purgeOf().purge(owner);

      expect(exists('${root.path}/5000/frame_0.jpg'), isTrue);
      expect(await store.readAll('capture_sessions'), isEmpty);
    });

    test('a set-aside collection file keeps the guided folder', () async {
      session('${root.path}/6000');
      await saveGuided('${root.path}/6000');
      file('${docs.path}/assets.json.corrupt-1765880000000');

      await purgeOf().purge(owner);

      expect(exists('${root.path}/6000/session.json'), isTrue);
      expect(await store.readAll('capture_sessions'), isEmpty);
    });
  });

  group('AccountDeletionController', () {
    late FakeBackendApi api;
    late FakeAuthRepository auth;
    late List<String> remoteDeletes;
    late ProviderContainer container;

    setUp(() {
      api = FakeBackendApi();
      auth = FakeAuthRepository(user: user);
      remoteDeletes = [];
      container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          backendApiProvider.overrideWithValue(api),
          localStoreProvider.overrideWithValue(store),
          capturesRootProvider.overrideWithValue(root),
          // The app's repository has remote callbacks; the purge must not
          // use it, so any remote delete here fails the test.
          assetRepositoryProvider.overrideWithValue(
            LocalAssetRepository(
              store,
              remoteDelete: (a) async => remoteDeletes.add(a.id),
              remoteDeleteScene: (id) async => remoteDeletes.add(id),
              capturesRoot: root,
            ),
          ),
          localAccountPurgeProvider.overrideWithValue(purgeOf()),
        ],
      );
    });

    tearDown(() => container.dispose());

    AccountDeletionState stateOf() =>
        container.read(accountDeletionControllerProvider);

    /// Runs the deletion while a listener keeps the autoDispose controller.
    Future<void> deleteAccount() async {
      final sub = container.listen(
        accountDeletionControllerProvider,
        (_, _) {},
      );
      await container
          .read(accountDeletionControllerProvider.notifier)
          .deleteAccount();
      expect(sub.read().phase, isNot(AccountDeletionPhase.deleting));
      sub.close();
    }

    test('204: the local data goes with no backend call after the DELETE, '
        'then done and sign-out', () async {
      await seedTwoAccounts();
      final phases = <AccountDeletionPhase>[];
      final sub = container.listen(
        accountDeletionControllerProvider,
        (_, next) => phases.add(next.phase),
      );

      await container
          .read(accountDeletionControllerProvider.notifier)
          .deleteAccount();

      expect(api.calls, ['deleteMyAccount']);
      expect(remoteDeletes, isEmpty);
      await expectOwnerPurged();
      expect(cachePurges, 1);
      expect(phases, [
        AccountDeletionPhase.deleting,
        AccountDeletionPhase.done,
      ]);
      expect(auth.signOutCalls, 1);
      sub.close();
    });

    test('a sign-out that throws still ends in done', () async {
      auth.signOutError = Exception('offline');

      await deleteAccount();

      expect(stateOf().phase, AccountDeletionPhase.done);
      expect(auth.signOutCalls, 1);
    });

    test('503 keeps the session, every record and every file', () async {
      await seedTwoAccounts();
      final before = {
        for (final c in ['assets', 'rooms', 'upload_queue', 'capture_sessions'])
          c: await ids(c),
      };
      api.deleteAccountError = const ApiException(
        statusCode: 503,
        code: 'SERVICE_UNAVAILABLE',
        message: 'Try again.',
        retryAfter: Duration(seconds: 30),
      );
      final sub = container.listen(
        accountDeletionControllerProvider,
        (_, _) {},
      );

      await container
          .read(accountDeletionControllerProvider.notifier)
          .deleteAccount();

      final s = sub.read();
      expect(s.phase, AccountDeletionPhase.failed);
      expect(s.error?.statusCode, 503);
      expect(auth.signOutCalls, 0);
      expect(cachePurges, 0);
      for (final c in before.keys) {
        expect(await ids(c), before[c], reason: c);
      }
      for (final kept in [
        '${root.path}/1000/frames/0000.jpg',
        '${root.path}/2000/stitch/panorama.jpg',
        '${root.path}/3000/panorama.jpg',
        '${docs.path}/panoramas/a2.jpg',
        '${root.path}/4000/frame_0.jpg',
        '${root.path}/5000/frame_0.jpg',
        '${root.path}/6000/session.json',
      ]) {
        expect(exists(kept), isTrue, reason: kept);
      }
      sub.close();
    });

    test('a retry after a failure deletes the account', () async {
      api.deleteAccountError = const ApiException(
        message: 'x',
        isNetwork: true,
      );
      final sub = container.listen(
        accountDeletionControllerProvider,
        (_, _) {},
      );
      final controller = container.read(
        accountDeletionControllerProvider.notifier,
      );
      await controller.deleteAccount();
      expect(sub.read().phase, AccountDeletionPhase.failed);

      api.deleteAccountError = null;
      await controller.deleteAccount();

      expect(sub.read().phase, AccountDeletionPhase.done);
      expect(api.calls, ['deleteMyAccount', 'deleteMyAccount']);
      expect(auth.signOutCalls, 1);
      sub.close();
    });

    test(
      'the purge and the sign-out run after the controller is disposed',
      () async {
        await seedTwoAccounts();
        api.deleteAccountGate = Completer<void>();
        final sub = container.listen(
          accountDeletionControllerProvider,
          (_, _) {},
        );
        final run = container
            .read(accountDeletionControllerProvider.notifier)
            .deleteAccount();
        expect(sub.read().phase, AccountDeletionPhase.deleting);

        // A sign-out elsewhere (a 401) closes the screen during the DELETE.
        sub.close();
        container.dispose();
        api.deleteAccountGate!.complete();
        await run;

        await expectOwnerPurged();
        expect(auth.signOutCalls, 1);
        // tearDown disposes again: a no-op.
      },
    );

    test('another account that signs in during the DELETE stays signed in '
        '(review F24)', () async {
      await seedTwoAccounts();
      api.deleteAccountGate = Completer<void>();
      final sub = container.listen(
        accountDeletionControllerProvider,
        (_, _) {},
      );
      final run = container
          .read(accountDeletionControllerProvider.notifier)
          .deleteAccount();
      auth.user = const AppUser(id: 'someone-else', email: 'b@example.com');
      api.deleteAccountGate!.complete();
      await run;

      await expectOwnerPurged();
      expect(auth.signOutCalls, 0);
      sub.close();
    });

    test('no signed-in user: nothing is called', () async {
      auth.user = null;

      await deleteAccount();

      expect(api.calls, isEmpty);
      expect(stateOf().phase, AccountDeletionPhase.idle);
    });
  });
}

/// A store whose reads of [failing] throw, as a storage error would.
class _FailingStore extends InMemoryStore {
  _FailingStore(this.failing);

  final String failing;

  @override
  Future<List<Map<String, dynamic>>> readAll(String collection) {
    if (collection == failing) {
      throw const FileSystemException('read failed');
    }
    return super.readAll(collection);
  }
}
