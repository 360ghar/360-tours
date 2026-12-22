import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app language the user picked in Settings. [system] follows the phone
/// language (English when the phone language is not supported).
enum AppLanguage {
  system('system', null),
  english('en', Locale('en')),
  hindi('hi', Locale('hi'));

  const AppLanguage(this.wire, this.locale);

  /// Stored value (SharedPreferences key [kAppLanguageKey]).
  final String wire;

  /// The locale for `MaterialApp.locale`; null follows the phone.
  final Locale? locale;

  /// The language for a stored [wire] value; [system] for null or an
  /// unknown value.
  static AppLanguage fromWire(String? wire) {
    for (final l in values) {
      if (l.wire == wire) return l;
    }
    return system;
  }
}

/// SharedPreferences key of the app language.
const kAppLanguageKey = 'app_language';

final localePreferenceProvider =
    AsyncNotifierProvider<LocalePreferenceNotifier, AppLanguage>(
      LocalePreferenceNotifier.new,
    );

class LocalePreferenceNotifier extends AsyncNotifier<AppLanguage> {
  @override
  Future<AppLanguage> build() async {
    final prefs = await SharedPreferences.getInstance();
    return AppLanguage.fromWire(prefs.getString(kAppLanguageKey));
  }

  /// Persists [value], then sets the state. When the write fails the state
  /// stays on the stored value and the error goes to the caller.
  Future<void> set(AppLanguage value) async {
    final previous = state;
    try {
      final prefs = await SharedPreferences.getInstance();
      // The platform can report a failed write with false, not a throw.
      if (!await prefs.setString(kAppLanguageKey, value.wire)) {
        throw StateError('Could not save the app language');
      }
      state = AsyncData(value);
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}
