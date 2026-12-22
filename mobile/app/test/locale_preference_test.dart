import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:tours360/features/settings/domain/locale_preference.dart';

void main() {
  group('AppLanguage', () {
    test('wire values and locales', () {
      expect(AppLanguage.system.wire, 'system');
      expect(AppLanguage.english.wire, 'en');
      expect(AppLanguage.hindi.wire, 'hi');
      expect(AppLanguage.system.locale, isNull);
      expect(AppLanguage.english.locale, const Locale('en'));
      expect(AppLanguage.hindi.locale, const Locale('hi'));
    });

    test('fromWire reads stored values; null or unknown is system', () {
      expect(AppLanguage.fromWire('en'), AppLanguage.english);
      expect(AppLanguage.fromWire('hi'), AppLanguage.hindi);
      expect(AppLanguage.fromWire('system'), AppLanguage.system);
      expect(AppLanguage.fromWire(null), AppLanguage.system);
      expect(AppLanguage.fromWire('fr'), AppLanguage.system);
    });
  });

  group('localePreferenceProvider', () {
    test('defaults to system when nothing is stored', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await container.read(localePreferenceProvider.future),
        AppLanguage.system,
      );
    });

    test('reads the stored language', () async {
      SharedPreferences.setMockInitialValues({kAppLanguageKey: 'hi'});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await container.read(localePreferenceProvider.future),
        AppLanguage.hindi,
      );
    });

    test('set persists under app_language, then updates the state', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(localePreferenceProvider.future);

      await container
          .read(localePreferenceProvider.notifier)
          .set(AppLanguage.hindi);

      expect(container.read(localePreferenceProvider).value, AppLanguage.hindi);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_language'), 'hi');

      // A new app start reads the stored choice.
      final next = ProviderContainer();
      addTearDown(next.dispose);
      expect(
        await next.read(localePreferenceProvider.future),
        AppLanguage.hindi,
      );
    });

    test('a write that returns false keeps the stored value and throws '
        '(review F28)', () async {
      // The platform store answers every write with false.
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = _RefusingStore();
      addTearDown(() => SharedPreferences.setMockInitialValues({}));
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(localePreferenceProvider.future);

      await expectLater(
        container
            .read(localePreferenceProvider.notifier)
            .set(AppLanguage.hindi),
        throwsStateError,
      );
      expect(
        container.read(localePreferenceProvider).value,
        AppLanguage.system,
      );
    });
  });
}

class _RefusingStore extends InMemorySharedPreferencesStore {
  _RefusingStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}
