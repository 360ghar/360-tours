import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/presentation/capture_entry_screen.dart';
import 'package:tours360/features/capture/presentation/capture_screen.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';
import 'package:tours360/features/capture/presentation/guided_capture_screen.dart';
import 'package:tours360/features/capture/presentation/widgets/mode_picker_sheet.dart';

import 'fakes.dart';
import 'support/capture_entry_overrides.dart';
import 'support/fake_pano_capture.dart';
import 'support/guided_capture_harness.dart';
import 'support/l10n_app.dart';

/// `/capture` entry (ExecPlan `ws1-m1-1-capture-ux.md`, Validation U1):
/// kill switch, capability, resume offer and the mode rule (no default
/// mode; only a tap saves the mode).

Finder option(CaptureMode m) => find.byKey(Key('mode-option-${m.wire}'));

bool enabled(WidgetTester tester, CaptureMode m) =>
    tester.widget<InkWell>(option(m)).onTap != null;

GuidedCaptureState guided(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(GuidedCaptureScreen)))
        .read(guidedCaptureControllerProvider);

void main() {
  late CaptureEntryFakes f;

  tearDown(() => f.dispose());

  Future<void> pumpEntry(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    String? assetId,
    int? propertyId,
    bool accept = true,
  }) async {
    await tester.pumpWidget(
      localizedApp(
        locale: locale,
        overrides: [
          ...f.overrides,
          // main.dart always provides the auth repository; the guided
          // session records its owner.
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(user: harnessUser),
          ),
        ],
        home: CaptureEntryScreen(assetId: assetId, propertyId: propertyId),
      ),
    );
    await tester.pump();
    if (accept) {
      await tester.tap(find.byKey(const Key('capture-consent-accept')));
      await tester.pump();
    }
  }

  for (final locale in [const Locale('en'), const Locale('hi')]) {
    testWidgets(
      'consent can be declined before capture in ${locale.languageCode}',
      (tester) async {
        f = CaptureEntryFakes(storedMode: CaptureMode.quick);
        await pumpEntry(tester, locale: locale, accept: false);
        expect(find.textContaining('EXIF'), findsOneWidget);
        expect(
          find.textContaining(
            locale.languageCode == 'hi' ? 'क्रेडिट' : 'credits',
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('capture-consent-decline')));
        await tester.pump();
        expect(f.api.started, isEmpty);
        expect(find.byType(GuidedCaptureScreen), findsNothing);
        expect(find.byType(CaptureScreen), findsNothing);
      },
    );
  }

  for (final remove in [true, false]) {
    testWidgets('old capture removal is explicit: remove=$remove', (
      tester,
    ) async {
      f = CaptureEntryFakes();
      final folder = Directory('${f.captures.path}/old')
        ..createSync(recursive: true);
      await f.store.upsert('capture_sessions', {
        'id': 'active_guided',
        'sessionDir': folder.path,
      });
      await pumpEntry(tester, accept: false);
      final choice = find.byKey(
        Key(remove ? 'capture-ownerless-remove' : 'capture-ownerless-keep'),
      );
      await pumpUntil(tester, () => choice.evaluate().isNotEmpty);
      expect(find.textContaining(folder.path), findsNothing);
      await tester.tap(choice);
      await tester.pump();
      await pumpUntil(
        tester,
        () => find
            .byKey(const Key('capture-consent-accept'))
            .evaluate()
            .isNotEmpty,
      );
      expect(folder.existsSync(), !remove);
      expect((await f.store.readAll('capture_sessions')).isEmpty, remove);
      expect(f.api.started, isEmpty);
    });
  }

  /// Pumps until the picker or the guided screen shows.
  Future<void> pumpToStep(WidgetTester tester) => pumpUntil(
    tester,
    () =>
        find.byType(ModePickerSheet).evaluate().isNotEmpty ||
        find.byType(GuidedCaptureScreen).evaluate().isNotEmpty,
  );

  group('Android', () {
    testWidgets('only Quick is shown and nothing is picked automatically', (
      tester,
    ) async {
      f = CaptureEntryFakes(capability: fakeAndroidCapability(90));
      await pumpEntry(tester);
      await pumpToStep(tester);
      expect(option(CaptureMode.precise), findsNothing);
      expect(enabled(tester, CaptureMode.quick), isTrue);
      expect(await f.storedModeWire(), isNull);
      expect(f.api.started, isEmpty);
    });

    testWidgets('a stored Precise is never replaced on its own', (
      tester,
    ) async {
      f = CaptureEntryFakes(
        capability: fakeAndroidCapability(270),
        storedMode: CaptureMode.precise,
      );
      await pumpEntry(tester);
      await pumpToStep(tester);
      expect(find.byType(ModePickerSheet), findsOneWidget);
      expect(option(CaptureMode.precise), findsNothing);
      expect(await f.storedModeWire(), 'precise');
      expect(f.api.started, isEmpty);
    });

    testWidgets(
      'stored Android Quick starts after permission, Change shows Quick only',
      (tester) async {
        f = CaptureEntryFakes(
          capability: fakeAndroidCapability(270),
          storedMode: CaptureMode.quick,
        );
        f.api.intrinsics = smallUltraWideK()..sensorOrientationDeg = 270;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('flutter.baseflow.com/permissions/methods'),
              (call) async => 1,
            );
        await pumpEntry(tester);
        final chip = find.byKey(const Key('guided-mode-chip'));
        await pumpUntil(tester, () => chip.evaluate().isNotEmpty);
        expect(
          f.api.started.single.poseSource,
          PoseSourceMsg.gameRotationVector,
        );
        await tester.tap(chip);
        await pumpUntil(
          tester,
          () => option(CaptureMode.quick).evaluate().isNotEmpty,
        );
        expect(option(CaptureMode.precise), findsNothing);
        expect(f.api.running, isFalse);
        expect(await f.storedModeWire(), 'quick');
      },
    );

    testWidgets('camera denial after choosing Quick never starts the plugin', (
      tester,
    ) async {
      mockPermissionsDenied();
      f = CaptureEntryFakes(capability: fakeAndroidCapability(90));
      await pumpEntry(tester);
      await pumpToStep(tester);
      await tester.tap(option(CaptureMode.quick));
      final decline = find.byKey(const Key('permission-rationale-not-now'));
      await pumpUntil(tester, () => decline.evaluate().isNotEmpty);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(decline);
      await tester.pumpAndSettle();
      expect(guided(tester).error, GuidedError.permissionDenied);
      expect(f.api.started, isEmpty);
    });

    testWidgets(
      'unsupported Quick startup offers standard camera and checks again',
      (tester) async {
        f = CaptureEntryFakes(
          capability: fakeAndroidCapability(90),
          storedMode: CaptureMode.quick,
        );
        f.api.queueError(
          FakePanoCall.start,
          const PanoCaptureException(PanoCaptureException.unsupported),
        );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('flutter.baseflow.com/permissions/methods'),
              (call) async => 1,
            );
        await pumpEntry(tester, assetId: 'parent', propertyId: 42);
        final action = find.text('Use standard camera');
        await pumpUntil(tester, () => action.evaluate().isNotEmpty);
        mockPermissionsDenied();
        await tester.tap(action);
        await pumpUntil(
          tester,
          () => find.byType(CaptureScreen).evaluate().isNotEmpty,
        );
        final standard = tester.widget<CaptureScreen>(
          find.byType(CaptureScreen),
        );
        expect(standard.assetId, 'parent');
        expect(standard.propertyId, 42);
        expect(f.api.started, hasLength(1));
        expect(f.checks, 2);
      },
    );

    testWidgets('no ultra-wide uses legacy capture', (tester) async {
      mockPermissionsDenied();
      f = CaptureEntryFakes(
        capability: fakeAndroidCapability(90)..minZoomRatio = 1,
      );
      await pumpEntry(tester);
      await pumpUntil(
        tester,
        () => find.byType(CaptureScreen).evaluate().isNotEmpty,
      );
      expect(find.byType(ModePickerSheet), findsNothing);
      expect(f.api.started, isEmpty);
    });
  });

  group('mode rule', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            (call) async => 1,
          );
    });
    testWidgets('first run: the picker shows both modes, none chosen, and '
        'nothing starts', (tester) async {
      f = CaptureEntryFakes();
      await pumpEntry(tester);
      await pumpToStep(tester);

      expect(find.byType(ModePickerSheet), findsOneWidget);
      expect(find.text('Choose a capture mode'), findsOneWidget);
      expect(find.text('Precise'), findsOneWidget);
      expect(find.text('Quick'), findsOneWidget);
      expect(
        find.textContaining('Main lens with ARKit tracking'),
        findsOneWidget,
      );
      expect(find.textContaining('Ultra-wide lens'), findsOneWidget);
      expect(enabled(tester, CaptureMode.precise), isTrue);
      expect(enabled(tester, CaptureMode.quick), isTrue);
      expect(
        find.textContaining(RegExp('recommend', caseSensitive: false)),
        findsNothing,
      );
      expect(find.byType(GuidedCaptureScreen), findsNothing);
      expect(await f.storedModeWire(), isNull);
      expect(f.api.started, isEmpty);
    });

    testWidgets('a tap saves the mode and starts that mode', (tester) async {
      f = CaptureEntryFakes();
      await pumpEntry(tester);
      await pumpToStep(tester);

      await tester.tap(option(CaptureMode.quick));
      await pumpUntil(tester, () => f.api.started.isNotEmpty);
      await pumpUntil(tester, () => guided(tester).phase == GuidedPhase.aiming);
      await tester.pump();

      expect(await f.storedModeWire(), 'quick');
      expect(f.api.started.single.lens, LensMsg.ultraWide);
      expect(f.api.started.single.poseSource, PoseSourceMsg.coremotion);
      expect(find.byType(ModePickerSheet), findsNothing);
      // A mode picked now needs no "Change" chip.
      expect(find.byKey(const Key('guided-mode-chip')), findsNothing);
      expect(find.byKey(const Key('guided-preview-placeholder')), findsOne);
    });

    testWidgets('second run: the stored mode starts with a Change chip; '
        'Change ends the session and asks again', (tester) async {
      f = CaptureEntryFakes(storedMode: CaptureMode.precise);
      await pumpEntry(tester);
      await pumpToStep(tester);
      expect(find.byType(ModePickerSheet), findsNothing);
      await pumpUntil(tester, () => guided(tester).phase == GuidedPhase.aiming);
      await tester.pump();
      expect(f.api.started.single.lens, LensMsg.wide);
      final sessionDir = Directory(f.api.config!.outputDir);
      expect(sessionDir.existsSync(), isTrue);

      final chip = find.byKey(const Key('guided-mode-chip'));
      expect(chip, findsOneWidget);
      expect(find.text('Precise · Change'), findsOneWidget);
      await tester.tap(chip);
      await pumpUntil(
        tester,
        () => find.byType(ModePickerSheet).evaluate().isNotEmpty,
      );
      expect(f.api.running, isFalse, reason: 'the session is stopped');
      await pumpUntil(tester, () => !sessionDir.existsSync());
      // The picker asks again with nothing chosen; the store keeps the old
      // value until a tap.
      expect(enabled(tester, CaptureMode.precise), isTrue);
      expect(await f.storedModeWire(), 'precise');

      await tester.tap(option(CaptureMode.quick));
      await pumpUntil(tester, () => f.api.started.length == 2);
      expect(await f.storedModeWire(), 'quick');
      expect(f.api.started.last.lens, LensMsg.ultraWide);
    });

    testWidgets('a stored mode that cannot run shows the picker and is not '
        'replaced', (tester) async {
      f = CaptureEntryFakes(
        storedMode: CaptureMode.precise,
        capability: fakeCapability(arkitHighRes: false),
      );
      await pumpEntry(tester);
      await pumpToStep(tester);

      expect(find.byType(ModePickerSheet), findsOneWidget);
      expect(enabled(tester, CaptureMode.precise), isFalse);
      expect(
        find.text('This iPhone cannot take high-resolution ARKit photos.'),
        findsOneWidget,
      );
      expect(await f.storedModeWire(), 'precise');
      expect(f.api.started, isEmpty);
    });

    for (final hindi in [false, true]) {
      testWidgets('one mode runs and none is stored: the picker shows, the '
          'other is disabled with its reason (${hindi ? 'hi' : 'en'}), '
          'nothing is saved before a tap', (tester) async {
        f = CaptureEntryFakes(
          capability: fakeCapability(osVersion: '15.7', arkitHighRes: false),
        );
        await pumpEntry(tester, locale: Locale(hindi ? 'hi' : 'en'));
        await pumpToStep(tester);

        expect(find.byType(ModePickerSheet), findsOneWidget);
        expect(find.byType(GuidedCaptureScreen), findsNothing);
        expect(enabled(tester, CaptureMode.precise), isFalse);
        expect(enabled(tester, CaptureMode.quick), isTrue);
        expect(
          find.text(
            hindi
                ? 'iOS 16 या उसके बाद का वर्शन चाहिए।'
                : 'Needs iOS 16 or later.',
          ),
          findsOneWidget,
        );
        expect(find.text(hindi ? 'सटीक' : 'Precise'), findsOneWidget);
        expect(find.text(hindi ? 'तेज़' : 'Quick'), findsOneWidget);
        expect(await f.storedModeWire(), isNull);
        expect(f.api.started, isEmpty);

        // A tap on the disabled option does nothing.
        await tester.tap(option(CaptureMode.precise));
        await tester.pump();
        expect(await f.storedModeWire(), isNull);
        expect(find.byType(ModePickerSheet), findsOneWidget);

        mockPermissionsDenied();
        await tester.tap(option(CaptureMode.quick));
        final decline = find.byKey(const Key('permission-rationale-not-now'));
        await pumpUntil(tester, () => decline.evaluate().isNotEmpty);
        // The camera spinner remains animated while permission is pending.
        await tester.pump(const Duration(milliseconds: 350));
        expect(f.api.anchorCalls, isEmpty);
        await tester.tap(decline);
        await tester.pump(const Duration(milliseconds: 350));
        await pumpUntil(tester, () => f.api.started.isNotEmpty);
        expect(f.api.anchorCalls.single.wantLocation, isFalse);
        expect(await f.storedModeWire(), 'quick');
      });
    }
  });

  group('legacy screen', () {
    setUp(mockPermissionsDenied);

    Future<void> expectLegacy(WidgetTester tester) async {
      await pumpEntry(tester, assetId: 'a1', propertyId: 42);
      await tester.pump();
      final legacy = tester.widget<CaptureScreen>(find.byType(CaptureScreen));
      expect(legacy.assetId, 'a1');
      expect(legacy.propertyId, 42);
      expect(find.byType(GuidedCaptureScreen), findsNothing);
      expect(find.byType(ModePickerSheet), findsNothing);
      expect(f.api.started, isEmpty);
    }

    testWidgets('no mode can run', (tester) async {
      f = CaptureEntryFakes(
        capability: fakeCapability(
          arkitHighRes: false,
          ultraWideAvailable: false,
        ),
      );
      await expectLegacy(tester);
    });

    testWidgets('the kill switch is off', (tester) async {
      f = CaptureEntryFakes(guidedEnabled: false);
      await expectLegacy(tester);
      expect(f.api.capabilityCalls, 0);
    });

    testWidgets('the capability is unknown (not iOS or failed)', (
      tester,
    ) async {
      f = CaptureEntryFakes(capabilityKnown: false);
      await expectLegacy(tester);
    });
  });

  group('resume', () {
    testWidgets('a stored session resumes in its own mode, with its room '
        'parent; the mode store does not change', (tester) async {
      late GuidedHarness h;
      late int total;
      await tester.runAsync(() async {
        h = GuidedHarness(mode: CaptureMode.quick);
        await h.start(intoAssetId: 'parent-1');
        await h.holdOn(h.s.currentTarget!);
        await h.wobble();
        await h.holdOn(h.s.currentTarget!);
        expect(h.s.frames, hasLength(2));
        total = h.s.total;
        // A process kill: the controller goes, the files stay.
        h.container.dispose();
        await Future<void>.delayed(Duration.zero);
      });
      addTearDown(() async {
        await tester.runAsync(h.feed.close);
        if (h.root.existsSync()) h.root.deleteSync(recursive: true);
      });
      f = CaptureEntryFakes(storedMode: CaptureMode.precise, harness: h);

      await pumpEntry(tester);
      await pumpUntil(
        tester,
        () => find.byType(AlertDialog).evaluate().isNotEmpty,
      );
      expect(
        find.text(
          'You captured 2 of $total shots. Continue where you left off?',
        ),
        findsOneWidget,
      );
      expect(find.text('Resume previous capture?'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await pumpUntil(
        tester,
        () =>
            find.byType(GuidedCaptureScreen).evaluate().isNotEmpty &&
            guided(tester).phase == GuidedPhase.reanchor,
      );

      final screen = tester.widget<GuidedCaptureScreen>(
        find.byType(GuidedCaptureScreen),
      );
      expect(screen.mode, CaptureMode.quick);
      expect(screen.assetId, 'parent-1');
      expect(screen.resumed, isTrue);
      await tester.pump();
      expect(find.text('Line up again'), findsOneWidget);
      expect(find.byKey(const Key('guided-mode-chip')), findsNothing);
      expect(h.api.started.last.lens, LensMsg.ultraWide);
      expect(await f.storedModeWire(), 'precise');
    });
  });

  testWidgets('the mode picker scrolls with large Hindi text on a short '
      'screen (review F33)', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      localizedApp(
        locale: const Locale('hi'),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ModePickerSheet(
              blocks: const {
                CaptureMode.precise: [
                  ModeBlockReason.needsIos16,
                  ModeBlockReason.arkitUnavailable,
                ],
                CaptureMode.quick: [
                  ModeBlockReason.noUltraWideCamera,
                  ModeBlockReason.noMotionSensors,
                ],
              },
              onPick: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const Key('mode-option-quick')),
      100,
    );
    expect(find.byKey(const Key('mode-option-quick')), findsOneWidget);
  });
}
