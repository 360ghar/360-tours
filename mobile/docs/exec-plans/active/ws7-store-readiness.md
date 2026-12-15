# Tours v2 WS7 — store readiness without new IDs, and the "Create 360 tour" deep link

This ExecPlan is a living document. Maintain Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective per docs/PLANS.md.

Design: `../../../../docs/design/2026-12-15-tours-v2-design.md` (WS7 step 2; the deep link that the main 360ghar app uses to open tour creation).
Companion plan: `ws1-m1-1-capture-ux.md` (it owns the l10n base, `CaptureReviewSheet`, `CaptureEntryScreen` and the `/capture` route).

## Purpose / Big Picture

After this change:

- A signed-in user can delete the account from Settings → "Delete account". The app explains what is deleted, asks for confirmation, calls `DELETE /api/v1/users/me`, deletes the captures stored on the phone, and signs out. App Store Guideline 5.1.1(v) requires this.
- Every permission prompt has an English text (iOS `Info.plist`) and a Hindi text (`hi.lproj/InfoPlist.strings`). Android has rationale strings in English and Hindi, and the app shows a rationale dialog before it asks for the camera.
- Android opens `https://api.360ghar.com/tours/...` links in the app (verified app link), as iOS does with `applinks:api.360ghar.com`.
- `https://api.360ghar.com/tours/create/{propertyId}` and `tours360://create/{propertyId}` open the capture flow with that property selected. `new` as the id opens it with no property.

How to see it: `cd app && flutter test test/deep_links_test.dart test/platform_config_test.dart test/account_deletion_test.dart test/permission_strings_test.dart`; `flutter build ios --simulator --debug` puts `hi.lproj/InfoPlist.strings` into `Runner.app`; `flutter build apk --debug` merges the new manifest.

Out of scope (WS7 step 1 and other lanes): new bundle IDs, the Android `applicationId`, Google or Apple client IDs, team IDs, signing, store listings, screenshots, the privacy policy, the backend AASA and `assetlinks.json` entries (backend lane: registry entry `path_prefix="tours"`), and the main app's "Create 360 tour" button (360ghar-app lane).

## Progress

- [x] (2026-12-16) Plan written.
- [ ] W1 Deep link `create` intent, `deepLinkLocation`, Android app-link and scheme filters, one owner for incoming links.
- [ ] W2 Account deletion; permission texts (iOS en + hi, Android en + hi, camera rationale dialog).
- [ ] Z Docs and full lane gates (last task of `ws1-m1-1-capture-ux.md`).

## Surprises & Discoveries

- Observation: `Info.plist` does not set `FlutterDeepLinkingEnabled`. Flutter 3.47 treats a missing key as YES on iOS, so go_router also receives every universal link and tries to route its path, while `main.dart` handles the same link through `app_links`. Android has no deep-link meta-data yet.
  Evidence: `FlutterSharedApplication.mm` (engine 3.47.4) returns YES when the key is missing.
- Observation: `DELETE /api/v1/users/me` deletes the shared 360ghar account (used by all 360ghar apps): the Supabase user is hard-deleted and the local user row is anonymised and soft-deleted. It does not delete tours, scenes or properties. It returns 204, or 503 with `Retry-After: 30` when the identity provider cannot be reached (the account is then unchanged).
  Evidence: `360ghar-backend/app/services/user.py` `delete_user_account`.
- Observation: `AndroidManifest.xml` declares no permissions. The `camera` and `permission_handler` plugins add `CAMERA` through manifest merge. No feature reads the photo library or location yet.
- Observation: after `DELETE /users/me` the app must make no authenticated request. The API client answers a 401 with `refreshSession()`; for a deleted user the refresh fails, the client emits the session-expired signal, and gotrue can emit a sign-out that makes the router leave the screen. `LocalAssetRepository.deleteAsset` calls `api.deleteTour` for uploaded assets. The backend checks each token with GoTrue `GET /auth/v1/user`, so a deleted user gets 401 (no new user row).
  Evidence: `lib/core/api/api_client.dart`, `lib/main.dart` (repository wiring), `360ghar-backend/app/core/auth.py` `verify_supabase_token`.
