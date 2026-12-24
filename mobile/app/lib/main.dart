import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/api/api_client.dart';
import 'core/api/backend_api.dart';
import 'core/app_deep_links.dart';
import 'core/campaign_touch.dart';
import 'core/env.dart';
import 'core/models/models.dart';
import 'core/providers.dart';
import 'core/router.dart';
import 'core/storage/account_caches.dart';
import 'core/storage/local_store.dart';
import 'core/theme/app_theme.dart';
import 'core/upload/upload_queue.dart';
import 'core/upload/upload_sweep.dart';
import 'features/assets/data/local_asset_repository.dart';
import 'features/auth/data/supabase_auth_repository.dart';
import 'features/capture/data/capture_upload_loader.dart';
import 'features/capture/presentation/capture_controller.dart'
    show sweepOrphanedCaptures;
import 'features/settings/domain/locale_preference.dart';
import 'features/share/data/api_share_repository.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Env.load();

  if (!Env.hasSupabase) {
    // Fail loudly at startup instead of mysteriously at first sign-in.
    runApp(const _MissingEnvApp());
    return;
  }

  await Supabase.initialize(
    url: Env.supabaseUrl,
    // Legacy anon keys stay valid; the project still issues them.
    // ignore: deprecated_member_use
    anonKey: Env.supabaseAnonKey,
  );

  final docs = await getApplicationDocumentsDirectory();
  final store = LocalStore(docs);
  final dio = createApiClient();
  final api = BackendApi(dio);

  // Wire the object graph once, here — everything else uses providers.
  late final LocalAssetRepository assets;
  late final SupabaseAuthRepository auth;
  final queue = UploadQueue(
    store,
    api,
    getAsset: (id) => assets.getAsset(id),
    saveAsset: (a) => assets.saveAsset(a),
    saveAssetMerged: (a, merge) =>
        assets.saveAssetMerged(a, merge, requireExisting: true),
    saveRoomMerged: (r, merge) =>
        assets.saveRoomMerged(r, merge, requireExisting: true),
    capturesRoot: Directory('${docs.path}/captures'),
    captureUploadLoader: captureUploadLoader(
      Directory('${docs.path}/captures'),
    ),
    getRooms: (assetId) => assets.getRooms(assetId),
    saveRoom: (r) => assets.saveRoom(r),
    // The queue runs only the signed-in account's jobs.
    currentOwnerId: () => auth.currentUser?.id,
    spatialAiEnabled: Env.spatialAiEnabled,
  );
  assets = LocalAssetRepository(
    store,
    enqueue: queue.enqueue,
    enqueueRoom: queue.enqueueRoom,
    currentOwnerId: () => auth.currentUser?.id,
    waitForUpload: queue.waitForUpload,
    remoteDelete: (a) =>
        forApiOwner(a.ownerId, () => api.deleteTour(a.remoteTourId!)),
    remoteDeleteScene: api.deleteScene,
    readRoomTour: api.getTour,
    roomRemoved: queue.pump,
    cancelRoomCapture: api.cancelCaptureSession,
    readRoomCapture: api.getCaptureSession,
    capturesRoot: Directory('${docs.path}/captures'),
  );
  auth = SupabaseAuthRepository(Supabase.instance.client, api);
  final share = ApiShareRepository(
    api,
    saveAsset: (a) async {
      await assets.saveAssetMerged(a, (current) {
        if (current.ownerId != a.ownerId ||
            auth.currentUser?.id != a.ownerId ||
            current.remoteTourId != a.remoteTourId ||
            current.deletePending) {
          throw StateError('Tour changed');
        }
        return current.copyWith(shareCode: a.shareCode, published: true);
      }, requireExisting: true);
    },
    verifyShare: queue.verifyShare,
  );

  // Resume interrupted uploads and reconcile what a kill left half-done: now,
  // and again each time a different account signs in. A queue with nobody
  // signed in runs nothing, so the sweep waits for a user.
  void resumeUploads(AppUser? user) {
    if (user == null) return;
    unawaited(
      queue.resumeAfterSignIn(user.id, () async {
        await assets.retryPendingDeletes(user.id);
        if (auth.currentUser?.id != user.id) return;
        await sweepStuckUploads(
          store: store,
          ownerId: user.id,
          queue: queue,
          api: api,
        );
      }),
    );
  }

  // Reclaim capture folders of sessions that were never saved.
  unawaited(sweepOrphanedCaptures(store: store));

  CampaignTouch.onCapture = () =>
      reportCustomerSession(dio, auth.currentUser?.id);
  reportCustomerSession(dio, auth.currentUser?.id);
  resumeUploads(auth.currentUser);
  var sweptFor = auth.currentUser?.id;
  auth.authStateChanges().listen((user) {
    if (user?.id != sweptFor) queue.accountChanged();
    reportCustomerSession(dio, user?.id);
    if (user == null) {
      sweptFor = null;
      // Signed out (or the session could not be refreshed): drop the cached
      // server data of the account that was here.
      unawaited(purgeAccountCaches());
      return;
    }
    if (user.id != sweptFor) {
      sweptFor = user.id;
      resumeUploads(user);
    } else {
      unawaited(queue.pump()); // the same account signed in again
    }
  });

  runApp(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        assetRepositoryProvider.overrideWithValue(assets),
        shareRepositoryProvider.overrideWithValue(share),
        backendApiProvider.overrideWithValue(api),
        uploadQueueProvider.overrideWithValue(queue),
        documentsDirProvider.overrideWithValue(docs),
        localStoreProvider.overrideWithValue(store),
      ],
      child: const ToursApp(),
    ),
  );
}

class ToursApp extends ConsumerStatefulWidget {
  const ToursApp({super.key});

  @override
  ConsumerState<ToursApp> createState() => _ToursAppState();
}

class _ToursAppState extends ConsumerState<ToursApp> {
  StreamSubscription<Uri>? _links;

  /// Turns incoming links into navigation; keeps a link pending until the
  /// router's auth state has a user.
  late final AppDeepLinks _deepLinks;

  @override
  void initState() {
    super.initState();
    // Build the router before the deep links: they must listen to the
    // router's auth state after the router does (AppDeepLinks).
    final router = ref.read(routerProvider);
    _deepLinks = AppDeepLinks(
      router: router,
      auth: ref.read(authNotifierProvider),
      assetsOf: (ownerId) =>
          ref.read(assetRepositoryProvider).watchAssets(ownerId).first,
      openBrowser: _openInBrowser,
      isActive: () => mounted,
    );
    // Deep links (share, viewer, create): app_links is their only owner
    // (FlutterDeepLinkingEnabled / flutter_deeplinking_enabled are false).
    // The stream is the only source. On a cold start app_links 7.x sends
    // the link that launched the app to the first listener (iOS replays its
    // launch links, Android flushes the launch intent in onListen). Do not
    // also call getInitialLink: it returns the same link, and the app would
    // handle it twice (two /capture pages for one create link).
    _links = AppLinks().uriLinkStream.listen(_deepLinks.handle);
  }

  Future<void> _openInBrowser(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not open deep link in browser: $e');
    }
  }

  @override
  void dispose() {
    _links?.cancel();
    _deepLinks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: '360 Tours',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // Null (system, or while the setting loads) follows the phone.
      locale: ref.watch(localePreferenceProvider).value?.locale,
    );
  }
}

class _MissingEnvApp extends StatelessWidget {
  const _MissingEnvApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Missing SUPABASE_URL / SUPABASE_ANON_KEY.\n\n'
              'Run with:\nflutter run --dart-define=SUPABASE_URL=… '
              '--dart-define=SUPABASE_ANON_KEY=…',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
