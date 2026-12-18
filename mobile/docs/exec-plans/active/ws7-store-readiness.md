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

How to see it: `cd app && flutter test test/deep_links_test.dart test/deep_link_coordinator_test.dart test/capture_route_test.dart test/platform_config_test.dart test/account_deletion_test.dart test/permission_strings_test.dart`; `flutter build ios --simulator --debug` puts `hi.lproj/InfoPlist.strings` into `Runner.app`; `flutter build apk --debug` merges the new manifest.

Out of scope (WS7 step 1 and other lanes): new bundle IDs, the Android `applicationId`, Google or Apple client IDs, team IDs, signing, store listings, screenshots, the privacy policy, the backend AASA and `assetlinks.json` entries (backend lane: registry entry `path_prefix="tours"`), and the main app's "Create 360 tour" button (360ghar-app lane).

## Progress

- [x] (2026-12-16) Plan written.
- [x] (2026-12-16) Plan revised after a second critic review (browser-URL loop, test compatibility, deep-link coordinator and router test, purge roots and files, six permission keys).
- [x] (2026-12-17) W1 Deep link `create` intent, `deepLinkLocation`, browser URL for `tours/…` links, deep-link coordinator, Android app-link and scheme filters, one owner for incoming links. Also `core/app_deep_links.dart` (the wiring that `main.dart` and the router test share), `authNotifierProvider` and `AuthNotifier.settledUser` (the coordinator reads the router's auth state), and two router-level create-link cases in `capture_route_test.dart`. Builds: see Outcomes. Device link checks NOT-RUN.
- [x] (2026-12-17) W2 Account deletion (`DELETE /users/me`, confirm, root-scoped local purge, sign-out); permission texts (six iOS keys en + hi, Android en + hi, camera rationale dialog in the legacy capture screen). Also `account_deletion_screen_test.dart` (screen, Settings entry, route), a done-state "Sign out" button, TD-027. Builds: see Outcomes. Device checks NOT-RUN.
- [x] (2026-12-17) Review fixes F1 and F3: one tap of a create link opens one capture page, and a create link never stacks a second capture page (Decision Log "review fix"). Tests: `test/deep_link_coordinator_test.dart`, `test/capture_route_test.dart`.
- [x] (2026-12-17) Z Docs and full lane gates (last task of `ws1-m1-1-capture-ux.md`). Docs for W1 and W2: `docs/RELIABILITY.md` ("Local data on sign-out": account deletion), `docs/SECURITY.md` (account deletion, permission texts), `ARCHITECTURE.md` (`core/permissions`, deep links, `AppDeepLinks`), `docs/FRONTEND.md` (permission texts outside the ARB files), `docs/QUALITY_SCORE.md` (settings and deep-link rows), `docs/generated/feature-map.md`, tech debt TD-023 note. No product code changed. Gates: see Artifacts.

## Surprises & Discoveries

- Observation: `Info.plist` does not set `FlutterDeepLinkingEnabled`. Flutter 3.47 treats a missing key as YES on iOS, so go_router also receives every universal link and tries to route its path, while `main.dart` handles the same link through `app_links`. Android has no deep-link meta-data yet.
  Evidence: `FlutterSharedApplication.mm` (engine 3.47.4) returns YES when the key is missing.
- Observation: `DELETE /api/v1/users/me` deletes the shared 360ghar account (used by all 360ghar apps): the Supabase user is hard-deleted and the local user row is anonymised and soft-deleted. It does not delete tours, scenes or properties. It returns 204, or 503 with `Retry-After: 30` when the identity provider cannot be reached (the account is then unchanged).
  Evidence: `360ghar-backend/app/services/user.py` `delete_user_account`.
- Observation: `AndroidManifest.xml` declares no permissions. The `camera` and `permission_handler` plugins add `CAMERA` through manifest merge. No feature reads the photo library or location yet.
- Observation: after `DELETE /users/me` the app must make no authenticated request. The API client answers a 401 with `refreshSession()`; for a deleted user the refresh fails, the client emits the session-expired signal, and gotrue can emit a sign-out that makes the router leave the screen. `LocalAssetRepository.deleteAsset` calls `api.deleteTour` for uploaded assets. The backend checks each token with GoTrue `GET /auth/v1/user`, so a deleted user gets 401 (no new user row).
  Evidence: `lib/core/api/api_client.dart`, `lib/main.dart` (repository wiring), `360ghar-backend/app/core/auth.py` `verify_supabase_token`.
- Observation: `PropertyPicker` passes its value to `DropdownButtonFormField.initialValue`. An id that is not in the loaded list fails the dropdown assertion. `ws1-m1-1-capture-ux.md` task T1 adds the preselect rule (Decision Log below).
- Observation (revision): `deepLinkBrowserUrl` returns every http(s) URI unchanged. `_onLink` sends a link this device does not own to `launchUrl(…, externalApplication)`. With the new verified filter for `https://api.360ghar.com/tours/`, Android would give `…/tours/view/<id>` back to this app, which would launch it again: a loop.
  Evidence: `lib/core/deep_links.dart` (`deepLinkBrowserUrl`), `lib/main.dart` (`_onLink`).
- Observation (revision): the existing `deep_links_test.dart` cases read `.ref` and `.toViewer` on the result of `parseDeepLink(…)!`. With the return type `DeepLinkIntent?` they do not compile without a cast.
- Observation (revision): `FakeAuthRepository.authStateChanges()` (`test/fakes.dart`) is `Stream.empty()`. `AuthNotifier.restoring` (`lib/core/router.dart`) then stays true, and every route redirects to `/splash`. A router test needs a fake that emits the signed-in user. The intent-to-navigation code and the pending link live inside `_ToursAppState` in `main.dart`, which no test can pump (Supabase, `app_links`).
- Observation (revision): `Info.plist` already has four usage keys: `NSCameraUsageDescription`, `NSMotionUsageDescription`, `NSPhotoLibraryAddUsageDescription`, and `NSLocalNetworkUsageDescription` (Insta360 hotspot). W2 adds `NSPhotoLibraryUsageDescription` and `NSLocationWhenInUseUsageDescription`, so there are six.
- Observation (W1): with the planned wiring (the coordinator reads `authRepositoryProvider.currentUser` and runs the pending link from its own `authStateChanges()` listener), a create link that arrives while the session restores is lost. The repository already has the user, so the coordinator pushes `/capture` at once; the router redirect still has `restoring == true` and sends the push to `/splash`. When a frame passes before the first auth event, go_router reports the stack `[/splash, /splash]`, and the refresh after the event re-parses that stack: the result is `[/]`, with no capture screen. A scratch probe with no frame between the push and the event passed, because the refresh then re-parsed the pushed `/capture`. The signed-out case (link, then sign-in) passed with the planned wiring: the push lands on `[/signin, /capture]`, and go_router re-runs the redirect after the pop, so the user returns to `/`.
  Evidence (mutation runs, 2026-12-17): `test/capture_route_test.dart` "a link that arrives while the session restores" (router built with the user, one frame between the link and the first auth event) fails when `AppDeepLinks` gives the coordinator `auth.currentUser` instead of `auth.settledUser`: the stack ends `[/]`. With the same mutation and no frame between the link and the event, the case passes. So the loss needs both conditions: the coordinator sees a user during the restore, and a frame runs before the first auth event. The signed-out half (link, then sign-in) did not lose the link in any run.
- Observation (W1): `flutter build apk --debug` fails before the manifest is used: `:app:checkDebugAarMetadata` reports that `permission_handler_android` needs compileSdk 37, and the app compiles against 36 (`flutter.compileSdkVersion`, AGP 9.0.1). W1 changes no dependency and no Gradle file. `./gradlew :app:processDebugMainManifest` passes, and the merged manifest has both new filters and the meta-data (TD-026).
  Evidence: lane scratch `t8_build_apk.log`, `t8_manifest_merge.log`.
- Observation (W1): go_router 18 adds its listener to `refreshListenable` when the `GoRouter` is built (`GoRouteInformationProvider` constructor). A listener that is added to the same `AuthNotifier` after that runs after the router's redirect.
- Observation (revision): `LocalAssetRepository` has no captures root, and `deleteAsset` leaves room panorama files; `CaptureSessionStore.clear()` leaves the legacy frames. `ws1-m1-1-capture-ux.md` T6 adds `capturesRoot` and the room-file delete (its Decision Log "folder deletes use an explicit root").
- Observation (W2): on Android a permission status check never returns `permanentlyDenied`. `permission_handler_android` 14.1.0 resolves "denied for good" only from the result of a request; "never asked" and "denied for good" both read `denied`, and `shouldShowRequestPermissionRationale` is false for both.
  Evidence: `PermissionUtils.java` (comment above the denied-result rule: "a permission status check without a request can never resolve to 'permanently denied' on Android").
- Observation (W2): `settings_language_test.dart` pumped `SettingsScreen` with no `authRepositoryProvider` override. The Account entry reads that provider, which throws when it is not overridden, so the test now overrides it with a signed-out `FakeAuthRepository` (its cases do not change).
- Observation (W2): the legacy capture screen shows a spinner behind the rationale dialog, so `pumpAndSettle` never settles in a test that opens it; `permission_rationale_test` pumps a fixed number of frames there.
- Observation (W2): `flutter build apk --debug` still fails at `:app:checkDebugAarMetadata` (TD-026). `./gradlew :app:mergeDebugResources` passes and merges `values/` and `values-hi/` with the three rationale strings.
- Observation (2026-12-18, after P0): TD-026 is fixed. Fixed 2026-12-18: `app/android/app/build.gradle.kts` sets `compileSdk = maxOf(flutter.compileSdkVersion, 37)`; targetSdk does not change. `flutter build apk --debug` passes. The full mobile gates passed again at the same time, including both iOS builds.
  Evidence: lane scratch `t9_build_apk.log`, `t9_merge_resources.log`.
- Observation (W2): an upload job that runs while the purge runs can write its record back (`_failWithBackoff`, `_retryLater` upsert the job, and a backoff `Timer` pumps again). The next pump drops a job whose asset is gone (`UploadQueue._advance` sets it `done`), and after the sign-out the queue runs no job. Its API call after the 204 gets a 401, and the session can end before the controller's sign-out; the controller still purges and signs out.
- Observation (W2): a process kill between the 204 and the end of the purge leaves the owner's records and files on the phone, and the orphan sweep keeps them (records own them). The account is gone on the server, so nobody can sign in to see them (TD-027).
- Observation (Z): the `account_caches.dart` comment and `SECURITY.md` said only that sign-out keeps the local store. That is still true; account deletion is a second path that purges it. Z documents both in `RELIABILITY.md` under the heading the comment already cites ("Local data on sign-out").
- Observation (W2): the purge reads only the live collections. A record of the owner that the store set aside (quarantine collections, `*.json.corrupt-*` files) keeps its files (TD-027).

## Decision Log

- Decision: deletion goes through `BackendApi.deleteMyAccount()` and a settings-feature controller. `AuthRepository` gets no new method.
  Rationale: a new interface method breaks every fake; the call is a normal backend request. Date/Author: 2026-12-16 / Claude
- Decision: deletion order. (1) `DELETE /users/me`. On any error: show the message (503 → "Try again in a moment"), keep the session and the local data. (2) On 204: local-only purge, with no backend call: `LocalAccountPurge(store, capturesRoot: <docs>/captures).purge(ownerId)` (a) builds a `LocalAssetRepository(store, capturesRoot: capturesRoot)` with no remote callbacks and calls its `deleteAsset(id)` for every asset of the owner (records, upload jobs, rooms and room panorama files, the session folder of a guided room, asset files, `captureLogDir`; each in try/catch); (b) reads the legacy session with `CaptureSessionStore.load()`, deletes its frames with `CaptureSessionStore.deleteFrameFiles(session, capturesRoot: capturesRoot.path)`, then `clear()`; (c) reads the guided record with `loadGuided()` (a `FormatException` counts as no record), deletes its `sessionDir` recursively when it is a direct child of `capturesRoot` and no remaining record owns it (`referencedCapturePaths`, `isFolderOwned` from ws1 T6), then `clearGuided()`. Each record is read before it is cleared, so its files can still be found. Then `purgeAccountCaches()`. (3) Set state `done`, then `AuthRepository.signOut()` in try/catch; gotrue removes the local session first and ignores 401/403/404. The router then redirects to `/signin` and disposes the autoDispose controller, so every step after an `await` checks `ref.mounted` before it writes state.
  Rationale: never lose local captures when the server did not delete the account; the confirm text promises that captures on this phone are deleted, so the purge must reach every file a record names (Surprises). Date/Author: 2026-12-16 / Claude (revision: explicit root, room files, legacy frames, guided folder)
- Decision: the confirm text says only what the backend and the app do: the 360ghar account is deleted for all 360ghar apps, sign-in stops working, personal details are removed, and captures stored on this phone (also the ones not uploaded) are deleted. It does not promise that published tours are removed. The fate of published tours is a backend question, returned as a docs note.
  Rationale: the backend keeps tours (Surprises). Date/Author: 2026-12-16 / Claude
- Decision: one owner for incoming links: `app_links` in `main.dart`. `Info.plist` gets `FlutterDeepLinkingEnabled = false`; `AndroidManifest.xml` gets `<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>` in the activity.
  Rationale: Surprises (double handling). Date/Author: 2026-12-16 / Claude
- Decision: Android filters on `.MainActivity`: (a) `android:autoVerify="true"`, VIEW + DEFAULT + BROWSABLE, `scheme="https"`, `host="api.360ghar.com"`, `pathPrefix="/tours/"`; (b) VIEW + DEFAULT + BROWSABLE, `scheme="tours360"`. No other hosts and no path outside `/tours/`.
  Rationale: matches the iOS entitlement host and the backend registry prefix `tours`. Date/Author: 2026-12-16 / Claude
- Decision: parse rules. For http(s) links a leading `tours` segment is removed before the keyword match (`/tours/create/5`, `/tours/v/abc`, `/tours/view/12`). Keyword `create` (also as a custom-scheme host): id `new` or no id → `CreateTourIntent(propertyId: null)`; a positive integer → `CreateTourIntent(propertyId: n)`; any other id → `CreateTourIntent(propertyId: null)` (open the flow, link nothing). Existing `v`, `view`, `view3d` rules do not change. `deepLinkBrowserUrl` is never used for a create intent.
  Rationale: the fixed contract; a bad id must not block capture. Date/Author: 2026-12-16 / Claude
- Decision (revision): `deepLinkBrowserUrl` rebuilds every http(s) link whose path starts with a `tours` segment from the segments after `tours`: `view`/`view3d` → `${Env.viewerBase}/view/<id>`, `v` → `${Env.apiRoot}/v/<code>`, anything else → `${Env.viewerBase}` (never the input). Custom-scheme links keep their current mapping. Other http(s) links (no `tours` segment) still pass through unchanged. No browser URL starts with `https://api.360ghar.com/tours/`. `${Env.apiRoot}/v/<code>` is outside the Android `pathPrefix="/tours/"` filter; the backend lane must keep `/v/*` out of the tours app's AASA paths (docs note).
  Rationale: an unchanged `/tours/` URL goes back to this app through the verified filter, which loops (Surprises). Date/Author: 2026-12-16 / Claude
- Decision (revision): the existing `deep_links_test.dart` cases may add one cast (`parseDeepLink(…)! as OpenAssetIntent`) so they compile with `DeepLinkIntent?`. Their inputs and expected values do not change, and no case is removed. The case "http(s) URIs pass through unchanged" (`https://api.360ghar.com/v/abc`) stays, because that link has no `tours` segment.
  Rationale: "old cases unchanged" and the sealed return type cannot both hold literally (Surprises). Date/Author: 2026-12-16 / Claude
- Decision: a create link opens `router.push(deepLinkLocation(intent))`, which is `/capture` or `/capture?propertyId=<n>`. A signed-out user keeps the link pending (existing rule) and gets it after sign-in. The capture flow preselects the property only when `myPropertiesProvider` contains it (rule in `ws1-m1-1-capture-ux.md` T1); otherwise it shows "This property is not in your list" and links nothing.
  Rationale: the backend answers 403 when a user links a listing they do not own. Date/Author: 2026-12-16 / Claude
- Decision (revision): the link-to-navigation logic and the pending link move out of `main.dart` into `lib/core/deep_link_coordinator.dart`: `DeepLinkCoordinator` (injected `currentUser`, `assetsOf(ownerId)` and `perform(DeepLinkAction)` callbacks) with `handle(Uri)` and `onAuthChanged(AppUser?)`, and a sealed `DeepLinkAction` (`DeepLinkGo(location)`, `DeepLinkPush(location)`, `DeepLinkOpenBrowser(url)`). `_ToursAppState` only wires it: `perform` checks `mounted`, then calls `router.go`, `router.push` or `launchUrl`. `test/deep_link_coordinator_test.dart` covers the rules without Supabase or `app_links`. `test/capture_route_test.dart` pumps the real `routerProvider` with a fake auth that emits the user and the ws1 T7 entry overrides (`test/support/capture_entry_overrides.dart`), so no camera or permission channel runs.
  Rationale: the pending-then-push rule is state, and `main.dart` cannot be pumped (Surprises). Date/Author: 2026-12-16 / Claude
- Decision (W1): the coordinator follows the router's own auth state, not a second stream listener. `router.dart` exposes the router's `AuthNotifier` as `authNotifierProvider` (the router watches it), and `AuthNotifier.settledUser` is null while `restoring`. New `lib/core/app_deep_links.dart` (`AppDeepLinks`) builds the coordinator with `currentUser: () => auth.settledUser`, runs `onAuthChanged(auth.settledUser)` from a listener on the notifier, and maps each `DeepLinkAction` to `router.go`, `router.push` or `openBrowser`. `main.dart` reads `routerProvider` first, then builds `AppDeepLinks`, so the deep-link listener runs after the router's redirect. `capture_route_test.dart` builds the same object over the real `routerProvider`. A link error is logged (`debugPrint`) and dropped, as before.
  Rationale: one auth source for the redirect and the link rule; no timer. This replaces "callbacks read `authRepositoryProvider`" in the coordinator decision above (Surprises W1). Date/Author: 2026-12-17 / Claude
- Decision (W1): `parseDeepLink` handles `create` before the "two segments" rule, so `tours360://create` and `…/tours/create` open the flow. A property id must be digits only and above zero (`+5`, `0x10`, `0`, `1.5` and an id too large for an int give no property). `deepLinkBrowserUrl` decides the `tours` branch on the raw first path segment and always returns a rebuilt URL for it (also for `…/tours`, `…/tours/view` and `…/tours/v`).
  Rationale: `int.tryParse` accepts a sign and hex; the old "fewer than two segments → return the input" fallback would return a `tours/` URL unchanged (the loop). Date/Author: 2026-12-17 / Claude
- Decision: permission texts. English lives in `Info.plist` (six usage keys: `NSCameraUsageDescription`, `NSMotionUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSLocationWhenInUseUsageDescription`, and the existing `NSLocalNetworkUsageDescription`). Hindi lives in `Runner/hi.lproj/InfoPlist.strings` with the same six keys (the local-network text gets a Hindi value too), added to the Xcode project as a `PBXVariantGroup` named `InfoPlist.strings`, in the Runner Resources phase, with `hi` in `knownRegions`. `CFBundleLocalizations = [en, hi]`. No other `project.pbxproj` line changes (bundle id, team, deployment target stay).
  Rationale: store review checks each prompt; Hindi users get Hindi prompts; `permission_strings_test` checks every usage key in `Info.plist`, so all six need Hindi. Date/Author: 2026-12-16 / Claude (revision: six keys, not five)
- Decision: Android rationale strings live in `res/values/strings.xml` and `res/values-hi/strings.xml` (`permission_camera_rationale`, `permission_photos_rationale`, `permission_location_rationale`) and in the ARB files (`permissionCameraRationale`, `permissionPhotosRationale`, `permissionLocationRationale`) with the same text. A test keeps them equal. The app shows `PermissionRationaleDialog` (ARB text) before `Permission.camera.request()` on Android when `shouldShowRequestRationale` is true, and on the first request. No location or photo permission goes into the manifest until a feature uses it.
  Rationale: Play policy wants a reason before the system prompt; no unused permission. Date/Author: 2026-12-16 / Claude
- Decision (W2): the Android rationale shows for every camera request while the camera is not granted (not only when `shouldShowRequestPermissionRationale` is true and on the first request). `granted` (or `limited`) returns true with no dialog; `restricted` returns false with no dialog; otherwise the dialog shows, "Not now" returns false with no system prompt (the legacy screen then shows its "Open Settings" message), and "Continue" requests. `PermissionGate` has `status` and `request` only; `shouldShowRationale` is not in the interface. The dialog cannot be dismissed by a tap outside.
  Rationale: a status check cannot tell "never asked" from "denied for good" (Surprises W2), so the planned rule cannot find the first request without a stored flag. One extra tap before a prompt that Android then skips is the only cost. Date/Author: 2026-12-17 / Claude
- Decision (W2): purge details. (a) The owner's assets come from the raw `assets` records by `ownerId`, so a record that does not parse goes too (`deleteAsset` sets it aside first). (b) The legacy frames stay, and only the record goes, when a remaining record names one of them (a kill between another account's save and the session clear). (c) The guided folder comes from the raw `sessionDir` (`CaptureSessionStore.guidedSessionDir()`), so an unreadable record's folder goes too; the delete needs a direct child of the captures root, no remaining owner (`referencedCapturePaths` read after (a)) and no set-aside collection file (`hasSetAsideCollections`, the guard of the guided discard). Each step runs in try/catch, and the next step always runs. `LocalAccountPurge` takes an optional `purgeCaches` (default `purgeAccountCaches`), so tests need no image cache.
  Rationale: the confirm text promises that the captures on this phone are deleted; the other guards are the ones the sweep and the discard already use. Date/Author: 2026-12-17 / Claude
