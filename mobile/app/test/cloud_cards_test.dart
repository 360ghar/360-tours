import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/models/upload_state.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/assets/presentation/asset_detail_screen.dart';
import 'package:tours360/features/assets/presentation/widgets/asset_detail_controls.dart';
import 'package:tours360/features/assets/presentation/widgets/world_status.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'fakes.dart';
import 'support/l10n_app.dart';

class _Queue extends UploadQueue {
  _Queue(InMemoryStore store, LocalAssetRepository repo)
    : super(
        store,
        FakeBackendApi(),
        getAsset: repo.getAsset,
        saveAsset: repo.saveAsset,
        currentOwnerId: () => 'owner',
        connectivityChanges: const Stream.empty(),
      );
  bool rejectRetry = false;
  int retried = 0, intakeRetries = 0, stops = 0;
  @override
  Future<void> retry(String id) async {
    if (rejectRetry) throw StateError('queue unavailable');
    intakeRetries++;
  }

  @override
  Future<void> cancelIntake(String id) async {
    stops++;
  }

  @override
  Future<void> retryRefinement(String id) async {
    retried++;
  }
}

void main() {
  late LocalAssetRepository repo;
  late InMemoryStore store;
  late _Queue queue;
  late ScanAsset asset;
  late FakeAuthRepository auth;
  late StreamController<AppUser?> events;
  setUp(() {
    events = StreamController.broadcast();
    addTearDown(events.close);
    auth = FakeAuthRepository(
      user: const AppUser(id: 'owner', email: 'mine@example.test'),
      events: events.stream,
    );
    store = InMemoryStore();
    repo = LocalAssetRepository(store);
    queue = _Queue(store, repo);
    addTearDown(queue.dispose);
    asset = ScanAsset(
      id: 'a',
      ownerId: 'owner',
      name: 'Bedroom',
      status: AssetStatus.ready,
      captureLogDir: '/private/a',
      panoramaPath: '/private/a/stitch/panorama.jpg',
      createdAt: DateTime.utc(2026),
      remoteTourId: 'tour',
    );
  });
  Future<void> show(
    WidgetTester tester,
    Locale locale,
    Map<String, dynamic> job, {
    bool large = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = large
        ? const Size(320, 1400)
        : const Size(360, 950);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await repo.saveAsset(asset);
    await store.upsert('upload_queue', {
      'id': 'a',
      'ownerId': 'owner',
      'assetId': 'a',
      'kind': 'asset',
      'csKey': 'private',
      ...job,
    });
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const AssetDetailScreen(assetId: 'a'),
        ),
        GoRoute(
          path: '/asset/:id/view',
          builder: (_, _) => const Text('opened viewer'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          assetRepositoryProvider.overrideWithValue(repo),
          uploadQueueProvider.overrideWithValue(queue),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: large ? 1.5 : 1,
            child: child!,
          ),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('source progress includes both measured endpoints', (
    tester,
  ) async {
    for (final fraction in <double?>[null, 0, .5, 1]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssetProgressCard(
              label: 'Source',
              fraction: fraction,
              detail: 'Progress',
            ),
          ),
        ),
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        fraction,
      );
    }
  });

  testWidgets('Hindi model retry failures stay in the UI', (tester) async {
    const hindi = Locale('hi');
    final l = lookupAppLocalizations(hindi);
    queue.rejectRetry = true;
    await tester.pumpWidget(
      localizedApp(
        locale: hindi,
        overrides: [uploadQueueProvider.overrideWithValue(queue)],
        home: const Scaffold(
          body: WorldStatus(
            job: {'assetId': 'a', 'step': 'failed', 'mode': 'floor_plan'},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(l.cloudWorldFailed), findsOneWidget);
    expect(find.text(l.cloudWorldIllustrated), findsOneWidget);
    await tester.tap(find.text(l.captureRetry));
    await tester.pump();
    expect(find.text(l.cloudActionFailed), findsOneWidget);
  });

  test('a foreign or damaged row cannot expose progress or a ready link', () {
    final row = <String, dynamic>{
      'assetId': 'a',
      'ownerId': 'other',
      'kind': 'intake',
      'step': 'inUpload',
      'items': [
        {'index': 99, 'errorCode': 'PRIVATE'},
      ],
    };
    final missing = GalleryState.fromJob(asset, row);
    expect(missing.rejections, isEmpty);
    expect(missing.canRetry, isFalse);
    expect(missing.stage, isNot(GalleryStage.uploading));
    row
      ..['ownerId'] = 'owner'
      ..['items'] = 123
      ..['errorCode'] = 42
      ..['assembleErrorCode'] = false
      ..['csErrorCode'] = []
      ..['csFrames'] = 'private';
    expect(GalleryState.fromJob(asset, row).total, 0);
    expect(CloudState.fromJob(asset, row).stage, CloudStage.private);
    asset = asset.copyWith(
      published: true,
      remoteSceneId: 'one',
      panoramaUrl: '',
    );
    row
      ..['step'] = 'done'
      ..['kind'] = 'asset'
      ..['sceneId'] = 'one'
      ..['webUrl'] = '';
    expect(CloudState.fromJob(asset, row).stage, CloudStage.private);
  });

  for (final locale in [const Locale('en'), const Locale('hi')]) {
    final l = lookupAppLocalizations(locale);
    testWidgets('$locale pending deletion hides sharing and offers a retry', (
      tester,
    ) async {
      final deleted = <String>[];
      repo = LocalAssetRepository(
        store,
        currentOwnerId: () => 'owner',
        remoteDelete: (a) async => deleted.add(a.remoteTourId!),
      );
      asset = asset.copyWith(
        deletePending: true,
        published: true,
        panoramaUrl: 'https://cdn.test/web',
      );
      await show(tester, locale, {'step': 'done'});
      expect(find.text(l.cloudDeletePending), findsOneWidget);
      expect(find.text(l.cloudShareLink), findsNothing);
      await tester.tap(find.text(l.cloudDeleteRetry));
      await tester.pumpAndSettle();
      expect(deleted, ['tour']);
      expect(await repo.getAsset(asset.id), isNull);
    });
    for (final stage in [
      'csCreate',
      'csFrames',
      'csComplete',
      'csFollow',
      'csRetryImage',
      'waiting-auth',
      'delivery',
      'csVerify',
      'csPublish',
    ]) {
      testWidgets('$locale guided $stage progress', (tester) async {
        asset = asset.copyWith(cloudStitchPending: true);
        await show(tester, locale, {
          'step': stage == 'delivery' ? 'csFollow' : stage,
          if (stage == 'delivery') 'csNextJobId': 'delivery',
          'csFrames': [
            {'registered': true},
            {'uploaded': true},
          ],
        });
        expect(
          find.text(switch (stage) {
            'csFrames' => l.cloudFrames(1, 2),
            'csFollow' => l.cloudStitching,
            'csCreate' => l.cloudPreparing,
            'waiting-auth' => l.cloudSignIn,
            _ => l.cloudFinishing,
          }),
          findsOneWidget,
        );
        expect(find.text(l.cloudRetry), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final pair in {
      'STITCH_QUALITY_FAILED': l.cloudQuality,
      'CAPTURE_NOT_STITCHABLE': l.cloudNotStitchable,
      'QUOTA_EXCEEDED': l.cloudQuota,
      'R2_NOT_CONFIGURED': l.cloudStorage,
      'TIMEOUT': l.cloudTimeout,
      'LOG_UNREADABLE': l.cloudLog,
      'PRIVACY_UNAVAILABLE': l.cloudPrivacy,
      'SCENE_IMAGE_REPLACED': l.cloudChanged,
      'OTHER': l.cloudFailure,
    }.entries) {
      testWidgets('$locale guided failure ${pair.key}', (tester) async {
        asset = asset.copyWith(cloudStitchFailed: true);
        await show(tester, locale, {
          'step': 'failed',
          'lastStep': 'csFollow',
          'csErrorCode': pair.key,
          if (pair.key == 'PRIVACY_UNAVAILABLE') 'csNextJobId': 'retry',
          'lastError': 'private path',
        });
        expect(find.text(pair.value), findsOneWidget);
        expect(find.textContaining('private path'), findsNothing);
        if (pair.key == 'SCENE_IMAGE_REPLACED' ||
            pair.key == 'LOG_UNREADABLE') {
          expect(find.text(l.cloudRetry), findsNothing);
        } else {
          if (pair.key == 'PRIVACY_UNAVAILABLE') {
            expect(find.text(l.cloudFree), findsOneWidget);
            expect(find.text(l.cloudPaid), findsNothing);
          }
          await tester.tap(find.text(l.cloudRetry));
          await tester.pumpAndSettle();
          if (find.text(l.cloudConfirmRetry).evaluate().isNotEmpty) {
            await tester.tap(find.text(l.cloudConfirmRetry));
            await tester.pumpAndSettle();
          }
          expect(queue.retried, 1);
          expect((await repo.getAsset('a'))!.status, AssetStatus.ready);
        }
        await tester.tap(find.text(l.cloudUseCurrent));
        await tester.pumpAndSettle();
        final saved = (await repo.getAsset('a'))!;
        expect(saved.cloudStitchFailed, isFalse);
        expect(saved.published, isFalse);
        expect(saved.panoramaPath, asset.panoramaPath);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      '$locale declining the paid retry keeps the preview and costs nothing',
      (tester) async {
        asset = asset.copyWith(cloudStitchFailed: true);
        await show(tester, locale, {
          'step': 'failed',
          'lastStep': 'csFollow',
          'csErrorCode': 'STITCH_QUALITY_FAILED',
        }, large: true);
        expect(find.text(l.cloudPaid), findsOneWidget);
        await tester.ensureVisible(find.text(l.cloudRetry));
        await tester.tap(find.text(l.cloudRetry));
        await tester.pumpAndSettle();
        expect(find.text(l.cloudConfirmRetry), findsOneWidget);
        final dialog = tester.element(find.byType(AlertDialog));
        await tester.tap(
          find.text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        );
        await tester.pumpAndSettle();
        expect(queue.retried, 0);
        expect((await repo.getAsset('a'))!.cloudStitchFailed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$locale view opens only a published, verified panorama', (
      tester,
    ) async {
      asset = asset.copyWith(
        published: true,
        remoteSceneId: 'non-main',
        panoramaUrl: 'https://cdn.test/web',
      );
      await show(tester, locale, {
        'step': 'done',
        'sceneId': 'non-main',
        'webUrl': 'https://cdn.test/web',
      });
      expect(find.text(l.cloudReady), findsOneWidget);
      await tester.tap(find.text(l.cloudView));
      await tester.pumpAndSettle();
      expect(find.text('opened viewer'), findsOneWidget);
    });

    testWidgets('$locale account change drops the private preview', (
      tester,
    ) async {
      await show(tester, locale, {'step': 'awaitingCaptureSession'});
      expect(find.text('Bedroom'), findsOneWidget);
      expect(find.text(l.capturePrivatePreview), findsOneWidget);
      expect(find.text(l.cloudView), findsNothing);
      auth.user = null;
      events.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Bedroom'), findsNothing);
    });

    for (final step in [
      'inUpload',
      'noReady',
      'cancelled',
      'waiting-auth',
      'inCancel',
      'publish',
      'inFollow',
      'inAssemble',
      'inAssembleFollow',
      'failed',
      'done',
    ]) {
      testWidgets(
        '$locale gallery $step shows private-safe progress and errors',
        (tester) async {
          asset = ScanAsset(
            id: 'a',
            name: 'Gallery',
            galleryUpload: true,
            ownerId: 'owner',
            createdAt: DateTime.utc(2026),
            status: step == 'failed'
                ? AssetStatus.failed
                : step == 'done'
                ? AssetStatus.ready
                : AssetStatus.uploading,
            panoramaPath: '/captures/intake-a/001.png',
            remoteTourId: 'tour',
            published: step == 'done',
          );
          await show(tester, locale, {
            'kind': 'intake',
            'step': const {'noReady', 'cancelled'}.contains(step)
                ? 'failed'
                : step,
            if (step == 'noReady') 'errorCode': 'NO_READY_SCENES',
            if (step == 'cancelled') ...{
              'cancelRequested': true,
              'errorCode': 'CANCELLED',
            },
            'items': [
              {
                'index': 1,
                'uploaded': true,
                'status': step == 'noReady' ? 'rejected' : 'ready',
                if (step == 'noReady') 'errorCode': 'PRIVACY_UNAVAILABLE',
              },
              {
                'index': 2,
                'uploaded': true,
                'status': 'rejected',
                'errorCode': 'NOT_A_PANORAMA',
                'path': 'private place',
              },
              {
                'index': 3,
                'errorCode': 'INSTA360_EXPORT_REQUIRED',
                'status': 'rejected',
              },
            ],
            if (step == 'done') 'assembleErrorCode': 'QUOTA_EXCEEDED',
          });
          expect(find.text(l.intakeUploaded(2, 3)), findsOneWidget);
          expect(
            find.text(l.intakeReadyCount(step == 'noReady' ? 0 : 1)),
            findsOneWidget,
          );
          if (step == 'inFollow') {
            expect(find.text(l.intakeChecking), findsOneWidget);
          }
          if (step == 'done') {
            expect(find.text(l.intakePublished), findsOneWidget);
          }
          if (step == 'failed') {
            expect(find.text(l.intakeProblem), findsOneWidget);
          }
          if (step == 'waiting-auth') {
            expect(find.text(l.cloudSignIn), findsOneWidget);
          }
          if (step == 'publish') {
            expect(find.text(l.intakePublishing), findsOneWidget);
          }
          if (step == 'inCancel') {
            expect(find.text(l.intakeStopping), findsOneWidget);
          }
          if (step == 'failed' || step == 'inUpload') {
            final retry = step == 'failed';
            final action = find.text(retry ? l.intakeRetry : l.intakeStop);
            await tester.ensureVisible(action);
            await tester.tap(action);
            await tester.pump();
            expect(queue.intakeRetries, retry ? 1 : 0);
            expect(queue.stops, retry ? 0 : 1);
          }
          if (step == 'noReady' || step == 'cancelled') {
            expect(
              find.text(
                step == 'noReady' ? l.intakeNoScenes : l.intakeCancelled,
              ),
              findsOneWidget,
            );
            expect(find.text(l.intakeRetry), findsNothing);
          }
          expect(find.textContaining('private place'), findsNothing);
          expect(find.textContaining(l.intakeNotPanorama), findsOneWidget);
          expect(find.textContaining(l.intakeInsta360), findsOneWidget);
          if (step.startsWith('inAssemble')) {
            expect(find.text(l.intakeAssembling), findsOneWidget);
          }
          if (step == 'done') {
            expect(find.text(l.intakeAssemblyQuota), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
