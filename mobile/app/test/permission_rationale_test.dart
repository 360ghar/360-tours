import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tours360/core/permissions/permission_rationale.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/capture/presentation/capture_entry_screen.dart';
import 'package:tours360/features/capture/presentation/capture_screen.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'fakes.dart';
import 'support/capture_entry_overrides.dart';
import 'support/guided_capture_harness.dart';
import 'support/l10n_app.dart';

/// Answers [status] and [request] from fields; records each request.
class _FakeGate implements PermissionGate {
  /// Starts as "never asked" (Android reports `denied`); a request grants.
  PermissionStatus current = PermissionStatus.denied;
  PermissionStatus answer = PermissionStatus.granted;
  final requests = <Permission>[];

  @override
  Future<PermissionStatus> status(Permission permission) async => current;

  @override
  Future<PermissionStatus> request(Permission permission) async {
    requests.add(permission);
    return answer;
  }
}

/// The camera rationale before the system prompt (ExecPlan
/// `ws7-store-readiness.md`, W2). Widget tests run as Android unless a
/// case sets `debugDefaultTargetPlatformOverride`.
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final hi = lookupAppLocalizations(const Locale('hi'));

  late _FakeGate gate;
  bool? result;

  setUp(() {
    gate = _FakeGate();
    result = null;
  });

  /// A button that runs [requestCameraWithRationale] and stores the result.
  Future<void> pumpAsk(
    WidgetTester tester, {
    Locale? locale,
    bool location = false,
  }) async {
    await tester.pumpWidget(
      localizedApp(
        locale: locale ?? const Locale('en'),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = location
                  ? await requestLocationWithRationale(context, gate)
                  : await requestCameraWithRationale(context, gate),
              child: const Text('ask'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await tester.pumpAndSettle();
  }

  for (final proceed in [true, false]) {
    testWidgets('optional foreground location permission, proceed $proceed', (
      tester,
    ) async {
      await pumpAsk(tester, location: true);
      expect(find.text(en.permissionLocationTitle), findsOneWidget);
      expect(find.text(en.permissionRationaleTitle), findsNothing);
      expect(find.text(en.permissionLocationRationale), findsOneWidget);
      expect(gate.requests, isEmpty);
      final action = proceed ? 'continue' : 'not-now';
      await tester.tap(find.byKey(Key('permission-rationale-$action')));
      await tester.pumpAndSettle();
      expect(gate.requests, [if (proceed) Permission.locationWhenInUse]);
      expect(result, proceed);
    });
  }

  testWidgets('Android, not granted: the rationale, then Continue asks', (
    tester,
  ) async {
    await pumpAsk(tester);

    expect(find.byType(PermissionRationaleDialog), findsOneWidget);
    expect(find.text(en.permissionRationaleTitle), findsOneWidget);
    expect(find.text(en.permissionCameraRationale), findsOneWidget);
    expect(gate.requests, isEmpty);

    await tester.tap(find.byKey(const Key('permission-rationale-continue')));
    await tester.pumpAndSettle();

    expect(gate.requests, [Permission.camera]);
    expect(result, isTrue);
  });

  testWidgets('Android: Not now gives false with no system prompt', (
    tester,
  ) async {
    await pumpAsk(tester);
    await tester.tap(find.byKey(const Key('permission-rationale-not-now')));
    await tester.pumpAndSettle();

    expect(gate.requests, isEmpty);
    expect(result, isFalse);
  });

  testWidgets('Android: a refused system prompt gives false', (tester) async {
    gate.answer = PermissionStatus.permanentlyDenied;
    await pumpAsk(tester);
    await tester.tap(find.byKey(const Key('permission-rationale-continue')));
    await tester.pumpAndSettle();

    expect(gate.requests, [Permission.camera]);
    expect(result, isFalse);
  });

  testWidgets('Android, granted: no dialog and no prompt', (tester) async {
    gate.current = PermissionStatus.granted;
    await pumpAsk(tester);

    expect(find.byType(PermissionRationaleDialog), findsNothing);
    expect(gate.requests, isEmpty);
    expect(result, isTrue);
  });

  testWidgets('Android, restricted: no dialog and false', (tester) async {
    gate.current = PermissionStatus.restricted;
    await pumpAsk(tester);

    expect(find.byType(PermissionRationaleDialog), findsNothing);
    expect(gate.requests, isEmpty);
    expect(result, isFalse);
  });

  testWidgets('iOS asks at once: the system prompt has the Info.plist text', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await pumpAsk(tester);

      expect(find.byType(PermissionRationaleDialog), findsNothing);
      expect(gate.requests, [Permission.camera]);
      expect(result, isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Hindi rationale', (tester) async {
    await pumpAsk(tester, locale: const Locale('hi'));

    expect(find.text(hi.permissionRationaleTitle), findsOneWidget);
    expect(find.text(hi.permissionCameraRationale), findsOneWidget);
    expect(find.text(hi.permissionRationaleContinue), findsOneWidget);
    expect(find.text(hi.permissionRationaleNotNow), findsOneWidget);
  });

  testWidgets('the legacy capture screen shows the rationale, and Not now '
      'shows its permission message', (tester) async {
    // Kill switch off: /capture opens the legacy CaptureScreen.
    final f = CaptureEntryFakes(guidedEnabled: false);
    addTearDown(f.dispose);
    await tester.pumpWidget(
      localizedApp(
        locale: const Locale('en'),
        overrides: [
          ...f.overrides,
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(user: harnessUser),
          ),
          permissionGateProvider.overrideWithValue(gate),
        ],
        home: const CaptureEntryScreen(),
      ),
    );
    // The legacy screen's spinner never settles: pump frames instead.
    Future<void> frames() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await frames();
    await tester.tap(find.byKey(const Key('capture-consent-accept')));
    await frames();

    expect(find.byType(CaptureScreen), findsOneWidget);
    expect(find.text(en.permissionCameraRationale), findsOneWidget);

    await tester.tap(find.byKey(const Key('permission-rationale-not-now')));
    await frames();

    expect(gate.requests, isEmpty);
    expect(find.text(en.captureCameraPermissionRequired), findsOneWidget);
  });
}
