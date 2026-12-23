# Spec: share and viewer

## Share

- `ApiShareRepository` creates or returns a short link via the backend.
  For private uploads, including gallery-only and mixed tours, the queue
  checks publication, the current owner and the short code. It compares
  the scene ID, original key and delivered image with the stored receipts.
  Pending rooms block both minting and reusing a link. A removed room
  releases its hold once the remote deletion has been confirmed.
- Public share URL form: `{API_ROOT}/v/{code}` (not under `/api/v1`).
- Embed snippet from `features/share/domain/embed_code.dart` must stay compatible with the web viewer's `embedCode.ts` (byte-sensitive tests) — now a monorepo sibling at `../web/src/utils/embedCode.ts`.
- The share screen offers link copying, embed code, the system share
  sheet and a QR code when available. Recheck the current owner after
  loading the asset and before returning the link or QR bytes. A local
  capture or gallery preview cannot mint a link before publication.

## Viewer

- `ViewerScreen` loads the chromeless `/embed/:id` page in a WebView. It has no other mode (the '3d' mode was removed in 2026-12, plan `ws1-m1-1-capture-ux.md` E4). The web viewer's public page is `/view/:id`: a viewer deep link for a tour that this device does not own opens it in the browser (`deepLinkBrowserUrl`). The web app keeps `/view3d/:id` as a legacy route that redirects to `/view/:id`, and a legacy `view3d` deep link opens the in-app viewer (`core/deep_links.dart`). This is a live cross-app contract with `../web` (routes defined in `web/src/constants/routes.ts` and `web/src/lib/router.tsx`).
- Canonical viewer host: `Env.viewerBase` (default `https://tours.360ghar.com`, verified live 2026-08-10). The legacy `360viewer.360ghar.com` does NOT resolve in DNS and must never be used (mobile default, web `embedCode.ts` fallback, and both `.env.example`s updated).
- An owned, published panorama opens at
  `/embed/<tourId>?minimal=1&branding=0&scene=<id>` when a scene is
  known. Omit the scene parameter for older records without a scene.
  The public share snippet stays unchanged. Private files stay in the
  signed-in app. A local path is never sent to the viewer.
- The deployed viewer must rewrite the SPA routes (`/view/*`, `/embed/*`, and the legacy `/view3d/*`) to `/index.html` with status 200, or deep links 404 at the edge (Phase 4 finding). The Cloudflare Worker config `web/wrangler.jsonc` does this with `not_found_handling: single-page-application`.

## Walkthroughs and private models

- On iOS the empty library offers **Record a walkthrough**. The route
  `/world?walkthrough=1` selects ARKit only. It does not ask for permission,
  open the camera or submit a build. A scan import keeps its RoomPlan mode.
- When the model is ready, **Review in browser** opens `/tours/{id}`.
  **Edit walkthrough** opens `/tours/{id}/edit?walkthrough=1`. These are
  protected pages on the configured viewer host. Sign in there with the
  same account. The app sends neither credentials nor signed media URLs.
  Publish in the web editor after reviewing the result.
- **View published tour** and **Share published tour** fetch a fresh owner
  projection. Verify the local completed job, the ready world and the tour
  release again after a retry. A draft, revoked release, private tour,
  changed account, missing receipt or replaced world cannot open the embed
  or mint a share link. World sharing uses the existing short code.
- Models open `/embed/{id}?minimal=0&branding=0` to keep viewer controls.
  The WebView receives touch gestures directly. Main-frame navigation stays
  on this embed. A failed favicon request leaves the page available. The
  45-second load deadline includes the release check and page startup.
  A missing asset has its own unavailable state.

## Deep links

Plan: `docs/exec-plans/active/ws7-store-readiness.md` (W1).

- Link shapes (`core/deep_links.dart`). An https link can start with one `tours` segment, the prefix that the backend deep-link registry gives the tours app:
  - `…/tours/v/{code}` and `tours360://v/{code}`: share link. Opens the asset detail page of the matching local asset.
  - `…/tours/view/{tourId}`, `…/tours/view3d/{tourId}` and the `tours360://` forms: viewer link. Opens the in-app viewer of the matching local asset.
  - `https://api.360ghar.com/tours/create/{propertyId}` and `tours360://create/{propertyId}`: "Create 360 tour". Opens `/capture?propertyId={propertyId}`. The id `new`, no id, or an id that is not a positive integer opens `/capture` with no property. The capture flow preselects the property only when it is in the user's list (`myPropertiesProvider`); otherwise the review sheet says "This property is not in your list" and the tour stays unlinked.
  - The links without the `tours` segment (`https://api.360ghar.com/v/{code}`) still work.
