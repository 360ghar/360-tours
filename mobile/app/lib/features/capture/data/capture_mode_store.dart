import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/capture_mode.dart';

/// SharedPreferences key of the last capture mode the user tapped.
const kCaptureModeLastKey = 'capture_mode_last';

/// Remembers the last capture mode the user picked.
///
/// [load] returns null on the first run and for an unknown stored value, so
/// the UI asks. Only a user tap may call [save]; no code path stores a mode
/// on its own (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "mode").
class CaptureModeStore {
  const CaptureModeStore();

  Future<CaptureMode?> load() async {
    final prefs = await SharedPreferences.getInstance();
    return CaptureMode.fromWire(prefs.getString(kCaptureModeLastKey));
  }

  Future<void> save(CaptureMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kCaptureModeLastKey, mode.wire);
  }
}

/// Tests override it (for example with a store over mock preferences).
final captureModeStoreProvider = Provider<CaptureModeStore>(
  (ref) => const CaptureModeStore(),
);