- Decision (W2): controller and screen details. The controller reads the auth repository, the API and the purge before its first `await`; the purge and the sign-out run also when the controller is disposed during the DELETE, and only the state writes check `ref.mounted`. No signed-in user: nothing runs. A non-`ApiException` error is wrapped in one. The screen maps the error to text (503 → "Try again in a moment", no response → connection text, else a general text) and never shows server text; every error also says that the account and the data on this phone did not change. A retry after an error does not ask to confirm again. Back is blocked while the DELETE runs. The done state has a "Sign out" button for a sign-out that failed. Settings shows the Account section when `authRepositoryProvider.currentUser` is not null.
  Rationale: Decision Log "deletion order"; the user confirmed before the first try. Date/Author: 2026-12-17 / Claude
- Decision (W2): permission text details. The four existing `Info.plist` texts stay as they are. The new texts: photo library read ("add 360° photos to a tour", the WS2 upload) and location when in use ("at the start of a capture to place the tour on the property map", the WS5 map anchor). The Android rationale texts have no apostrophe, quote or ampersand, so `strings.xml` equals the ARB text with no escape (the test still unescapes). The Hindi texts are agent-drafted; a native-speaker review is NOT-RUN.
  Rationale: store review checks that each text names a real use; the design gives these uses. Date/Author: 2026-12-17 / Claude