- Observation: `PropertyPicker` passes its value to `DropdownButtonFormField.initialValue`. An id that is not in the loaded list fails the dropdown assertion. `ws1-m1-1-capture-ux.md` task T1 adds the preselect rule (Decision Log below).

## Decision Log

- Decision: deletion goes through `BackendApi.deleteMyAccount()` and a settings-feature controller. `AuthRepository` gets no new method.
  Rationale: a new interface method breaks every fake; the call is a normal backend request. Date/Author: 2026-12-16 / Claude
- Decision: deletion order. (1) `DELETE /users/me`. On any error: show the message (503 → "Try again in a moment"), keep the session and the local data. (2) On 204: local-only purge, with no backend call: `LocalAccountPurge.purge(ownerId)` builds a `LocalAssetRepository(store)` with no remote callbacks and calls its `deleteAsset(id)` for every asset of the owner (records, upload jobs, rooms, files; each in try/catch), then `CaptureSessionStore.clear()` and `clearGuided()`; then `purgeAccountCaches()`. (3) Set state `done`, then `AuthRepository.signOut()` in try/catch; gotrue removes the local session first and ignores 401/403/404. The router then redirects to `/signin` and disposes the autoDispose controller, so every step after an `await` checks `ref.mounted` before it writes state.
  Rationale: never lose local captures when the server did not delete the account. Date/Author: 2026-12-16 / Claude
- Decision: the confirm text says only what the backend and the app do: the 360ghar account is deleted for all 360ghar apps, sign-in stops working, personal details are removed, and captures stored on this phone (also the ones not uploaded) are deleted. It does not promise that published tours are removed. The fate of published tours is a backend question, returned as a docs note.
  Rationale: the backend keeps tours (Surprises). Date/Author: 2026-12-16 / Claude
- Decision: one owner for incoming links: `app_links` in `main.dart`. `Info.plist` gets `FlutterDeepLinkingEnabled = false`; `AndroidManifest.xml` gets `<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>` in the activity.
  Rationale: Surprises (double handling). Date/Author: 2026-12-16 / Claude
- Decision: Android filters on `.MainActivity`: (a) `android:autoVerify="true"`, VIEW + DEFAULT + BROWSABLE, `scheme="https"`, `host="api.360ghar.com"`, `pathPrefix="/tours/"`; (b) VIEW + DEFAULT + BROWSABLE, `scheme="tours360"`. No other hosts and no path outside `/tours/`.
  Rationale: matches the iOS entitlement host and the backend registry prefix `tours`. Date/Author: 2026-12-16 / Claude
- Decision: parse rules. For http(s) links a leading `tours` segment is removed before the keyword match (`/tours/create/5`, `/tours/v/abc`, `/tours/view/12`). Keyword `create` (also as a custom-scheme host): id `new` or no id → `CreateTourIntent(propertyId: null)`; a positive integer → `CreateTourIntent(propertyId: n)`; any other id → `CreateTourIntent(propertyId: null)` (open the flow, link nothing). Existing `v`, `view`, `view3d` rules do not change. `deepLinkBrowserUrl` is never used for a create intent.
  Rationale: the fixed contract; a bad id must not block capture. Date/Author: 2026-12-16 / Claude
- Decision: a create link opens `router.push(deepLinkLocation(intent))`, which is `/capture` or `/capture?propertyId=<n>`. A signed-out user keeps the link pending (existing rule) and gets it after sign-in. The capture flow preselects the property only when `myPropertiesProvider` contains it (rule in `ws1-m1-1-capture-ux.md` T1); otherwise it shows "This property is not in your list" and links nothing.
  Rationale: the backend answers 403 when a user links a listing they do not own. Date/Author: 2026-12-16 / Claude
- Decision: permission texts. English lives in `Info.plist` (keys `NSCameraUsageDescription`, `NSMotionUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSLocationWhenInUseUsageDescription`). Hindi lives in `Runner/hi.lproj/InfoPlist.strings` with the same five keys, added to the Xcode project as a `PBXVariantGroup` named `InfoPlist.strings`, in the Runner Resources phase, with `hi` in `knownRegions`. `CFBundleLocalizations = [en, hi]`. No other `project.pbxproj` line changes (bundle id, team, deployment target stay).
  Rationale: store review checks each prompt; Hindi users get Hindi prompts. Date/Author: 2026-12-16 / Claude
