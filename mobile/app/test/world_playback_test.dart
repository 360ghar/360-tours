import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/presentation/asset_detail_screen.dart';
import 'package:tours360/features/assets/presentation/widgets/world_actions.dart';
import 'package:tours360/features/share/data/api_share_repository.dart';
import 'package:tours360/features/share/presentation/share_screen.dart';
import 'package:tours360/features/viewer/presentation/viewer_screen.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'contract/support.dart';
import 'fake_webview.dart';
import 'fakes.dart';
import 'support/l10n_app.dart';

void main() {
  late FakeAdapter adapter;
  late FakeWebViewPlatform platform;
  late FakeAuthRepository auth;
  late FakeAssetRepository assets;
  late UploadQueue queue;
  late BackendApi api;
  late Map<String, dynamic> response;
  late InMemoryStore store;
  late List<Uri> launched;
  late bool online, switchOwner, browser;

  final asset = ScanAsset(
    id: 'A',
    name: 'My video',
    ownerId: 'owner',
    remoteTourId: 'T',
    createdAt: DateTime.utc(2026),
    type: AssetType.model3d,
    status: AssetStatus.ready,
  );
  setUp(() async {
    response = {
      'id': 'T',
      'user_id': 123,
      'title': 'My video',
      'short_code': 'abc123',
      'status': 'published',
      'visibility': 'unlisted',
      'moderation_status': 'approved',
      'worlds': <Map<String, dynamic>>[
        {
          'id': 'W',
          'tour_id': 'T',
          'job_id': 'J',
          'kind': 'splat',
          'url': 'https://media.invalid/secret.sog',
          'status': 'ready',
        },
      ],
    };
    launched = [];
    online = true;
    switchOwner = false;
    browser = true;
    adapter = FakeAdapter((r) {
      if (switchOwner) auth.user = null;
      if (!online) return jsonBody({}, status: 503);
      return jsonBody(response);
    });
    api = BackendApi(dioWith(adapter));
    auth = FakeAuthRepository(
      user: const AppUser(id: 'owner', email: 'owner@example.test'),
    );
    assets = FakeAssetRepository();
    await assets.saveAsset(asset);
    store = InMemoryStore();
    await store.upsert('upload_queue', {
      'id': 'A',
      'revision': 1,
      'step': 'done',
      'assetId': 'A',
      'ownerId': 'owner',
      'flowId': 'flow',
      'tourId': 'T',
      'jobId': 'J',
      'kind': 'world',
      'worldKind': 'splat',
      'mode': 'video',
      'worldId': 'W',
    });
    queue = UploadQueue(
      store,
      api,
      currentOwnerId: () => auth.currentUser?.id,
      getAsset: assets.getAsset,
      saveAsset: assets.saveAsset,
      connectivityChanges: const Stream.empty(),
    );
    addTearDown(queue.dispose);
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
  });

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      localizedApp(
        home: home,
        locale: const Locale('en'),
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          assetRepositoryProvider.overrideWithValue(assets),
          uploadQueueProvider.overrideWithValue(queue),
          backendApiProvider.overrideWithValue(api),
          ownerBrowserProvider.overrideWithValue((url) async {
            launched.add(url);
            return browser;
          }),
        ],
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets(
    'the owner can review a changed plan without failed delivery actions',
    (tester) async {
      await assets.saveAsset(asset.copyWith(status: AssetStatus.failed));
      final job = (await store.readAll('upload_queue')).single;
      await store.upsert('upload_queue', {
        ...job,
        'step': 'failed',
        'lastError': 'PLAN_MODEL_CHANGED',
        'mode': 'floor_plan',
      });
      await show(tester, const AssetDetailScreen(assetId: 'A'));
      expect(find.text('Review in browser'), findsOneWidget);
      expect(find.text('Edit walkthrough'), findsNothing);
      expect(find.text('View published tour'), findsNothing);
      expect(find.text('Share published tour'), findsNothing);
      await tester.ensureVisible(find.text('Review in browser'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review in browser'));
      await tester.pump();
      expect(
        launched.single.toString(),
        'https://tours.360ghar.com/tours/T?review=plan',
      );
      auth.user = null;
      await tester.tap(find.text('Review in browser'));
      await tester.pump();
      expect(launched, hasLength(1));
    },
  );

  testWidgets(
    'completed video links to owner review, editing and released playback',
    (tester) async {
      await show(tester, const AssetDetailScreen(assetId: 'A'));
      expect(find.text('Review in browser'), findsOneWidget);
      expect(find.text('Edit walkthrough'), findsOneWidget);
      expect(find.text('View published tour'), findsOneWidget);
      expect(find.text('Share published tour'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      expect(launched, isEmpty);
      for (final label in ['Review in browser', 'Edit walkthrough']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pump();
      }
      expect(launched.map((u) => u.toString()), [
        'https://tours.360ghar.com/tours/T',
        'https://tours.360ghar.com/tours/T/edit?walkthrough=1',
      ]);
      auth.user = null;
      await tester.tap(find.text('Edit walkthrough'));
      await tester.pump();
      expect(launched, hasLength(2));
    },
  );

  testWidgets(
    'a web-published video opens with walking controls and no credential URL',
    (tester) async {
      await show(tester, const ViewerScreen(assetId: 'A'));
      expect(
        platform.controller?.loaded.single.toString(),
        'https://tours.360ghar.com/embed/T?minimal=0&branding=0',
      );
      expect(find.text('Loading tour…'), findsOneWidget);
      expect(adapter.requests.single.path, '/tours/T');
      expect(adapter.requests.single.method, 'GET');
    },
  );

  test('direct share route never publishes a world draft', () async {
    response['status'] = 'draft';
    response['short_code'] = null;
    final repo = ApiShareRepository(
      api,
      saveAsset: (_) async {},
      verifyShare: queue.verifyShare,
    );
    await expectLater(repo.createLink(asset), throwsStateError);
    expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
  });
  test(
    'world sharing reads the live release without a publish request',
    () async {
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          assetRepositoryProvider.overrideWithValue(assets),
          uploadQueueProvider.overrideWithValue(queue),
          shareRepositoryProvider.overrideWithValue(
            ApiShareRepository(
              api,
              saveAsset: (_) async {},
              verifyShare: queue.verifyShare,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(shareLinkProvider('A').future, (_, _) {});
      addTearDown(sub.close);
      final link = await sub.read();
      expect(link.code, 'abc123');
      expect(adapter.requests.map((r) => r.method), ['GET']);
    },
  );

  testWidgets('owner can retry browser handoff without publishing', (
    tester,
  ) async {
    browser = false;
    await show(tester, const AssetDetailScreen(assetId: 'A'));
    await tester.ensureVisible(find.text('Review in browser'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review in browser'));
    await tester.pump();
    expect(find.textContaining('Could not open the browser'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });
  testWidgets('network retry rechecks the release before creating a viewer', (
    tester,
  ) async {
    online = false;
    await show(tester, const ViewerScreen(assetId: 'A'));
    expect(platform.controller, isNull);
    expect(find.textContaining('Could not verify'), findsOneWidget);
    online = true;
    await tester.tap(find.text('Retry'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(platform.controller?.loaded.single.path, '/embed/T');
    expect(adapter.requests.map((r) => r.method), ['GET', 'GET']);
  });
  for (final scenario in [
    'draft',
    'flagged',
    'private',
    'foreign',
    'job',
    'missing URL',
    'switch',
    'deleted',
    'stale',
    'changed',
  ]) {
    testWidgets('playback and share refuse $scenario', (tester) async {
      switch (scenario) {
        case 'draft':
          response['status'] = 'draft';
        case 'flagged':
          response['moderation_status'] = 'flagged';
        case 'private':
          response['visibility'] = 'private';
        case 'foreign':
          response.remove('user_id');
        case 'job':
          response['worlds'][0]['job_id'] = 'J2';
        case 'missing URL':
          response['worlds'][0]['url'] = null;
        case 'switch':
          switchOwner = true;
        case 'deleted':
          await store.delete('upload_queue', 'A');
        case 'stale':
          response['worlds'][0]['status'] = 'failed';
        case 'changed':
          response['id'] = 'T2';
      }
      await show(tester, const ViewerScreen(assetId: 'A'));
      expect(platform.controller, isNull);
      await tester.runAsync(() async {
        expect(await queue.releasedWorld(asset), isNull);
        await expectLater(queue.verifyShare(asset), throwsStateError);
      });
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    });
  }
}