- Decision (review fix F1): `main.dart` listens to `AppLinks().uriLinkStream` only and no longer calls `getInitialLink()`. In `app_links` 7.2.2 the stream also delivers the launch link: iOS `AppLinksIosPlugin.addListener` replays `launchLinks` to the first listener, and Android `onListen` flushes the launch intent into the new sink. `getInitialLink()` returned the same link, so a cold start handled it twice and a create link pushed `/capture` twice. As a second guard, `DeepLinkCoordinator.handle` drops a link equal to the last handled link within `repeatWindow` (2 s, counted from the first delivery; the clock is injectable, `now`).
  Rationale: two capture pages share one autoDispose controller and one native preview host; closing the top page leaves a black preview with the session still running. Date/Author: 2026-12-17 / Claude
- Decision (review fix F3): a create link does nothing while a capture route is on the router stack. `DeepLinkCoordinator` takes `captureOpen` (default false); `AppDeepLinks` passes `captureOnStack(router)`, which checks `routerDelegate.currentConfiguration.matches` for `/capture` or `/capture-lab` (the two routes that run the `pano_capture` session), base or pushed. The running capture keeps its session and its property; no `go` replaces it. The check also applies to a pending link that runs at sign-in. Share and viewer links do not change. A create link opens capture again once the capture route closes.
  Rationale: a second `/capture` page would show the same running session, its property would not reach the record, and closing it would detach the preview from the page below. Date/Author: 2026-12-17 / Claude

