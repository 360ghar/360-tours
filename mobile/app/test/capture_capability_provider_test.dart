import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/data/pano_capture_provider.dart';

import 'support/fake_pano_capture.dart';

/// `captureCapabilityProvider`: the only platform check of the guided
/// capture entry (ExecPlan ws1-m1-1, Decision Log "test seams").

ProviderContainer _container(FakePanoHostApi api) {
  final container = ProviderContainer(
    overrides: [
      panoCaptureProvider.overrideWithValue(
        fakePanoCapture(api, FakePoseFeed()),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

List<String> _captureDebugPrint() {
  final logs = <String>[];
  final saved = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) => logs.add(message ?? '');
  addTearDown(() => debugPrint = saved);
  return logs;
}

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('not iOS: null, and the plugin is never called', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final api = FakePanoHostApi();
    final container = _container(api);

    expect(await container.read(captureCapabilityProvider.future), isNull);
    expect(api.capabilityCalls, 0);
  });

  test('iOS: the plugin message; the reason goes to debugPrint', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final logs = _captureDebugPrint();
    final api = FakePanoHostApi(
      capability: fakeCapability(
        ultraWideAvailable: false,
        reason: 'no rear ultra-wide camera',
      ),
    );
    final container = _container(api);

    final capability = await container.read(captureCapabilityProvider.future);
    expect(capability, same(api.capability));
    expect(capability!.ultraWideAvailable, isFalse);
    expect(api.capabilityCalls, 1);
    expect(logs, ['pano_capture: no rear ultra-wide camera']);
  });

  test('iOS: a platform error gives null, not an error', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final logs = _captureDebugPrint();
    final api = FakePanoHostApi()
      ..queueError(
        FakePanoCall.capability,
        PlatformException(code: PanoCaptureException.unsupported),
      );
    final container = _container(api);

    expect(await container.read(captureCapabilityProvider.future), isNull);
    expect(container.read(captureCapabilityProvider).hasError, isFalse);
    expect(api.capabilityCalls, 1);
    expect(logs.single, contains('capability check failed'));
  });

  test('iOS: any other error also gives null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    _captureDebugPrint();
    final api = FakePanoHostApi()
      ..queueError(FakePanoCall.capability, StateError('no plugin'));
    final container = _container(api);

    expect(await container.read(captureCapabilityProvider.future), isNull);
  });
}