- Decision: Android rationale strings live in `res/values/strings.xml` and `res/values-hi/strings.xml` (`permission_camera_rationale`, `permission_photos_rationale`, `permission_location_rationale`) and in the ARB files (`permissionCameraRationale`, `permissionPhotosRationale`, `permissionLocationRationale`) with the same text. A test keeps them equal. The app shows `PermissionRationaleDialog` (ARB text) before `Permission.camera.request()` on Android when `shouldShowRequestRationale` is true, and on the first request. No location or photo permission goes into the manifest until a feature uses it.
  Rationale: Play policy wants a reason before the system prompt; no unused permission. Date/Author: 2026-12-16 / Claude

## Outcomes & Retrospective

(Fill at each milestone and at the end.)

## Context and Orientation

Paths are relative to `360-tours/mobile/app/` unless stated.

- Deep links: `lib/core/deep_links.dart` (`OpenAssetIntent`, `parseDeepLink`, `deepLinkBrowserUrl`, `_segments`), `lib/main.dart` (`_ToursAppState._onLink`, `_pendingDeepLink`, `app_links`), `lib/core/router.dart` (`/capture`, auth redirect to `/signin`), `test/deep_links_test.dart`.
- Platform: `android/app/src/main/AndroidManifest.xml` (only the MAIN/LAUNCHER filter), `android/app/build.gradle.kts` (`applicationId = "app.agentpilot.tours360"`, do not change), `android/app/src/main/res/values/styles.xml` (no `strings.xml`), `ios/Runner/Info.plist`, `ios/Runner/Runner.entitlements` (`applinks:api.360ghar.com`), `ios/Runner.xcodeproj/project.pbxproj` (`knownRegions = (en, Base)`, `PRODUCT_BUNDLE_IDENTIFIER = app.agentpilot.tours360`, `DEVELOPMENT_TEAM = HMWGCVU4SV`, `IPHONEOS_DEPLOYMENT_TARGET = 15.0`).
- Account: `lib/core/api/backend_api.dart` (`_sendVoid`, `_send`; base `Env.apiBase`), `test/contract/backend_api_test.dart` (FakeAdapter), `lib/core/repositories/repositories.dart` (`AuthRepository.signOut`, `AssetRepository.watchAssets`, `deleteAsset`), `lib/core/storage/account_caches.dart` (`purgeAccountCaches`), `lib/features/capture/data/capture_session_store.dart`, `lib/features/settings/presentation/settings_screen.dart`, `test/fakes.dart`.
- Permissions: `lib/features/capture/presentation/capture_screen.dart:64` (`Permission.camera.request()`), `permission_handler ^13.0.2`.
- l10n (from `ws1-m1-1-capture-ux.md` T1): `lib/l10n/app_en.arb`, `app_hi.arb`, `AppLocalizations`, `test/support/l10n_app.dart` (`localizedApp`).

## Plan of Work

### W1 — deep links and app links

`lib/core/deep_links.dart`: add `sealed class DeepLinkIntent`; `OpenAssetIntent` and new `CreateTourIntent({int? propertyId})` extend it (both keep `toString` and value equality). `parseDeepLink(Uri) → DeepLinkIntent?`. `_segments`: for http(s) URIs remove one leading `tours` segment; `create` joins `_routeKeywords`. New `String deepLinkLocation(CreateTourIntent i)`. `deepLinkBrowserUrl` maps `tours/…` paths the same way and returns the URI unchanged for `create`.
`lib/main.dart` `_onLink`: `switch` on the intent: `OpenAssetIntent` → existing code; `CreateTourIntent` → signed out: keep pending; signed in: `ref.read(routerProvider).push(deepLinkLocation(intent))`.
`AndroidManifest.xml` and `Info.plist`: Decision Log. New `test/platform_config_test.dart` reads the files as text (no XML package needed; use `RegExp`): both filters, `autoVerify`, `pathPrefix="/tours/"`, `flutter_deeplinking_enabled` false, `FlutterDeepLinkingEnabled` false, `tours360` in `CFBundleURLSchemes`, `applinks:api.360ghar.com` in the entitlements, `applicationId = "app.agentpilot.tours360"`, every `PRODUCT_BUNDLE_IDENTIFIER` line is `app.agentpilot.tours360` (3 Runner configs) or `app.agentpilot.tours360.RunnerTests` (3 test configs), every `IPHONEOS_DEPLOYMENT_TARGET` is `15.0`, `DEVELOPMENT_TEAM` lines are unchanged (`HMWGCVU4SV`).
Docs: `docs/references/backend-api.md` or `docs/product-specs/share-and-viewer.md` deep-link section (create link, Android filters, single owner), `docs/SECURITY.md` if it lists link handling, tech-debt TD-004 note (Android `assetlinks.json` with the release SHA-256 is needed on the backend).