## Outcomes & Retrospective

W1 (2026-12-17): create links, the `tours` prefix and the browser-URL rebuild are in `core/deep_links.dart`; the link rules are in `DeepLinkCoordinator`; `AppDeepLinks` wires them to the router's auth state; Android has the verified `/tours/` filter and the `tours360` filter; Flutter deep linking is off on both platforms. Tests: `deep_links_test.dart` (old cases keep their inputs and expected values, one added cast each), `deep_link_coordinator_test.dart`, `capture_route_test.dart` (query parameters through the real router, create links that wait for sign-in or for the session restore, an unowned viewer link), `platform_config_test.dart`. The full `flutter test` passed (735, 3 skipped). `plutil -lint Info.plist` OK; `flutter build ios --simulator --debug` passed; `flutter build apk --debug` FAILED for a reason that W1 did not add (Surprises, TD-026), and the Android manifest merge passed. Device checks of verified links and of a link from the main app: NOT-RUN.

W2 (2026-12-17): `BackendApi.deleteMyAccount()`; `settings/data/local_account_purge.dart`; `settings/presentation/account_deletion_controller.dart` and `account_deletion_screen.dart` at `/settings/delete-account`; Settings "Account" → "Delete account"; `core/permissions/permission_rationale.dart` in the legacy `CaptureScreen`; six `Info.plist` usage keys with `hi.lproj/InfoPlist.strings`, `CFBundleLocalizations`, the `hi` variant group; Android `values/` and `values-hi/` `strings.xml`; 28 ARB keys in en and hi. Tests: `account_deletion_test.dart` (real files; mutation runs: without the owner check, the legacy-frame check, the set-aside check, or with a return on `!ref.mounted` after the DELETE, a case fails), `account_deletion_screen_test.dart`, `permission_strings_test.dart`, `permission_rationale_test.dart`, the contract test. The full `flutter test` passed (773, 3 skipped). `plutil -lint` OK for `Info.plist`, `hi.lproj/InfoPlist.strings` and `project.pbxproj`; `flutter build ios --simulator --debug` passed, and `Runner.app/hi.lproj/InfoPlist.strings` has the six keys; the `project.pbxproj` diff adds 13 lines and changes no bundle id, team or deployment target. `flutter build apk --debug` FAILED (TD-026, not caused by W2); `./gradlew :app:mergeDebugResources` passed. NOT-RUN: live `DELETE /users/me`, Hindi prompts on a device, native-speaker review.