- Rules (`core/deep_link_coordinator.dart`, `DeepLinkCoordinator`):
  - A link that arrives while nobody is signed in, or while the session restores, waits. Only the last waiting link is kept. It runs after the router knows the user.
  - A create link pushes `/capture` on top of the current screen. It never opens the browser. While a capture route (`/capture` or `/capture-lab`) is open, a create link does nothing: the running capture keeps its session and its property.
  - The same link again within 2 s of its first delivery does nothing (one tap, two deliveries).
  - A share or viewer link for a tour that this device does not own opens the web page in the system browser. A `tours/…` link is rebuilt for the browser: `view`/`view3d` → `${VIEWER_BASE}/view/{tourId}`, `v` → `${API_ROOT}/v/{code}`, anything else → `${VIEWER_BASE}`. The browser never gets a URL under `https://api.360ghar.com/tours/`, because Android sends that prefix back to this app (a loop).
- One owner: `app_links` in `main.dart` receives every link through `uriLinkStream` only (`core/app_deep_links.dart` wires it). The stream also delivers the link that launched the app, so `main.dart` does not call `getInitialLink()`. Flutter's own deep-link routing is off (`FlutterDeepLinkingEnabled = false` in `Info.plist`, `flutter_deeplinking_enabled = false` in `AndroidManifest.xml`), so go_router does not route the same link a second time.
- Android (`AndroidManifest.xml`, `.MainActivity`): a verified app-link filter (`autoVerify`) for `https://api.360ghar.com` with `pathPrefix="/tours/"`, and a `tours360` scheme filter. iOS: `applinks:api.360ghar.com` (`Runner.entitlements`) and the `tours360` URL scheme.
- Verification needs backend files that this app does not own (TD-004): the AASA must list the tours app for `/tours/*`, and `assetlinks.json` must list `app.agentpilot.tours360` with the release SHA-256 fingerprint. The AASA must keep `/v/*` out of the tours app's paths, because the browser fallback for a share link is `${API_ROOT}/v/{code}`. Device checks of verified links are NOT-RUN.

## Acceptance

- `world_playback_test.dart` covers browser launch, protected editor links,
  changed owners, draft and replaced worlds, a connection failure, retry and
  public playback and sharing. `viewer_screen_test.dart` exercises main-frame
  navigation, touch dispatch configuration and errors with a fake platform.
  On device, verify browser sign-in, publishing, playback, simultaneous
  look and walk, doors and furniture, retraction and retry.

- `share_owner_test.dart` covers sign-out during a read and foreign assets. `viewer_screen_test.dart` covers a non-main scene and an unpublished tour.

- `flutter test test/embed_code_test.dart` green.
- `flutter test test/deep_links_test.dart test/deep_link_coordinator_test.dart test/capture_route_test.dart test/platform_config_test.dart` green.
- Share screen shows code after successful publish linkage.
- Viewer opens without crashing when URL is valid; shows error state when asset missing.
- Load timeout (45s), HTTP/resource errors, and Retry are handled (spec §11).

## Key files

- `app/lib/features/share/presentation/share_screen.dart`
- `app/lib/features/share/domain/embed_code.dart`
- `app/lib/features/share/data/api_share_repository.dart`
- `app/lib/features/viewer/presentation/viewer_screen.dart`
- `app/lib/core/env.dart`
- `app/lib/core/deep_links.dart`, `app/lib/core/deep_link_coordinator.dart`, `app/lib/core/app_deep_links.dart`
- `app/android/app/src/main/AndroidManifest.xml`, `app/ios/Runner/Info.plist`, `app/ios/Runner/Runner.entitlements`

## Recipient links

A signed-in owner can create a separate WhatsApp link and view or revoke
active links. The app sends only a request UUID to the share-links endpoint.
Delivery uses the OS share sheet if WhatsApp is unavailable. The generic
link and QR remain separate. A forwarded link does not prove the recipient’s
identity. A restricted tour cannot mint or reuse links.
