import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/settings/domain/locale_preference.dart';
import 'package:tours360/features/settings/presentation/settings_screen.dart';

import 'fakes.dart';
import 'support/l10n_app.dart';

AppLanguage? _selected(WidgetTester tester) => tester
    .widget<RadioGroup<AppLanguage>>(find.byType(RadioGroup<AppLanguage>))
    .groupValue;

void main() {
  Future<void> pumpSettings(WidgetTester tester) async {
    // Signed out: the Account section is not part of these cases.
    await tester.pumpWidget(
      localizedApp(
        home: const SettingsScreen(),
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the language choice in English by default', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpSettings(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('System default'), findsOneWidget);
    // Language names stay in their own script.
    expect(find.text('English'), findsOneWidget);
    expect(find.text('हिन्दी'), findsOneWidget);
    expect(_selected(tester), AppLanguage.system);
  });

  testWidgets('switching to हिन्दी renders Hindi settings text and persists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpSettings(tester);

    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();

    expect(find.text('सेटिंग्स'), findsOneWidget);
    expect(find.text('भाषा'), findsOneWidget);
    expect(find.text('सिस्टम डिफ़ॉल्ट'), findsOneWidget);
    expect(find.text('प्रोसेसिंग'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
    expect(_selected(tester), AppLanguage.hindi);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_language'), 'hi');

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(prefs.getString('app_language'), 'en');
  });

  testWidgets('a stored Hindi choice renders Hindi at start', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'hi'});
    await pumpSettings(tester);
    expect(find.text('सेटिंग्स'), findsOneWidget);
  });
}