Z (2026-12-17): the full lane gates passed except `flutter build apk --debug` (TD-026, the same failure as in W1 and W2); details in `ws1-m1-1-capture-ux.md`, Artifacts "Z gate results". The full `flutter test` passed (773, 3 skipped); both iOS builds passed, and the simulator build has `Runner.app/hi.lproj/InfoPlist.strings`.

Result against the Purpose: account deletion, the permission texts in English and Hindi, the Android app-link and scheme filters, and the create deep link are built and tested without a device or a live backend. Open: every NOT-RUN check below, the backend AASA and `assetlinks.json` entries (TD-004), the red APK build (TD-026), the purge gaps (TD-027), and a native-speaker review of the Hindi text (TD-029). The plan stays in `active/` until the device and backend checks run.

Lessons: a status check on Android cannot tell "never asked" from "denied for good", so the rationale rule had to change (Decision Log W2). Two auth sources (the router and a second listener) lost a create link during the session restore; one source fixed it (Decision Log W1).

## Context and Orientation

Paths are relative to `360-tours/mobile/app/` unless stated.

- Deep links: `lib/core/deep_links.dart` (`OpenAssetIntent`, `parseDeepLink`, `deepLinkBrowserUrl`, `_segments`), `lib/main.dart` (`_ToursAppState._onLink`, `_pendingDeepLink`, `app_links`), `lib/core/router.dart` (`/capture`, auth redirect to `/signin`), `test/deep_links_test.dart`.
- Platform: `android/app/src/main/AndroidManifest.xml` (only the MAIN/LAUNCHER filter), `android/app/build.gradle.kts` (`applicationId = "app.agentpilot.tours360"`, do not change), `android/app/src/main/res/values/styles.xml` (no `strings.xml`), `ios/Runner/Info.plist`, `ios/Runner/Runner.entitlements` (`applinks:api.360ghar.com`), `ios/Runner.xcodeproj/project.pbxproj` (`knownRegions = (en, Base)`, `PRODUCT_BUNDLE_IDENTIFIER = app.agentpilot.tours360`, `DEVELOPMENT_TEAM = HMWGCVU4SV`, `IPHONEOS_DEPLOYMENT_TARGET = 15.0`).
- Account: `lib/core/api/backend_api.dart` (`_sendVoid`, `_send`; base `Env.apiBase`), `test/contract/backend_api_test.dart` (FakeAdapter), `lib/core/repositories/repositories.dart` (`AuthRepository.signOut`, `AssetRepository.watchAssets`, `deleteAsset`), `lib/core/storage/account_caches.dart` (`purgeAccountCaches`), `lib/features/capture/data/capture_session_store.dart`, `lib/features/settings/presentation/settings_screen.dart`, `test/fakes.dart`.
- Permissions: `lib/features/capture/presentation/capture_screen.dart:64` (`Permission.camera.request()`), `permission_handler ^13.0.2`.
- l10n (from `ws1-m1-1-capture-ux.md` T1): `lib/l10n/app_en.arb`, `app_hi.arb`, `AppLocalizations`, `test/support/l10n_app.dart` (`localizedApp`).

