# FRONTEND

Flutter UI and state conventions for this app.

## Stack

- Flutter + Material
- Riverpod (`flutter_riverpod`) for DI and async UI state
- `go_router` with auth redirect (`core/router.dart`)
- Feature-first folders under `lib/features/<domain>/{presentation,domain,data}`

## Composition root

`lib/main.dart` builds `LocalStore`, `BackendApi`, `UploadQueue`, repositories, then:

```dart
ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(auth),
    assetRepositoryProvider.overrideWithValue(assets),
    // ...
  ],
  child: const ToursApp(),
)
```

Providers in `core/providers.dart` throw `UnimplementedError` unless overridden — that is intentional.

## Screens and routing

- Register screens only in `core/router.dart`.
- Auth gate: unsigned users → `/signin`; signed-in users leaving sign-in → `/`.
- Fullscreen capture uses `MaterialPage(fullscreenDialog: true)`.

## Shared asset state

- `features/assets/presentation/asset_providers.dart` exports `assetProvider` and `assetTickProvider`.
- Other features may import **providers**, not `asset_detail_screen.dart`.

## Style

- Imports use single quotes (existing codebase convention).
- Prefer `const` constructors where possible.
- Avoid `print` in `lib/`; tests may be more relaxed.
- Analyzer: `flutter_lints` via `app/analysis_options.yaml`. Treat analyzer failures as blocking.

## Widgets

- Keep screen files focused; extract widgets into `presentation/widgets/` when a screen grows.
- Theme colors: `AppColors` / `AppTheme` in `core/theme/app_theme.dart`. The app ships one theme — `AppTheme.light()` — with a light warm palette; the capture camera preview is the only dark surface by design.

## Localization (l10n)

- gen-l10n with `app/l10n.yaml`: ARB files in `app/lib/l10n/` (`app_en.arb` is the template, `app_hi.arb` is Hindi), generated `AppLocalizations` in the same folder. Run `flutter gen-l10n` (or `flutter pub get`) after an ARB change and commit the generated files unformatted.
- Every new user-facing string goes into both ARB files. Key names start with the feature (`capture…`, `settings…`, …). `test/l10n_test.dart` checks keys, placeholders and Devanagari text.
- Controllers and domain code hold no user text: they expose enums or codes, and the widget maps them to ARB keys (for example `captureErrorText`). Platform error text goes to `debugPrint` only.
- Language names in the language setting stay in their own script ("English", "हिन्दी") and are code constants, not ARB keys.
- `MaterialApp.router` takes `locale` from `localePreferenceProvider` (`features/settings/domain/locale_preference.dart`, SharedPreferences key `app_language`); null follows the phone.
- Widget tests wrap a localized widget with `localizedApp` (`test/support/l10n_app.dart`); `AppLocalizations.of` throws without the delegates.

## Testing UI-adjacent logic

Prefer unit tests for pure domain (orientation, stitch, embed, queue, store). Widget tests are sparse; expand when fixing UI regressions with a minimal harness.
