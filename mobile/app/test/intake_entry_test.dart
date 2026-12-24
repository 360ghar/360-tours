import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/assets/presentation/asset_list_screen.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';
import 'package:tours360/features/intake/presentation/intake_screen.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'fakes.dart';
import 'support/capture_entry_overrides.dart' show pumpUntil;
import 'support/gallery_api.dart';

class _Picker implements IntakePicker {
  @override
  Future<List<PickedFile>> pickPhotos() async => [
    PickedFile(
      name: 'home.jpg',
      openRead: () =>
          Stream.value(img.encodeJpg(img.Image(width: 120, height: 60))),
    ),
    PickedFile(name: 'unusable.insp', openRead: () => const Stream.empty()),
  ];
  @override
  Future<List<PickedFile>> pickFiles() => pickPhotos();
}

void main() {
  for (final language in ['en', 'hi']) {
    testWidgets(
      '$language open gallery and enqueue only accepted panoramas once',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(398, 900);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final docs = Directory.systemTemp.createTempSync('intake-route');
        addTearDown(() => docs.deleteSync(recursive: true));
        final root = Directory('${docs.path}/captures');
        final store = InMemoryStore();
        final api = GalleryApi();
        final auth = FakeAuthRepository(
          user: const AppUser(id: 'owner', email: 'one@example.com'),
        );
        final repo = LocalAssetRepository(store, capturesRoot: root);
        final queue = UploadQueue(
          store,
          api,
          getAsset: repo.getAsset,
          saveAsset: repo.saveAsset,
          capturesRoot: root,
          storage: api.storage,
          currentOwnerId: () => auth.currentUser?.id,
          connectivityChanges: const Stream.empty(),
        );
        addTearDown(queue.dispose);
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const AssetListScreen()),
            GoRoute(path: '/upload', builder: (_, _) => const IntakeScreen()),
          ],
        );
        addTearDown(router.dispose);
        final locale = Locale(language);
        final l = lookupAppLocalizations(locale);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(auth),
              documentsDirProvider.overrideWithValue(docs),
              assetRepositoryProvider.overrideWithValue(repo),
              uploadQueueProvider.overrideWithValue(queue),
              intakePickerProvider.overrideWithValue(_Picker()),
            ],
            child: MaterialApp.router(
              routerConfig: router,
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(l.intakeTitle));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/upload');
        await tester.tap(find.byKey(const Key('intake-consent-accept')));
        await tester.pumpAndSettle();
        final upload = find.byKey(const Key('intake-upload'));
        expect(tester.widget<FilledButton>(upload).onPressed, isNull);
        await tester.tap(find.byKey(const Key('intake-photos')));
        await pumpUntil(
          tester,
          () => find.text('home.jpg').evaluate().isNotEmpty,
        );
        expect(tester.widget<FilledButton>(upload).onPressed, isNotNull);
        expect(api.calls, isEmpty);
        await tester.tap(upload);
        await tester.tap(upload);
        await tester.pumpAndSettle();
        expect(find.byType(IntakeScreen), findsNothing);
        expect(router.state.uri.path, '/');
        final job = (await store.readAll('upload_queue')).single;
        expect(job['kind'], 'intake');
        expect(job['items'], hasLength(1));
        expect(job['ownerId'], 'owner');
        expect((await repo.getAsset(job['assetId']))?.captureLogDir, isNull);
        await pumpUntil(tester, () => api.calls.contains('publish:tour'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        expect(api.sent('createUploadTour'), hasLength(1));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