## Plan of Work

### W1 — deep links and app links

`lib/core/deep_links.dart`: add `sealed class DeepLinkIntent`; `OpenAssetIntent` and new `CreateTourIntent({int? propertyId})` extend it (both keep `toString` and get value equality: `==` and `hashCode`). `parseDeepLink(Uri) → DeepLinkIntent?`. `_segments`: for http(s) URIs remove one leading `tours` segment; `create` joins `_routeKeywords`. New `String deepLinkLocation(CreateTourIntent i)`. `deepLinkBrowserUrl`: Decision Log "rebuilds every http(s) link whose path starts with a `tours` segment"; it is never called for `create` (the coordinator never opens a browser for a create intent).
New `lib/core/deep_link_coordinator.dart` (Interfaces). `handle(uri)`: `parseDeepLink` → null: nothing. No current user: keep `uri` as `pending` (the last link wins), no action. `CreateTourIntent` → `perform(DeepLinkPush(deepLinkLocation(intent)))` (no asset load). `OpenAssetIntent` → load `assetsOf(user.id)`; a match → `DeepLinkGo('/asset/<id>/view')` (viewer) or `DeepLinkGo('/asset/<id>')` (share); no match → `DeepLinkOpenBrowser(deepLinkBrowserUrl(uri))`. `onAuthChanged(user)`: a user and a pending link → clear `pending`, then `handle(it)`. `lib/main.dart` `_ToursAppState`: build the coordinator in `initState` (callbacks read `authRepositoryProvider`, `assetRepositoryProvider`); `_onLink` → `coordinator.handle`; the auth listener → `coordinator.onAuthChanged`; `perform` returns at once when `!mounted`, else `router.go`, `router.push` or `launchUrl(…, mode: LaunchMode.externalApplication)` in try/catch (as now).
`test/fakes.dart`: `FakeAuthRepository({this.user, Stream<AppUser?>? events})`; `authStateChanges()` returns `events ?? const Stream.empty()` (existing callers do not change). New `test/capture_route_test.dart`: a `ProviderScope` with `authRepositoryProvider` → `FakeAuthRepository(user: u, events: Stream.value(u))`, `assetRepositoryProvider` → `FakeAssetRepository()`, `backendApiProvider` → `FakeBackendApi()`, and the overrides from `test/support/capture_entry_overrides.dart` (ws1 T7: kill switch on, a fake capability with both modes runnable, an empty mode store, an `InMemoryStore` session store, a temp `capturesRoot`, a placeholder preview); pump `MaterialApp.router` with `routerProvider` and the l10n delegates; `router.go('/capture?propertyId=42')` → the `CaptureEntryScreen` has `propertyId == 42`; `?propertyId=abc` → null; `?assetId=a1` → `assetId == 'a1'`. Only the mode picker builds, so no camera or permission channel runs.
`AndroidManifest.xml` and `Info.plist`: Decision Log. New `test/platform_config_test.dart` reads the files as text (no XML package needed; use `RegExp`): both filters, `autoVerify`, `pathPrefix="/tours/"`, `flutter_deeplinking_enabled` false, `FlutterDeepLinkingEnabled` false, `tours360` in `CFBundleURLSchemes`, `applinks:api.360ghar.com` in the entitlements, `applicationId = "app.agentpilot.tours360"`, every `PRODUCT_BUNDLE_IDENTIFIER` line is `app.agentpilot.tours360` (3 Runner configs) or `app.agentpilot.tours360.RunnerTests` (3 test configs), every `IPHONEOS_DEPLOYMENT_TARGET` is `15.0`, `DEVELOPMENT_TEAM` lines are unchanged (`HMWGCVU4SV`).
Docs: `docs/references/backend-api.md` or `docs/product-specs/share-and-viewer.md` deep-link section (create link, Android filters, single owner), `docs/SECURITY.md` if it lists link handling, tech-debt TD-004 note (Android `assetlinks.json` with the release SHA-256 is needed on the backend).

