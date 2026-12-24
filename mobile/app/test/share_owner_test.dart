import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/share/data/api_share_repository.dart';
import 'package:tours360/features/share/presentation/share_screen.dart';

import 'fakes.dart';

class _Read extends FakeAssetRepository {
  final result = Completer<ScanAsset?>();
  @override
  Future<ScanAsset?> getAsset(String id) => result.future;
}

void main() {
  const account = AppUser(id: 'u', email: 'owner@example.test');
  for (final scenario in ['owner', 'switched', 'foreign', 'gallery']) {
    test(
      'share link waits for an owner-matched published asset on $scenario read',
      () async {
        final store = _Read();
        final auth = FakeAuthRepository(user: account);
        final api = FakeBackendApi();
        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            assetRepositoryProvider.overrideWithValue(store),
            shareRepositoryProvider.overrideWithValue(
              ApiShareRepository(api, saveAsset: (_) async {}),
            ),
          ],
          retry: (_, _) => null,
        );
        addTearDown(container.dispose);
        final pending = container.read(shareLinkProvider('a').future);
        if (scenario == 'switched') auth.user = null;
        final asset = ScanAsset(
          id: 'a',
          name: 'Bedroom',
          ownerId: scenario == 'foreign' ? 'other' : 'u',
          remoteTourId: 'tour',
          shareCode: 'saved',
          createdAt: DateTime.utc(2026),
          galleryUpload: scenario == 'gallery',
          published: scenario != 'gallery',
        );
        store.result.complete(asset);
        if (scenario == 'owner') {
          expect((await pending).code, 'saved');
        } else {
          await expectLater(pending, throwsStateError);
        }
        expect(api.calls, isEmpty);
      },
    );
  }
}
