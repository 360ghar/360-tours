import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/capture/data/capture_mode_store.dart';
import 'package:tours360/features/capture/data/capture_providers.dart';
import 'package:tours360/features/capture/data/capture_session_store.dart';
import 'package:tours360/features/capture/data/pano_capture_provider.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/presentation/widgets/guided_preview.dart';

import '../fakes.dart';
import 'fake_pano_capture.dart';
import 'guided_capture_harness.dart';

/// Shared overrides of the `/capture` entry (ExecPlan
/// `ws1-m1-1-capture-ux.md`, U1): the kill switch, a fake capability and
/// plugin, an empty mode store (mock preferences), an [InMemoryStore]
/// session store, a temp captures root and a placeholder preview. The ws7
/// router test reuses them.
///
/// Real file I/O (the session folder, the fake frames) does not finish in
/// the fake-async zone of `testWidgets`: use [pumpUntil].
class CaptureEntryFakes {
  /// [capability] null: the capability is unknown (not iOS, or the check
  /// failed). [storedMode]: the last mode the user tapped. [harness]: reuse
  /// its store, captures root, plugin and pose feed (for example a session
  /// that a "killed" harness left behind).
  CaptureEntryFakes({
    this.guidedEnabled = true,
    CapabilityMsg? capability,
    bool capabilityKnown = true,
    CaptureMode? storedMode,
    GuidedHarness? harness,
  }) : capability = capabilityKnown
           ? (capability ?? harness?.api.capability ?? fakeCapability())
           : null,
       api =
           harness?.api ??
           FakePanoHostApi(intrinsics: smallMainK(), capability: capability),
       feed = harness?.feed ?? FakePoseFeed(),
       store = harness?.store ?? InMemoryStore(),
       _ownsRoot = harness == null {
    SharedPreferences.setMockInitialValues({
      if (storedMode != null) kCaptureModeLastKey: storedMode.wire,
    });
    root = harness?.root ?? Directory.systemTemp.createTempSync('entry');
    captures = harness?.captures ?? Directory('${root.path}/captures');
  }

  int checks = 0;
  final bool guidedEnabled;
  final CapabilityMsg? capability;
  final FakePanoHostApi api;
  final FakePoseFeed feed;
  final InMemoryStore store;
  final stitch = FakeStitchRunner();
  final bool _ownsRoot;
  late final Directory root;
  late final Directory captures;

  /// The provider overrides of the entry and the guided screen.
  List<Override> get overrides => [
    guidedCaptureEnabledProvider.overrideWithValue(guidedEnabled),
    captureCapabilityProvider.overrideWith((ref) async {
      checks++;
      return capability;
    }),
    panoCaptureProvider.overrideWithValue(fakePanoCapture(api, feed)),
    localStoreProvider.overrideWithValue(store),
    captureSessionStoreProvider.overrideWithValue(CaptureSessionStore(store)),
    capturesRootProvider.overrideWithValue(captures),
    frameQualityEvaluatorProvider.overrideWithValue(
      (path) async => goodQuality,
    ),
    previewStitchRunnerProvider.overrideWithValue(stitch.call),
    guidedPreviewBuilderProvider.overrideWithValue(
      (_) => const ColoredBox(
        key: Key('guided-preview-placeholder'),
        color: Colors.black,
      ),
    ),
  ];

  /// The mode the store holds now (`capture_mode_last`), or null.
  Future<String?> storedModeWire() async =>
      (await SharedPreferences.getInstance()).getString(kCaptureModeLastKey);

  void dispose() {
    if (_ownsRoot && root.existsSync()) root.deleteSync(recursive: true);
  }
}

/// `permission_handler` answers every request with "denied", so the legacy
/// `CaptureScreen` shows its permission message and opens no camera.
void mockPermissionsDenied() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (call) async => switch (call.method) {
          'requestPermissions' => <int, int>{},
          _ => 0,
        },
      );
}

/// Pumps until [done] is true, letting real I/O finish between frames.
/// Throws after [timeout] of real time.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) {
      throw StateError('pumpUntil: condition not met in $timeout');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
}