### W2 — account deletion and permission texts

`BackendApi.deleteMyAccount()` → `_sendVoid(() => _dio.delete('/users/me'))`; contract test in `test/contract/backend_api_test.dart` (method DELETE, path `/users/me`, 204 ok, 503 → `ApiException` with status 503). Add it to `FakeBackendApi` in `test/fakes.dart`.
New `lib/features/settings/data/local_account_purge.dart`: `LocalAccountPurge(LocalStore store, {required Directory capturesRoot})` with `Future<void> purge(String ownerId)` (steps (a)–(c) in the Decision Log "deletion order") and `localAccountPurgeProvider` (over `localStoreProvider` and `capturesRootProvider` from `ws1-m1-1-capture-ux.md` T5). The purge builds its own `LocalAssetRepository(store, capturesRoot: capturesRoot)` with no remote callbacks and its own `CaptureSessionStore(store)`. New `lib/features/settings/presentation/account_deletion_controller.dart`: `accountDeletionControllerProvider` (`NotifierProvider.autoDispose<AccountDeletionController, AccountDeletionState>`), `enum AccountDeletionPhase { idle, deleting, failed, done }`, `AccountDeletionState { phase, ApiException? error }`, `Future<void> deleteAccount()` (order in Decision Log). New `account_deletion_screen.dart` (route `/settings/delete-account`): explanation, destructive button, confirm dialog, progress, error with retry. `settings_screen.dart`: "Account" section with "Delete account" (only when signed in). All strings in ARB en + hi.
Permissions: `Info.plist` texts, `hi.lproj/InfoPlist.strings`, `project.pbxproj` variant group and `knownRegions`, `CFBundleLocalizations`; Android `values/strings.xml`, `values-hi/strings.xml`; `lib/core/permissions/permission_rationale.dart` (`Future<bool> requestCameraWithRationale(BuildContext, PermissionGate gate)`, `PermissionRationaleDialog`), used by the legacy `CaptureScreen` (the Android path) instead of the bare `Permission.camera.request()`. On iOS the function asks without a dialog (the system prompt carries the `Info.plist` text); the guided flow keeps the plugin's own permission request. `PermissionGate` wraps `permission_handler` so tests can fake it.
Tests: `test/account_deletion_test.dart` (an `InMemoryStore` and a temp `capturesRoot` with real files; success deletes the asset records of that owner only, clears both session records, makes no backend call after the DELETE (the fake API records calls), signs out; **file-level assertions** after success: the owner's asset files (`panoramaPath`, `thumbnailPath`, `framePaths`), each room panorama file, a guided room's session folder, the asset's `captureLogDir` folder, the legacy session frame files and the active guided `sessionDir` no longer exist; the files of another owner's asset and a folder outside `capturesRoot` still exist; signOut throwing still ends in `done`; 503 keeps every record and file and shows the error; the confirm dialog cancel calls nothing); `test/permission_strings_test.dart` (every key in `Info.plist` has a Hindi value in `hi.lproj/InfoPlist.strings` with Devanagari text; `values/` and `values-hi/` have the same names; ARB rationale text equals the `strings.xml` text per language after the test unescapes `\'`, `\"`, `\n` and `&amp;` in the XML; `project.pbxproj` has `hi` in `knownRegions` and an `InfoPlist.strings` variant group); `test/permission_rationale_test.dart`.

## Concrete Steps

    cd app && flutter analyze && flutter test test/deep_links_test.dart test/deep_link_coordinator_test.dart test/capture_route_test.dart test/platform_config_test.dart && flutter test
    cd app && flutter build apk --debug
    cd app && flutter build ios --simulator --debug
    ls build/ios/iphonesimulator/Runner.app/hi.lproj/InfoPlist.strings
    plutil -lint ios/Runner/Info.plist ios/Runner/hi.lproj/InfoPlist.strings
    cd .. && ./scripts/check_docs_harness.sh && dart run scripts/check_architecture.dart
    git diff -- app/ios/Runner.xcodeproj/project.pbxproj | grep -E "PRODUCT_BUNDLE_IDENTIFIER|DEVELOPMENT_TEAM|IPHONEOS_DEPLOYMENT_TARGET"   # must print nothing

Commit per task with explicit paths: `git commit -m "feat(mobile): …" -- <paths>`.

## Validation and Acceptance

