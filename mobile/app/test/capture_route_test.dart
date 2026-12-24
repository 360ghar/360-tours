import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/app_deep_links.dart';
import 'package:tours360/core/env.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/router.dart';
import 'package:tours360/features/assets/presentation/asset_list_screen.dart';
import 'package:tours360/features/auth/presentation/sign_in_screen.dart';
import 'package:tours360/features/capture/presentation/capture_entry_screen.dart';
import 'package:tours360/features/capture/presentation/capture_screen.dart';
import 'package:tours360/features/capture/presentation/widgets/mode_picker_sheet.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'fakes.dart';
import 'support/capture_entry_overrides.dart';

/// `/capture` through the app's real `routerProvider` (ExecPlan
/// `ws7-store-readiness.md`, Validation W1). The entry overrides of
/// `capture_entry_overrides.dart` make both modes runnable with no stored
/// mode, so only the mode picker builds: no camera or permission channel
/// runs.
void main() {
  const user = AppUser(id: 'u1', email: 'a@example.com');

  late CaptureEntryFakes f;
  late StreamController<AppUser?> authEvents;
  late FakeAuthRepository auth;
  late ProviderContainer container;
  late List<String> permissionCalls;
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

  setUp(() {
    // Records any permission request (the legacy screen asks for the camera).
    permissionCalls = [];
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, (call) async {
          permissionCalls.add(call.method);
          return call.method == 'requestPermissions' ? <int, int>{} : 0;
        });
    f = CaptureEntryFakes();
    authEvents = StreamController<AppUser?>.broadcast();
    auth = FakeAuthRepository(events: authEvents.stream);
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
        backendApiProvider.overrideWithValue(FakeBackendApi()),
        ...f.overrides,
      ],
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(permissions, null);
    container.dispose();
    await authEvents.close();
    f.dispose();
  });

  GoRouter router() => container.read(routerProvider);

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router(),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> signIn(WidgetTester tester) async {
    auth.user = user;
    authEvents.add(user);
    await tester.pump();
    await tester.pump();
  }

  /// The entry screen of the route, after its picker shows (the entry's
  /// async work has settled). Nothing starts: no plugin session, no legacy
  /// screen, no permission request.
  Future<CaptureEntryScreen> entry(WidgetTester tester) async {
    final consent = find.byKey(const Key('capture-consent-accept'));
    await pumpUntil(
      tester,
      () =>
          consent.evaluate().isNotEmpty ||
          find.byType(ModePickerSheet).evaluate().isNotEmpty,
    );
    if (consent.evaluate().isNotEmpty) await tester.tap(consent);
    await pumpUntil(
      tester,
      () => find.byType(ModePickerSheet).evaluate().isNotEmpty,
    );
    expect(f.api.started, isEmpty);
    expect(find.byType(CaptureScreen), findsNothing);
    expect(permissionCalls, isEmpty);
    return tester.widget<CaptureEntryScreen>(find.byType(CaptureEntryScreen));
  }

  testWidgets(
    'iOS owner can start a walkthrough from the empty library without opening the camera',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await pumpApp(tester);
        await signIn(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Record a walkthrough'));
        await tester.pumpAndSettle();
        expect(find.text('Record an ARKit walkthrough'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Open camera'),
              )
              .onPressed,
          isNull,
        );
        expect(permissionCalls, isEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('/upload is protected and only opens the local consent screen', (
    tester,
  ) async {
    await pumpApp(tester);
    router().go('/upload');
    await tester.pump();
    expect(find.byKey(const Key('intake-consent-accept')), findsNothing);
    await signIn(tester);
    router().go('/upload');
    await pumpUntil(
      tester,
      () =>
          find.byKey(const Key('intake-consent-accept')).evaluate().isNotEmpty,
    );
    expect(permissionCalls, isEmpty);
    expect(f.api.started, isEmpty);
    expect(find.byKey(const Key('intake-upload')), findsNothing);
  });

  for (final error in [true, false]) {
    testWidgets(
      'leave sole capture route after LiDAR replacement (storage error=$error)',
      (tester) async {
        await pumpApp(tester);
        await signIn(tester);
        if (error) {
          f.store.readErrors['capture_sessions'] = StateError(
            'storage unavailable',
          );
        }
        router().go('/capture');
        final decline = find.byKey(const Key('capture-consent-decline'));
        await pumpUntil(tester, () => decline.evaluate().isNotEmpty);
        expect(router().canPop(), isFalse);
        expect(
          find.textContaining('EXIF'),
          error ? findsNothing : findsOneWidget,
        );
        await tester.tap(decline);
        await pumpUntil(
          tester,
          () => find.byType(AssetListScreen).evaluate().isNotEmpty,
        );
        expect(permissionCalls, isEmpty);
        expect(f.api.started, isEmpty);
      },
    );
  }
  group('/capture query parameters', () {
    testWidgets('propertyId=42 reaches the entry as 42', (tester) async {
      await pumpApp(tester);
      await signIn(tester);
      expect(find.byType(AssetListScreen), findsOneWidget);

      router().go('/capture?propertyId=42');
      await tester.pump();
      final screen = await entry(tester);
      expect(screen.propertyId, 42);
      expect(screen.assetId, isNull);
    });

    testWidgets('propertyId=abc reaches the entry as null', (tester) async {
      await pumpApp(tester);
      await signIn(tester);

      router().go('/capture?propertyId=abc');
      await tester.pump();
      final screen = await entry(tester);
      expect(screen.propertyId, isNull);
    });

    testWidgets('assetId=a1 reaches the entry as a1', (tester) async {
      await pumpApp(tester);
      await signIn(tester);

      router().go('/capture?assetId=a1');
      await tester.pump();
      final screen = await entry(tester);
      expect(screen.assetId, 'a1');
      expect(screen.propertyId, isNull);
    });
  });

  group('a create link through the coordinator and the real router', () {
    final opened = <Uri>[];
    late AppDeepLinks links;

    /// The wiring of `main.dart`: the router first, then the deep links on
    /// the router's auth state.
    void wire() {
      opened.clear();
      links = AppDeepLinks(
        router: router(),
        auth: container.read(authNotifierProvider),
        assetsOf: (ownerId) =>
            container.read(assetRepositoryProvider).watchAssets(ownerId).first,
        openBrowser: (url) async => opened.add(url),
      );
      addTearDown(links.dispose);
    }

    testWidgets('a link that arrives signed out opens /capture with the '
        'property after sign-in; closing capture lands on the home list', (
      tester,
    ) async {
      wire();
      await pumpApp(tester);
      authEvents.add(null);
      await tester.pump();
      await tester.pump();
      expect(find.byType(SignInScreen), findsOneWidget);

      links.handle(Uri.parse('https://api.360ghar.com/tours/create/42'));
      await tester.pump();
      expect(links.coordinator.pending, isNotNull);
      await tester.pump();
      expect(find.byType(CaptureEntryScreen), findsNothing);

      await signIn(tester);
      expect(links.coordinator.pending, isNull);
      final screen = await entry(tester);
      expect(screen.propertyId, 42);

      router().pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CaptureEntryScreen), findsNothing);
      expect(find.byType(SignInScreen), findsNothing);
      expect(find.byType(AssetListScreen), findsOneWidget);
      expect(opened, isEmpty);
    });

    testWidgets('a link that arrives while the session restores (a user, no '
        'auth event yet) opens /capture once auth settles', (tester) async {
      // A restored session: the repository has the user before the router
      // exists, and the router waits for the first auth event.
      auth.user = user;
      wire();
      await pumpApp(tester);

      links.handle(Uri.parse('tours360://create/new'));
      await tester.pump();
      expect(links.coordinator.pending, isNotNull);
      expect(find.byType(CaptureEntryScreen), findsNothing);

      await signIn(tester);
      final screen = await entry(tester);
      expect(screen.propertyId, isNull);
      expect(opened, isEmpty);
    });

    /// Pops the top page; the home list must then show (a stacked second
    /// capture page would still cover it: `find` skips offstage pages).
    Future<void> popToHome(WidgetTester tester) async {
      router().pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CaptureEntryScreen), findsNothing);
      expect(find.byType(AssetListScreen), findsOneWidget);
      expect(captureOnStack(router()), isFalse);
    }

    testWidgets('one tap delivered twice opens one capture page', (
      tester,
    ) async {
      wire();
      await pumpApp(tester);
      await signIn(tester);

      final link = Uri.parse('https://api.360ghar.com/tours/create/42');
      links.handle(link);
      links.handle(Uri.parse(link.toString()));
      final screen = await entry(tester);
      expect(screen.propertyId, 42);
      expect(captureOnStack(router()), isTrue);
      await popToHome(tester);
    });

    testWidgets('a create link while /capture is open keeps the open capture '
        'and its property', (tester) async {
      wire();
      await pumpApp(tester);
      await signIn(tester);

      links.handle(Uri.parse('https://api.360ghar.com/tours/create/42'));
      // No pump: the first push must already count as an open capture.
      links.handle(Uri.parse('tours360://create/7'));
      await entry(tester);
      links.handle(Uri.parse('https://api.360ghar.com/tours/create/9'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final screen = tester.widget<CaptureEntryScreen>(
        find.byType(CaptureEntryScreen),
      );
      expect(screen.propertyId, 42);
      await popToHome(tester);

      // Closed: a new create link opens capture again.
      links.handle(Uri.parse('tours360://create/7'));
      final again = await entry(tester);
      expect(again.propertyId, 7);
      expect(opened, isEmpty);
    });

    testWidgets('a viewer link of a tour this device does not own opens the '
        'rebuilt web URL, not the app link', (tester) async {
      wire();
      await pumpApp(tester);
      await signIn(tester);

      links.handle(Uri.parse('https://api.360ghar.com/tours/view/tour-9'));
      await pumpUntil(tester, () => opened.isNotEmpty);
      expect(opened, [Uri.parse('${Env.viewerBase}/view/tour-9')]);
      expect(find.byType(AssetListScreen), findsOneWidget);
    });
  });
}
