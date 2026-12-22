import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tours360/features/capture/data/capture_mode_store.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';

void main() {
  test('first run: null (no default mode)', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await const CaptureModeStore().load(), isNull);
  });

  test(
    'save then load gives the saved mode, under capture_mode_last',
    () async {
      SharedPreferences.setMockInitialValues({});
      const store = CaptureModeStore();
      await store.save(CaptureMode.quick);
      expect(await store.load(), CaptureMode.quick);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('capture_mode_last'), 'quick');

      await store.save(CaptureMode.precise);
      expect(await store.load(), CaptureMode.precise);
    },
  );

  test('an unknown stored value reads as null, not as a mode', () async {
    SharedPreferences.setMockInitialValues({kCaptureModeLastKey: 'turbo'});
    expect(await const CaptureModeStore().load(), isNull);
  });

  test('the provider gives a store', () async {
    SharedPreferences.setMockInitialValues({kCaptureModeLastKey: 'precise'});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      await container.read(captureModeStoreProvider).load(),
      CaptureMode.precise,
    );
  });
}
