import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tours360/core/api/api_exception.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/router.dart';
import 'package:tours360/features/settings/data/local_account_purge.dart';
import 'package:tours360/features/settings/presentation/account_deletion_screen.dart';
import 'package:tours360/features/settings/presentation/settings_screen.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'fakes.dart';
import 'support/l10n_app.dart';

/// Records the owner of each purge; touches no file.
class _RecordingPurge extends LocalAccountPurge {
  _RecordingPurge() : super(InMemoryStore(), capturesRoot: Directory(''));

  final owners = <String>[];

  @override
  Future<void> purge(String ownerId) async => owners.add(ownerId);
}

/// The account deletion screen and its Settings entry (ExecPlan
/// `ws7-store-readiness.md`, W2). The purge itself is tested with real
/// files in `account_deletion_test.dart`.
void main() {
  const user = AppUser(id: 'u1', email: 'a@example.com');

  late FakeBackendApi api;
  late FakeAuthRepository auth;
  late _RecordingPurge purge;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = FakeBackendApi();
    auth = FakeAuthRepository(user: user);
    purge = _RecordingPurge();
  });

  List<Override> overrides() => [
    authRepositoryProvider.overrideWithValue(auth),
    backendApiProvider.overrideWithValue(api),
    localAccountPurgeProvider.overrideWithValue(purge),
  ];

  Future<void> pumpScreen(WidgetTester tester, {Locale? locale}) async {
    await tester.pumpWidget(
      localizedApp(
        home: const AccountDeletionScreen(),
        locale: locale ?? const Locale('en'),
        overrides: overrides(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapDelete(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('account-delete-button')));
    await tester.tap(find.byKey(const Key('account-delete-button')));
    await tester.pumpAndSettle();
  }

  testWidgets('explains what is deleted and promises nothing about '
      'published tours', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Delete account'), findsOneWidget);
    for (final text in [
      'Your 360ghar account is deleted. All 360ghar apps use this account.',
      'You cannot sign in with this account again.',
      'Your personal details are removed.',
      'The captures stored on this phone are deleted, also the ones that '
          'are not uploaded.',
      'You cannot undo this.',
      'Delete my account',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(
      find.textContaining(RegExp('publish', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('the delete label meets WCAG AA contrast (review F47)', (
    tester,
  ) async {
    await pumpScreen(tester);
    final label = tester.widget<Text>(find.text('Delete my account'));
    final fg = DefaultTextStyle.of(
      tester.element(find.text('Delete my account')),
    ).style.merge(label.style).color!;
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('account-delete-button')),
    );
    final bg = button.style!.backgroundColor!.resolve(<WidgetState>{})!;
    double lum(Color c) => c.computeLuminance();
    final hi = math.max(lum(fg), lum(bg)), lo = math.min(lum(fg), lum(bg));
    expect((hi + 0.05) / (lo + 0.05), greaterThanOrEqualTo(4.5));
  });

  testWidgets('Cancel in the confirm dialog calls nothing', (tester) async {
    await pumpScreen(tester);
    await tapDelete(tester);
    expect(find.text('Delete your account?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('account-delete-cancel')));
    await tester.pumpAndSettle();

    expect(find.text('Delete your account?'), findsNothing);
    expect(api.calls, isEmpty);
    expect(purge.owners, isEmpty);
    expect(auth.signOutCalls, 0);
  });

  testWidgets('confirm: DELETE, purge of the user, done, sign-out', (
    tester,
  ) async {
    api.deleteAccountGate = Completer<void>();
    await pumpScreen(tester);
    await tapDelete(tester);
    await tester.tap(find.byKey(const Key('account-delete-confirm')));
    await tester.pump();

    // The DELETE is pending: progress, and Back is blocked.
    expect(find.text('Deleting your account…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    api.deleteAccountGate!.complete();
    await tester.pumpAndSettle();

    expect(api.calls, ['deleteMyAccount']);
    expect(purge.owners, ['u1']);
    expect(auth.signOutCalls, 1);
    expect(find.text('Your account is deleted.'), findsOneWidget);
  });

  testWidgets('503: the error, the note that nothing changed, and a retry '
      'without a second confirm', (tester) async {
    api.deleteAccountError = const ApiException(
      statusCode: 503,
      message: 'Account deletion is unavailable.',
      retryAfter: Duration(seconds: 30),
    );
    await pumpScreen(tester);
    await tapDelete(tester);
    await tester.tap(find.byKey(const Key('account-delete-confirm')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Account deletion is not available now. Try again in a '
        'moment.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Your account and the data on this phone did not change.'),
      findsOneWidget,
    );
    expect(find.text('Account deletion is unavailable.'), findsNothing);
    expect(purge.owners, isEmpty);
    expect(auth.signOutCalls, 0);

    api.deleteAccountError = null;
    await tapDelete(tester); // now "Try again"
    expect(find.text('Delete your account?'), findsNothing);

    expect(api.calls, ['deleteMyAccount', 'deleteMyAccount']);
    expect(purge.owners, ['u1']);
    expect(find.text('Your account is deleted.'), findsOneWidget);
  });

  test('error text: 503, no connection, anything else', () {
    final l = lookupAppLocalizations(const Locale('en'));
    expect(
      accountDeletionErrorText(
        l,
        const ApiException(statusCode: 503, message: 'x'),
      ),
      l.accountDeleteErrorUnavailable,
    );
    expect(
      accountDeletionErrorText(
        l,
        const ApiException(message: 'x', isNetwork: true),
      ),
      l.accountDeleteErrorOffline,
    );
    expect(
      accountDeletionErrorText(
        l,
        const ApiException(statusCode: 500, message: 'x'),
      ),
      l.accountDeleteErrorFailed,
    );
  });

  testWidgets('Hindi', (tester) async {
    await pumpScreen(tester, locale: const Locale('hi'));

    expect(find.text('खाता हटाएँ'), findsOneWidget);
    expect(find.text('मेरा खाता हटाएँ'), findsOneWidget);
    await tapDelete(tester);
    expect(find.text('अपना खाता हटाएँ?'), findsOneWidget);
  });

  group('Settings', () {
    Future<void> pumpSettings(WidgetTester tester, Locale locale) async {
      await tester.pumpWidget(
        localizedApp(
          home: const SettingsScreen(),
          locale: locale,
          overrides: overrides(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows Delete account when signed in, in English and Hindi', (
      tester,
    ) async {
      await pumpSettings(tester, const Locale('en'));
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-delete-account')),
        100,
      );
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);

      await pumpSettings(tester, const Locale('hi'));
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings-delete-account')),
        100,
      );
      expect(find.text('खाता'), findsOneWidget);
      expect(find.text('खाता हटाएँ'), findsOneWidget);
    });

    testWidgets('no entry when nobody is signed in', (tester) async {
      auth.user = null;
      await pumpSettings(tester, const Locale('en'));

      expect(find.byKey(const Key('settings-delete-account')), findsNothing);
    });
  });

  testWidgets('the Settings entry opens /settings/delete-account in the '
      'app router', (tester) async {
    final events = StreamController<AppUser?>.broadcast();
    addTearDown(events.close);
    auth = FakeAuthRepository(user: user, events: events.stream);
    final container = ProviderContainer(
      overrides: [
        ...overrides(),
        assetRepositoryProvider.overrideWithValue(FakeAssetRepository()),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    events.add(user);
    await tester.pump();
    await tester.pump();

    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-delete-account')),
      100,
    );
    await tester.tap(find.byKey(const Key('settings-delete-account')));
    await tester.pumpAndSettle();

    expect(find.byType(AccountDeletionScreen), findsOneWidget);
    expect(
      GoRouterState.of(
        tester.element(find.byType(AccountDeletionScreen)),
      ).matchedLocation,
      '/settings/delete-account',
    );
  });
}