### W2 — account deletion and permission texts

`BackendApi.deleteMyAccount()` → `_sendVoid(() => _dio.delete('/users/me'))`; contract test in `test/contract/backend_api_test.dart` (method DELETE, path `/users/me`, 204 ok, 503 → `ApiException` with status 503). Add it to `FakeBackendApi` in `test/fakes.dart`.
New `lib/features/settings/data/local_account_purge.dart`: `LocalAccountPurge(LocalStore store)` with `Future<void> purge(String ownerId)` and `localAccountPurgeProvider` (over `localStoreProvider` from `ws1-m1-1-capture-ux.md` T5). New `lib/features/settings/presentation/account_deletion_controller.dart`: `accountDeletionControllerProvider` (`NotifierProvider.autoDispose<AccountDeletionController, AccountDeletionState>`), `enum AccountDeletionPhase { idle, deleting, failed, done }`, `AccountDeletionState { phase, ApiException? error }`, `Future<void> deleteAccount()` (order in Decision Log). New `account_deletion_screen.dart` (route `/settings/delete-account`): explanation, destructive button, confirm dialog, progress, error with retry. `settings_screen.dart`: "Account" section with "Delete account" (only when signed in). All strings in ARB en + hi.
Permissions: `Info.plist` texts, `hi.lproj/InfoPlist.strings`, `project.pbxproj` variant group and `knownRegions`, `CFBundleLocalizations`; Android `values/strings.xml`, `values-hi/strings.xml`; `lib/core/permissions/permission_rationale.dart` (`Future<bool> requestCameraWithRationale(BuildContext, PermissionGate gate)`, `PermissionRationaleDialog`), used by the legacy `CaptureScreen` (the Android path) instead of the bare `Permission.camera.request()`. On iOS the function asks without a dialog (the system prompt carries the `Info.plist` text); the guided flow keeps the plugin's own permission request. `PermissionGate` wraps `permission_handler` so tests can fake it.
Tests: `test/account_deletion_test.dart` (success deletes local assets of that owner only, clears both session records, makes no backend call after the DELETE (the fake API records calls), signs out; signOut throwing still ends in `done`; 503 keeps everything and shows the error; the confirm dialog cancel calls nothing); `test/permission_strings_test.dart` (every key in `Info.plist` has a Hindi value in `hi.lproj/InfoPlist.strings` with Devanagari text; `values/` and `values-hi/` have the same names; ARB rationale text equals the `strings.xml` text per language after the test unescapes `\'`, `\"`, `\n` and `&amp;` in the XML; `project.pbxproj` has `hi` in `knownRegions` and an `InfoPlist.strings` variant group); `test/permission_rationale_test.dart`.

## Concrete Steps

    cd app && flutter analyze && flutter test test/deep_links_test.dart test/platform_config_test.dart && flutter test
    cd app && flutter build apk --debug
    cd app && flutter build ios --simulator --debug
    ls build/ios/iphonesimulator/Runner.app/hi.lproj/InfoPlist.strings
    plutil -lint ios/Runner/Info.plist ios/Runner/hi.lproj/InfoPlist.strings
    cd .. && ./scripts/check_docs_harness.sh && dart run scripts/check_architecture.dart
    git diff -- app/ios/Runner.xcodeproj/project.pbxproj | grep -E "PRODUCT_BUNDLE_IDENTIFIER|DEVELOPMENT_TEAM|IPHONEOS_DEPLOYMENT_TARGET"   # must print nothing

