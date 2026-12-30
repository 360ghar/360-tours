import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/api/backend_api.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/share/presentation/recipient_links.dart';

import 'contract/support.dart';
import 'fakes.dart';
import 'support/l10n_app.dart';

class _VerifiedQueue extends UploadQueue {
  _VerifiedQueue(InMemoryStore store, LocalAssetRepository repo)
    : super(
        store,
        FakeBackendApi(),
        getAsset: repo.getAsset,
        saveAsset: repo.saveAsset,
        currentOwnerId: () => 'owner',
        connectivityChanges: const Stream.empty(),
      );
  @override
  Future<void> verifyShare(ScanAsset asset) async {}
}

void main() {
  testWidgets(
    'unavailable share sheet warns after WhatsApp fallback and reloads links',
    (tester) async {
      final store = InMemoryStore();
      final repo = LocalAssetRepository(store);
      final queue = _VerifiedQueue(store, repo);
      addTearDown(queue.dispose);
      final asset = ScanAsset(
        id: 'a',
        ownerId: 'owner',
        name: 'Bedroom',
        status: AssetStatus.ready,
        createdAt: DateTime.utc(2026),
        remoteTourId: 'tour',
      );
      await repo.saveAsset(asset);
      final auth = FakeAuthRepository(
        user: const AppUser(id: 'owner', email: 'mine@example.test'),
        events: const Stream.empty(),
      );
      const code = 'long_opaque-example-0123456789ab';
      final link = {
        'id': 'L1',
        'code': code,
        'url': 'https://api.360ghar.com/v/$code',
        'created_at': '2026-01-01T00:00:00Z',
        'opens': 2,
        'revoked_at': null,
      };
      final adapter = FakeAdapter(
        (o) => jsonBody(
          o.method == 'GET'
              ? {
                  'items': [link],
                  'has_more': false,
                  'limit': 100,
                  'next_cursor': null,
                }
              : link,
        ),
      );
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger = tester.binding.defaultBinaryMessenger;
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      messenger.setMockMethodCallHandler(launcher, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
      Object? text;
      messenger.setMockMethodCallHandler(share, (call) async {
        text = call.arguments['text'];
        return 'dev.fluttercommunity.plus/share/unavailable';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(share, null));
      await tester.pumpWidget(
        localizedApp(
          locale: const Locale('en'),
          home: Scaffold(body: RecipientLinks(asset: asset)),
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            assetRepositoryProvider.overrideWithValue(repo),
            uploadQueueProvider.overrideWithValue(queue),
            backendApiProvider.overrideWithValue(BackendApi(dioWith(adapter))),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send a new link on WhatsApp'));
      await tester.pumpAndSettle();
      expect(text, link['url']);
      expect(
        find.text('Sharing is unavailable on this device.'),
        findsOneWidget,
      );
      expect(find.text('2 opens'), findsOneWidget);
      expect(find.textContaining('Jan 1, 2026, '), findsOneWidget);
      expect(adapter.requests.map((r) => r.method), ['POST', 'GET']);
    },
  );
}
