import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/pivot_monitor.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/presentation/guided_capture_controller.dart';
import 'package:tours360/features/capture/presentation/guided_capture_screen.dart';
import 'package:tours360/features/capture/presentation/widgets/capture_review_sheet.dart';
import 'package:tours360/features/capture/presentation/widgets/coverage_sphere.dart';
import 'package:tours360/features/capture/presentation/widgets/guided_results_sheet.dart';
import 'package:tours360/features/capture/presentation/widgets/pivot_ring.dart';
import 'package:tours360/features/capture/presentation/widgets/world_target_overlay.dart';
import 'package:tours360/l10n/app_localizations.dart';

import 'support/capture_entry_overrides.dart';
import 'support/fake_pano_capture.dart';
import 'support/guided_capture_harness.dart';

/// Guided capture screen with the fake plugin and generated poses (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Validation U1). The controller runs in the
/// harness container; real file I/O runs in `tester.runAsync`.

Finder dot(int target) => find.byKey(ValueKey('guided-dot-$target'));

String statusText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('guided-status'))).data ?? '';

void main() {
  late GuidedHarness h;

  test('pivot arrows follow both Android preview rotations', () {
    Offset arrow(int rotation) => PivotRing(
      state: PivotState.warn,
      backDirection: const [0, 1, 0],
      cameraPose: Quat.identity,
      sensorOrientationDeg: rotation,
    ).arrow!;
    expect(arrow(90), const Offset(1, 0));
    expect(arrow(270), const Offset(-1, 0));
  });

  /// Runs harness work with real I/O, then pumps a frame.
  Future<void> act(WidgetTester tester, Future<void> Function() work) async {
    await tester.runAsync(work);
    await tester.pump();
  }

  Future<void> startHarness(
    WidgetTester tester, {
    CaptureMode mode = CaptureMode.precise,
    bool start = true,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      h = GuidedHarness(mode: mode);
      await h.c.resumeCheck;
      if (start) await h.start();
    });
    addTearDown(() => tester.runAsync(h.dispose));
  }

  /// The screen over the harness container. With [router], `/` is a home
  /// page that the save navigates to.
  Future<void> pumpScreen(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool router = false,
  }) async {
    final screen = GuidedCaptureScreen(mode: h.mode);
    Widget app;
    if (router) {
      app = MaterialApp.router(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          initialLocation: '/capture',
          routes: [
            GoRoute(path: '/', builder: (_, _) => const Text('home')),
            GoRoute(path: '/capture', builder: (_, _) => screen),
          ],
        ),
      );
    } else {
      app = MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      );
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: app),
    );
    await tester.pump();
  }

  /// Four frames on the first four targets.
  Future<void> shootFour() async {
    for (var i = 0; i < 4; i++) {
      if (i > 0) await h.wobble();
      await h.holdOn(h.s.currentTarget!);
    }
    expect(h.s.frames, hasLength(4));
  }

  testWidgets(
    'terminal camera failure offers Retry and resumes with re-anchor',
    (tester) async {
      await startHarness(tester);
      await pumpScreen(tester);
      await act(tester, () => h.holdOn(h.s.currentTarget!));
      h.feed.addError(
        PlatformException(code: PanoCaptureException.captureFailed),
      );
      await pumpUntil(
        tester,
        () => h.s.phase == GuidedPhase.suspended && !h.api.running,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(h.s.frames, hasLength(1));
      await tester.tap(find.text('Retry'));
      await pumpUntil(tester, () => h.s.phase == GuidedPhase.reanchor);
      expect(find.text('Line up again'), findsOneWidget);
      expect(h.api.started, hasLength(2));
    },
  );

  testWidgets('dots stay on the room: they move against the turn; an edge '
      'arrow points to a target off screen', (tester) async {
    await startHarness(tester);
    await pumpScreen(tester);
    expect(find.byKey(const Key('guided-counter')), findsOneWidget);
    expect(find.text('0 / ${h.s.total}'), findsOneWidget);

    await act(tester, () => h.feedPose(h.poseAt(0, 0)));
    final centre = tester.getCenter(find.byType(WorldTargetOverlay));
    final onTarget = tester.getCenter(dot(0));
    expect((onTarget - centre).distance, lessThan(1));
    expect(find.byKey(const Key('guided-hold-ring')), findsOneWidget);

    // Turn right 5°: the dot moves left; no hold ring off the limit.
    await act(tester, () => h.feedPose(h.poseAt(5, 0)));
    final right = tester.getCenter(dot(0));
    expect(right.dx, lessThan(onTarget.dx - 20));
    expect((right.dy - onTarget.dy).abs(), lessThan(1));
    expect(find.byKey(const Key('guided-hold-ring')), findsNothing);
    expect(statusText(tester), 'Turn to the dot');

    // Tilt up 5°: the dot moves down.
    await act(tester, () => h.feedPose(h.poseAt(0, 5)));
    expect(tester.getCenter(dot(0)).dy, greaterThan(onTarget.dy + 20));

    // Turn away 120°: the current dot leaves the screen, the arrow shows.
    await act(tester, () => h.feedPose(h.poseAt(120, 0)));
    expect(dot(0), findsNothing);
    expect(find.byKey(const Key('guided-edge-arrow')), findsOneWidget);
    expect(h.api.captureCalls, isEmpty, reason: 'no hold, no shot');

    // Review F23: a target above sits at the top edge of the tall view
    // (844 points high), not on a circle of the view width.
    await act(tester, () => h.feedPose(h.poseAt(0, -80)));
    final arrow = tester.getCenter(find.byKey(const Key('guided-edge-arrow')));
    expect(arrow.dy, lessThan(60));
    expect(arrow.dx, closeTo(195, 1));
  });

  testWidgets('a shot fills the coverage sphere and the counter', (
    tester,
  ) async {
    await startHarness(tester);
    await pumpScreen(tester);
    await act(tester, () => h.feedPose(h.poseAt(0, 0)));
    final sphere = find.byType(CoverageSphere);
    final grid = tester.widget<CoverageSphere>(sphere).grid;
    expect(
      coverageSpherePoints(grid, yawDeg: 0, pitchDeg: 0, radius: 40),
      isEmpty,
    );
    await act(tester, () async => h.holdOn(h.s.currentTarget!));
    expect(find.text('1 / ${h.s.total}'), findsOneWidget);
    expect(dot(0), findsNothing, reason: 'a captured target has no dot');
    final after = tester.widget<CoverageSphere>(sphere);
    expect(after.coverageVersion, greaterThan(0));
    expect(
      coverageSpherePoints(after.grid, yawDeg: 0, pitchDeg: 0, radius: 40),
      isNotEmpty,
    );
    expect(find.text('Exposure locked'), findsOneWidget);
  });

  testWidgets('a pivot block shows the move-back prompt and a red ring with '
      'an arrow', (tester) async {
    await startHarness(tester);
    await pumpScreen(tester);
    await act(tester, () async {
      await h.dwell(0, 20, count: 12);
      await h.holdOn(h.s.currentTarget!);
      final target = h.s.currentTarget!;
      await h.dwell(
        target.yawDeg + 30,
        target.pitchDeg,
        count: 50,
        position: const [0.05, 0, 0],
      );
    });
    expect(h.s.pivotState, PivotState.block);
    expect(statusText(tester), 'Move the phone back to the capture point');
    final ring = tester.widget<PivotRing>(find.byType(PivotRing));
    expect(ring.state, PivotState.block);
    expect(ring.arrow, isNotNull);
  });

  testWidgets('Quick mode has no pivot ring', (tester) async {
    await startHarness(tester, mode: CaptureMode.quick);
    await pumpScreen(tester);
    await act(tester, () => h.feedPose(h.poseAt(0, 0)));
    expect(find.byType(PivotRing), findsNothing);
    expect(dot(0), findsOneWidget);
  });

  testWidgets('the step-back card waits before the floor photo', (
    tester,
  ) async {
    await startHarness(tester);
    await pumpScreen(tester);
    await act(tester, () async {
      await shootFour();
      while (!h.s.currentTarget!.isNadir) {
        h.c.skipTarget();
      }
      await h.feedPose(h.poseAt(0, -90));
    });
    expect(find.text('Floor photo'), findsOneWidget);
    expect(statusText(tester), 'Step back for the floor photo');
    expect(find.byKey(const Key('guided-finish')), findsOneWidget);

    await tester.tap(find.text('Ready'));
    await tester.pump();
    expect(h.s.stepBackPending, isFalse);
    expect(find.text('Floor photo'), findsNothing);
  });

  testWidgets('results: re-shoot the photo the residual flags (advice), '
      'then continue to the review sheet and save', (tester) async {
    await startHarness(tester);
    // The fake flags target 1 for the residual only: advice, not weak.
    h.stitch.weakTargets = [1];
    await pumpScreen(tester, router: true);
    await act(tester, h.shootAll);
    expect(h.s.phase, GuidedPhase.results);
    expect(find.byType(GuidedResultsSheet), findsOneWidget);
    expect(find.text('97% of the room is covered'), findsOneWidget);
    expect(find.textContaining('weak photo'), findsNothing);
    expect(find.byKey(const Key('guided-results-advice')), findsOneWidget);
    expect(find.text('Re-shoot 1 photo'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Use anyway'), findsNothing);

    await tester.tap(find.byKey(const Key('guided-results-reshoot')));
    await tester.pump();
    expect(h.s.phase, GuidedPhase.aiming);
    expect(h.s.targetIndex, 1);
    expect(h.api.started, hasLength(1), reason: 'same plugin session');

    h.stitch.weakTargets = const [];
    await act(tester, () async {
      await h.wobble();
      await h.holdOn(h.s.currentTarget!);
      await h.settle();
    });
    expect(h.s.phase, GuidedPhase.results);
    expect(find.text('No weak photos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guided-results-accept')));
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.naming);

    final sheet = tester.widget<CaptureReviewSheet>(
      find.byType(CaptureReviewSheet),
    );
    expect(sheet.framePaths, [for (final f in h.s.frames) f.previewPath]);
    expect(sheet.framePaths.every((p) => p.contains('/preview/')), isTrue);
    await tester.enterText(find.byType(TextField), 'Hall');
    await tester.tap(find.byKey(const Key('capture-review-save')));
    await pumpUntil(tester, () => find.text('home').evaluate().isNotEmpty);
    expect(h.enqueued.single.name, 'Hall');
    expect(h.enqueued.single.captureLogDir, isNotNull);
    expect(h.enqueued.single.ownerId, harnessUser.id);
  });

  testWidgets('re-shoot: the current target keeps its dot and edge arrow, '
      'though it has a frame (review R1)', (tester) async {
    await startHarness(tester);
    h.stitch.weakTargets = [1];
    await pumpScreen(tester, router: true);
    await act(tester, h.shootAll);
    await tester.tap(find.byKey(const Key('guided-results-reshoot')));
    await tester.pump();
    expect(h.s.targetIndex, 1);
    expect(h.s.capturedTargets, contains(1));

    final t = h.s.plan!.targets[1];
    await act(tester, () => h.feedPose(h.poseAt(t.yawDeg, t.pitchDeg)));
    expect(dot(1), findsOneWidget);
    expect(dot(0), findsNothing, reason: 'a captured target has no dot');
    // Turned away: the arrow points to the re-shoot target.
    await act(tester, () => h.feedPose(h.poseAt(t.yawDeg + 180, 0)));
    expect(find.byKey(const Key('guided-edge-arrow')), findsOneWidget);
  });

  testWidgets('the screen forwards app lifecycle changes: a pause '
      'suspends, a resume re-anchors', (tester) async {
    await startHarness(tester);
    await pumpScreen(tester);
    await act(tester, () => h.holdOn(h.s.currentTarget!));
    expect(h.s.frames, hasLength(1));

    // The lifecycle steps start in the fake-async zone: pump them, never
    // await them inside runAsync.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.suspended);
    await pumpUntil(tester, () => !h.api.running);
    expect(h.s.phase, GuidedPhase.suspended);
    expect(h.api.running, isFalse);
    // A paused app draws no frames, so no text check here.

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.reanchor);
    expect(h.s.phase, GuidedPhase.reanchor);
    expect(h.api.started, hasLength(2));
    expect(find.text('Line up again'), findsOneWidget);

    // Still on the stored spot: Continue aligns and shooting goes on.
    await act(tester, () => h.dwell(0, 0, count: 12));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(h.s.phase, GuidedPhase.aiming);
    expect(find.text('Line up again'), findsNothing);
  });

  testWidgets('a refused permission shows Open Settings', (tester) async {
    await startHarness(tester, start: false);
    h.api.queueError(
      FakePanoCall.start,
      PlatformException(code: PanoCaptureException.permissionDenied),
    );
    // The screen starts the session itself.
    await pumpScreen(tester);
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.error);
    expect(
      find.text('Camera and motion access are needed. Allow them in Settings.'),
      findsOneWidget,
    );
    expect(find.text('Open Settings'), findsOneWidget);
    expect(h.api.started.single.lens, LensMsg.wide);

    // Back from Settings with access granted: Retry starts again
    // (review F2).
    await tester.tap(find.text('Retry'));
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.aiming);
    expect(h.api.started, hasLength(2));
  });

  testWidgets('a permission refused at the first shot: Retry starts again '
      '(review N5)', (tester) async {
    await startHarness(tester);
    await pumpScreen(tester);
    h.api.queueError(
      FakePanoCall.lock,
      PlatformException(code: PanoCaptureException.permissionDenied),
    );
    await act(tester, () async {
      await h.holdOn(h.s.currentTarget!);
    });
    expect(h.s.phase, GuidedPhase.error);
    expect(h.s.error, GuidedError.permissionDenied);
    expect(h.s.frames, isEmpty);

    await tester.tap(find.text('Retry'));
    await pumpUntil(tester, () => h.s.phase == GuidedPhase.aiming);
    expect(h.s.phase, GuidedPhase.aiming);
    expect(h.s.error, isNull);
    expect(h.api.started, hasLength(2));
  });

  testWidgets('Hindi: the prompts and controls are in Hindi', (tester) async {
    await startHarness(tester);
    await pumpScreen(tester, locale: const Locale('hi'));
    await act(tester, () => h.feedPose(h.poseAt(0, 0)));
    await act(tester, () => h.feedPose(h.poseAt(10, 0)));
    expect(statusText(tester), 'बिंदु की ओर घूमें');
    expect(find.text('छोड़ें'), findsOneWidget);
    await act(tester, () async {
      await h.holdOn(h.s.currentTarget!);
    });
    expect(find.text('एक्सपोज़र लॉक हो गया'), findsOneWidget);
  });

  testWidgets('the screen holds portrait, also across a new generation, and '
      'lets the app rotate again at exit (review R3)', (tester) async {
    final orientations = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        orientations.add(call.arguments);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await startHarness(tester, start: false);
    Future<void> show(Widget body) => tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: body,
        ),
      ),
    );
    GuidedCaptureScreen screen(int generation) => GuidedCaptureScreen(
      key: ValueKey(generation),
      mode: h.mode,
      resumed: true,
    );

    await show(screen(1));
    expect(orientations, [
      ['DeviceOrientation.portraitUp'],
    ]);
    // The entry's "Change" builds a new screen before the old one goes.
    await show(screen(2));
    expect(orientations, hasLength(1), reason: 'the lock stays');
    await show(const SizedBox());
    expect(orientations.last, isEmpty, reason: 'no preference: Info.plist');
    expect(orientations, hasLength(2));
  });

  test('the generated Hindi text of the new keys is Hindi', () {
    final hi = lookupAppLocalizations(const Locale('hi'));
    expect(hi.guidedResultsReshoot(2), '2 फ़ोटो फिर से लें');
    expect(hi.modePrecise, 'सटीक');
    expect(File('lib/l10n/app_hi.arb').readAsStringSync(), contains('तेज़'));
  });
}
