# FRONTEND

Flutter UI and state conventions for this app.

## Stack

- Flutter 3.50.4 with the official `material_ui` package. Import `package:material_ui/material_ui.dart` for widgets. Run `flutter gen-l10n` after an ARB change.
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
- Every new user-facing string goes into both ARB files (`app_en.arb` and `app_hi.arb`), with the same placeholders. Key names start with the feature (`capture…`, `guided…`, `mode…`, `settings…`, `account…`, `permission…`). `test/l10n_test.dart` checks keys, placeholders, the feature prefix, Devanagari text in every Hindi value, and that the generated Dart matches the ARB files. `flutter gen-l10n` must leave `git status --porcelain lib/l10n` empty.
- Scope today: the capture flow (guided and legacy, also the review sheet and the mode picker), settings, account deletion and the camera rationale. Other screens still have English text in code (TD-029). Touch one of them → move its text to the ARB files. The Capture lab is an English dev tool.
- Text that is not a word stays in code, for example the guided counter `k / N` (a Hindi ARB value must contain Devanagari).
- Controllers and domain code hold no user text: they expose enums or codes, and the widget maps them to ARB keys with an exhaustive `switch` (for example `captureErrorText`, `frameRejectionText`, and `widgets/guided_text.dart` for `GuidedPrompt`, `GuidedError` and the lock result). Platform error text (for example `CapabilityMsg.reason`, a `CameraException` description) goes to `debugPrint` only. The mode picker builds each mode's block reason from `ModeBlockReason`, never from native text.
- Permission prompts are outside the ARB files: iOS reads `ios/Runner/Info.plist` (English) and `ios/Runner/hi.lproj/InfoPlist.strings` (Hindi), Android rationale text is in `res/values/strings.xml` and `res/values-hi/strings.xml`. The Android rationale strings must equal the ARB `permission…Rationale` text; `test/permission_strings_test.dart` checks both platforms.
- Language names in the language setting stay in their own script ("English", "हिन्दी") and are code constants, not ARB keys.
- `MaterialApp.router` takes `locale` from `localePreferenceProvider` (`features/settings/domain/locale_preference.dart`, SharedPreferences key `app_language`); null follows the phone.
- Widget tests wrap a localized widget with `localizedApp` (`test/support/l10n_app.dart`); `AppLocalizations.of` throws without the delegates.

## Testing UI-adjacent logic

Prefer unit tests for pure domain (orientation, stitch, embed, queue, store). Widget tests cover the capture entry, the guided screen, the review sheet, settings, account deletion and several tour screens; add one when you fix a UI regression. Capture widget tests use the shared overrides in `test/support/capture_entry_overrides.dart` and the plugin fake `test/support/fake_pano_capture.dart`; file I/O in a widget test runs inside `tester.runAsync` and waits with `pumpUntil`. Do not await a future made in the fake-async zone inside `runAsync` (it never completes).