Commit per task with explicit paths: `git commit -m "feat(mobile): …" -- <paths>`.

## Validation and Acceptance

- `parseDeepLink(Uri.parse('https://api.360ghar.com/tours/create/42'))` == `CreateTourIntent(propertyId: 42)`; `tours360://create/42` → 42; `…/tours/create/new` and `tours360://create/new` → null property; `tours360://create` → null property; `…/tours/create/abc` and `…/tours/create/-3` → null property; `https://api.360ghar.com/tours/v/abc` → `OpenAssetIntent('abc', toViewer: false)`; every existing case in `deep_links_test.dart` passes unchanged; `deepLinkLocation(CreateTourIntent(propertyId: 42)) == '/capture?propertyId=42'`.
- `platform_config_test.dart` green; both builds pass; `Runner.app/hi.lproj/InfoPlist.strings` exists in the simulator build.
- Account deletion tests green; Settings shows "Delete account" in en and hi.

## NOT-RUN checks

- Verified app links on Android (`adb shell pm get-app-links`) and universal links on iOS: need the backend AASA and `assetlinks.json` entries (backend lane), the release SHA-256 fingerprint, a deployed backend and a device.
- Opening a create link from the main 360ghar app on a device: device and the 360ghar-app lane.
- Live `DELETE /users/me` with a test account: no hosted writes in this lane.
- Hindi permission prompts on a device and a native-speaker review of the Hindi text.
- App Store and Play review results.

## Idempotence and Recovery

All changes are text edits to source and config files; re-running the tests and builds is safe. If the `project.pbxproj` edit breaks the build, restore the file from git (`git diff` first) and add the variant group again; never touch the signing lines.

## Artifacts and Notes

Docs notes for the end-of-phase step (root docs are not written by this lane): `docs/FEATURES_AND_USER_FLOWS.md` (account deletion flow; create deep link; Android app links), backend lane (AASA and `assetlinks.json` for `path_prefix="tours"`; the fate of published tours on account deletion).

## Interfaces and Dependencies

    // lib/core/deep_links.dart
    sealed class DeepLinkIntent { const DeepLinkIntent(); }
    class OpenAssetIntent extends DeepLinkIntent { final String ref; final bool toViewer; }
    class CreateTourIntent extends DeepLinkIntent { const CreateTourIntent({this.propertyId}); final int? propertyId; }
    DeepLinkIntent? parseDeepLink(Uri uri);
    String deepLinkLocation(CreateTourIntent intent);   // '/capture' or '/capture?propertyId=<n>'
    Uri deepLinkBrowserUrl(Uri uri);

    // lib/core/api/backend_api.dart
    Future<void> deleteMyAccount();                     // DELETE /users/me → 204

    // lib/features/settings/presentation/account_deletion_controller.dart
    enum AccountDeletionPhase { idle, deleting, failed, done }
    class AccountDeletionState { final AccountDeletionPhase phase; final ApiException? error; }
    final accountDeletionControllerProvider;            // NotifierProvider.autoDispose
    Future<void> AccountDeletionController.deleteAccount();

    // lib/features/settings/data/local_account_purge.dart
    class LocalAccountPurge { LocalAccountPurge(LocalStore store); Future<void> purge(String ownerId); }
    final localAccountPurgeProvider;                    // Provider<LocalAccountPurge>

    // lib/core/permissions/permission_rationale.dart
    abstract class PermissionGate { Future<PermissionStatus> status(Permission p);
      Future<bool> shouldShowRationale(Permission p); Future<PermissionStatus> request(Permission p); }
    final permissionGateProvider;                       // Provider<PermissionGate>
    Future<bool> requestCameraWithRationale(BuildContext context, PermissionGate gate);

Route: `/settings/delete-account`. Consumed from `ws1-m1-1-capture-ux.md`: `/capture?propertyId=<int>`, `CaptureSessionStore.clearGuided()`, `localStoreProvider`, ARB files and `localizedApp`. No new pub packages.
