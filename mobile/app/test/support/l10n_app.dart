import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:tours360/features/settings/domain/locale_preference.dart';
import 'package:tours360/l10n/app_localizations.dart';

/// A [ProviderScope] and a [MaterialApp] with the app's localization
/// delegates around [home].
///
/// With [locale] set, the app uses that locale. With [locale] null, the app
/// follows `localePreferenceProvider` like `ToursApp` does, so a test can
/// check that a language change re-renders the UI (call
/// `SharedPreferences.setMockInitialValues` first).
Widget localizedApp({
  required Widget home,
  Locale? locale,
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: overrides,
  child: _LocalizedApp(home: home, locale: locale),
);

class _LocalizedApp extends ConsumerWidget {
  const _LocalizedApp({required this.home, this.locale});

  final Widget home;
  final Locale? locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    locale: locale ?? ref.watch(localePreferenceProvider).value?.locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );
}