- `parseDeepLink(Uri.parse('https://api.360ghar.com/tours/create/42'))` == `CreateTourIntent(propertyId: 42)`; `tours360://create/42` → 42; `…/tours/create/new` and `tours360://create/new` → null property; `tours360://create` → null property; `…/tours/create/abc` and `…/tours/create/-3` → null property; `https://api.360ghar.com/tours/v/abc` → `OpenAssetIntent('abc', toViewer: false)`; every existing case in `deep_links_test.dart` passes with the same inputs and expected values (at most one added cast `as OpenAssetIntent` per case; no case removed); `deepLinkLocation(CreateTourIntent(propertyId: 42)) == '/capture?propertyId=42'`, and `== '/capture'` for a null property.
- `deepLinkBrowserUrl`: `https://api.360ghar.com/tours/view/12` and `…/tours/view3d/12` → `${Env.viewerBase}/view/12`; `…/tours/v/abc` → `${Env.apiRoot}/v/abc`; `…/tours/create/5` and `…/tours` → `${Env.viewerBase}`; `https://api.360ghar.com/v/abc` (no `tours` segment) → unchanged; custom-scheme cases as now. One loop test runs every `tours` input of the file through `deepLinkBrowserUrl` and asserts that no result starts with `https://api.360ghar.com/tours/`.
- `test/deep_link_coordinator_test.dart` (fake callbacks record each `DeepLinkAction`): signed out + create link → no action, `pending` set; then `onAuthChanged(user)` → `DeepLinkPush('/capture?propertyId=42')`, `pending` null; two links while signed out → only the last one runs after sign-in; `onAuthChanged(null)` keeps `pending`; signed in + create link → `DeepLinkPush` with no `assetsOf` call; `tours/create/new` → `DeepLinkPush('/capture')`; viewer link with a matching `remoteTourId` → `DeepLinkGo('/asset/<id>/view')`; share link with a matching `shareCode` → `DeepLinkGo('/asset/<id>')`; no match → `DeepLinkOpenBrowser` with the rebuilt URL (not under `https://api.360ghar.com/tours/`); an unknown link → no action.
- `test/capture_route_test.dart`: `/capture?propertyId=42` → `CaptureEntryScreen.propertyId == 42`; `?propertyId=abc` → null; `?assetId=a1` → `assetId == 'a1'`; no camera or permission channel call (no plugin session, no legacy `CaptureScreen`, no call on the `permission_handler` channel). Through `AppDeepLinks` and the real router: a create link while signed out opens `/capture` with 42 after sign-in, and closing it shows the home list; a create link while the session restores opens `/capture` after the first auth event; an unowned viewer link opens the rebuilt web URL.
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

Docs notes for the end-of-phase step (root docs are not written by this lane): `docs/FEATURES_AND_USER_FLOWS.md` (account deletion flow; create deep link; Android app links), backend lane (AASA and `assetlinks.json` for `path_prefix="tours"`, with `/v/*` kept out of the tours app's paths; the fate of published tours on account deletion).

Z gate results (2026-12-17): `app/` `flutter pub get`, `flutter analyze` (no issues), `flutter test` (773 passed, 3 skipped); `pano_capture` `flutter analyze` and `flutter test` (8 passed); `flutter gen-l10n` leaves `lib/l10n` clean; `./scripts/check_docs_harness.sh` and `dart run scripts/check_architecture.dart` pass; `flutter build ios --simulator --debug` and `flutter build ios --debug --no-codesign` pass; `flutter build apk --debug` FAILS at `:app:checkDebugAarMetadata` (TD-026). Full table: `ws1-m1-1-capture-ux.md`, Artifacts "Z gate results".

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
    class LocalAccountPurge { LocalAccountPurge(LocalStore store, {required Directory capturesRoot,
        Future<void> Function()? purgeCaches});       // default purgeAccountCaches
      Future<void> purge(String ownerId); }         // never throws
    final localAccountPurgeProvider;                    // Provider<LocalAccountPurge> (localStoreProvider, capturesRootProvider)

    // lib/core/router.dart
    final authNotifierProvider;                         // Provider<AuthNotifier>; routerProvider watches it
    AppUser? AuthNotifier.settledUser;                  // null while restoring

    // lib/core/app_deep_links.dart (main.dart and the router test)
    class AppDeepLinks {
      AppDeepLinks({required GoRouter router, required AuthNotifier auth,
        required Future<List<ScanAsset>> Function(String ownerId) assetsOf,
        required Future<void> Function(Uri url) openBrowser, bool Function()? isActive});
      DeepLinkCoordinator coordinator; void handle(Uri uri); void dispose(); }

    // lib/core/deep_link_coordinator.dart
    sealed class DeepLinkAction { const DeepLinkAction(); }
    class DeepLinkGo extends DeepLinkAction { final String location; }
    class DeepLinkPush extends DeepLinkAction { final String location; }
    class DeepLinkOpenBrowser extends DeepLinkAction { final Uri url; }
    class DeepLinkCoordinator {
      DeepLinkCoordinator({required AppUser? Function() currentUser,
        required Future<List<ScanAsset>> Function(String ownerId) assetsOf,
        required void Function(DeepLinkAction action) perform});
      Uri? get pending; Future<void> handle(Uri uri); Future<void> onAuthChanged(AppUser? user); }

    // lib/core/permissions/permission_rationale.dart
    abstract class PermissionGate { Future<PermissionStatus> status(Permission p);
      Future<PermissionStatus> request(Permission p); }   // no shouldShowRationale (Decision Log W2)
    class PluginPermissionGate implements PermissionGate;   // over permission_handler
    final permissionGateProvider;                       // Provider<PermissionGate>
    Future<bool> requestCameraWithRationale(BuildContext context, PermissionGate gate);
    class PermissionRationaleDialog { PermissionRationaleDialog({required String title, required String message}); }  // pops true / false

    // lib/features/settings/presentation/account_deletion_screen.dart
    class AccountDeletionScreen;                        // route /settings/delete-account
    String accountDeletionErrorText(AppLocalizations l, ApiException? error);

Route: `/settings/delete-account`. Consumed from `ws1-m1-1-capture-ux.md`: `/capture?propertyId=<int>`, `CaptureSessionStore.clearGuided()`, `localStoreProvider`, ARB files and `localizedApp`. No new pub packages.
