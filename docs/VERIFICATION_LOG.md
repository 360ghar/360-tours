# 360-tours — Verification Log

## Web lists, scene processing and mobile upload recovery · 2026-12-24

### Web

- `225f0da` passed 206 API and integration tests. Generated cursor walks preserve row order and reject every return to a previous cursor through eight continuations. Missing or malformed continuations, request failures and page limits have separate checks.
- `0358a8a` passed 181 upload, validation and creation tests. The live panorama queue covers consent, invalid files, mixed batches, retry and a ready world during an interrupted upload. The retired helper's test cases used states absent from this queue.
- `7f49f05` indexed scene jobs per snapshot. Checks compare individual and indexed states across 24 scenes and four job batches. From `web/`, `npm run test:run -- --maxWorkers=2 --minWorkers=1` passed all 1,249 tests in 131 files. This total includes the affected suites. ESLint passed on the changed source and tests.
- `npm run build` passed after each change, including metadata, JSON-LD and internal link checks for 26 sitemap pages. Large client bundles still trigger a warning.

### Mobile

- `d6d409e` passed 113 queue, step, intake and spatial tests. The checks cover restart before a deadline, cancellation of scheduled work on an account change or disposal, and separate poll and transport retry limits.
- `b5bbbc8` passed 125 tests across those suites and two API suites. An intercepted request verifies that `POST /ai/tours/{tour_id}/connect-spatial` sends no body or query and returns a nested job. Capture measurements stay on the local asset. Another 247 tests across 15 affected files passed for a combined 372 distinct tests on this revision.
- In `mobile/app/`, `flutter analyze --no-pub lib/core/api lib/core/upload test/spatial_ai_queue_test.dart` reported no issues and `flutter build bundle --no-pub --target-platform=linux-x64` produced the Flutter kernel bundle. In `mobile/`, `bash scripts/check_docs_harness.sh` and `dart run scripts/check_architecture.dart` passed. The architecture scan reported 12 file-length warnings across 167 files.

These checks used local fixtures. Live service responses, device behavior and signed mobile releases remain unverified.

## Public search and viewer checks · 2026-12-23

The web build checked the 26 sitemap URLs for canonical URLs, titles, descriptions, headings, social URLs, parseable structured data and discovery within three links. Vitest covered the public Worker status and privacy branches with simulated API responses. Local Chromium checked desktop and mobile public pages, a local panorama and the interactive viewer. Production edge connectivity, mobile app handoff, Search Console coverage and live rankings remain unverified.


> Note: this log is a dated snapshot. The splat lab, 3D viewer, reel and collaboration stories it mentions were removed in the 2026-10 release.

Phase-2 verification results for every user story in `docs/FEATURES_AND_USER_FLOWS.md` (the canonical story doc). Each story's acceptance criteria were verified against the code by tracing implementation paths and running targeted existing tests; criteria requiring a live backend/device are marked `NOT-RUN(b)` (static trace only). Every error found is logged with file:line evidence and feeds the fix pass. Status key: **PASS** / **PARTIAL** / **FAIL** / **NOT-RUN(b)** = needs backend or device, static trace only.

Baselines: web `npm run test:run` — 382 tests pass (a first run showed 3 flaky failures in `src/test/user-behaviors/editor/upload-confirmations.test.tsx`; an immediate rerun passed all 382 — flaky timing, tracked in web fixes). Mobile `flutter test` — 32/32 pass.

# Verification Log — Web: Public, Auth, Viewer (Phase 2)

Verification of the web user stories in `docs/FEATURES_AND_USER_FLOWS.md` sections **Landing & Marketing** (incl. 404 page), **Authentication & Account**, **Public Tour Viewing**, **Embed & Share** (public parts), and **3D Viewing & Lab**, against the actual code in `web/src`.

Method: static trace of every acceptance criterion to `file:line`, targeted unit tests, and a vacuous-assertion audit of the four e2e specs (`landing.spec.ts`, `auth.spec.ts`, `public-viewer.spec.ts`, `performance.spec.ts`). No bugs were fixed — all issues are logged below.

**Status legend:** `PASS` = implemented in code (static trace and/or unit test); `PARTIAL` = implemented with a deviation; `FAIL` = not implemented / contradicts code; `NOT-RUN(b)` = requires a live backend/Supabase — static trace only, the traced path supports the criterion unless noted.

**Unit tests run** (all green, 9 files / 229 tests): `embedCode.test.ts` (44), `embedMessages.test.ts` (7), `hotspotContent.test.ts` (7), `client.test.ts` (19), `authStore.test.ts` (23), `validation.test.ts` (121), `EmbedTourPage.test.tsx` (1), `View3DPage.test.tsx` (5), `HotspotContentModal.test.tsx` (2).

---

## 1. Landing & Marketing

### Story: Marketing landing page

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: anonymous user at `/` renders hero, social proof, AI showcase, how-it-works, features, pricing, CTA in order | PASS | `HomePage.tsx:17-33` renders HeroSection → SocialProofBar → AIShowcase → HowItWorks → FeaturesGrid → PricingSection → FinalCTA in exactly this order; `HowItWorks.tsx:6-22` has exactly 3 steps (01/02/03) | Eagerly loaded; `router.tsx` (HomePage eager import) |
| AC2: authenticated user at `/` navigates to `/dashboard` | PASS | `router.tsx` `RootRedirect` (~L100-107): `if (isAuthenticated) return <Navigate to={ROUTES.DASHBOARD} replace />` | |
| AC3: click "Get Started" → `/register` | PASS | `PublicLayout.tsx` "Get Started" `Link to={ROUTES.REGISTER}`; Hero "Start Free" → `/register` (`HeroSection.tsx` CTA block) | |
| AC4: theme toggle applies light/dark/system and persists | PASS | `uiStore.ts` `persist` middleware, key `360viewer_theme`, `partialize` theme+sidebar; `applyTheme()` toggles `.dark`; `PublicLayout.tsx` toggle button; `App.tsx` `ThemeInitializer` reapplies on load | Cycle: light→dark→system→light |
| Expected: landing loads fast, no auth calls | PASS | HomePage has zero data fetches; router imports it eagerly. `AuthInitializer` (`App.tsx:28-62`) runs `checkAuth()` on every boot, but for anonymous visitors `checkAuth` short-circuits with no network call (`authStore.ts` ~L352-357) | Signed-in users never see the landing (RootRedirect) |
| Expected: demo auto-rotates, pauses on interaction, resumes after 2s idle, respects reduced-motion | PASS | `Demo360Viewer.tsx`: `RESUME_DELAY=2000` (L25), `startAutoRotate` skips when `prefers-reduced-motion` (L40, L52-54), pause/resume via pointerdown/wheel/touchstart (L109-111), `motionQuery` change listener (L112) | Remote panorama from `photo-sphere-viewer-data.netlify.app` — see error #8 |
| Expected: MetaTags sets title/description/keywords | PASS | `MetaTags.tsx:44-130` sets title, description, keywords, robots, OG + twitter tags, canonical | |
| Expected: mobile menu exposes same links, closes on Escape | PASS | `PublicLayout.tsx` mobile menu with `#features/#pricing/#how-it-works` + Sign in/Get Started; Escape listener (L40-50) | |

### Story: 404 page

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: unknown URL renders 404 with "Go Home" and "Go Back" | PASS | `NotFoundPage.tsx:14-33`; router `*` catch-all eagerly imports NotFoundPage (no spinner) | |
| AC2: history > 1 → Go Back navigates back, else `/` | PASS | `NotFoundPage.tsx:7-13` `handleGoBack`: `window.history.length > 1 ? navigate(-1) : navigate(ROUTES.HOME)` | |

---

## 2. Authentication & Account

### Story: Sign in (identifier → password or OTP)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: verified account + correct password → return path + header shows name | NOT-RUN(b) | `LoginPage.tsx` `onSubmitPassword` (L202-208) → `authStore.loginWithPassword` (L200-214) → `supabaseAuth.signInWithEmailPassword/signInWithPassword` → `completeSupabaseSession` (GET `/users/me`) → `navigate(from)`; header name comes from `authStore.user` via DashboardLayout | Code path fully supports |
| AC2: unknown identifier → OTP sent, login completes only after set-password step | NOT-RUN(b) | `LoginPage.tsx` `onSubmitIdentifier` (L165-199): `checkIdentifierStatusSafe` → `next_step=otp`; `setRequiresPasswordSetup(!status.exists || !status.has_password)` (L186-188) → OTP step → mandatory `set-password` step (L210-224, 226-237) | |
| AC3: invalid OTP → inline error, step not advanced | PASS | `authStore.verifyLoginOtp` throws mapped error (`authErrors.ts` `invalid_credentials`/`invalid_grant` → "Invalid code…"); `LoginPage.tsx` `onSubmitOtp` catch sets `localError`, step stays `otp` (L216-224); `otpSchema` (validation.ts) blocks non-numeric/too-short input client-side | Live OTP round trip needs backend |
| AC4: 5xx on identifier-status → "unavailable" message, no OTP sent | PASS | `api/auth.ts` `checkIdentifierStatusSafe` returns `{unavailable:true}` on any transport/5xx error; `LoginPage.tsx` L170-175 sets `IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE` and returns before any OTP call | |
| Expected: errors render inline `role="alert"`; OTP resend 30s cooldown; Google-callback errors render banner; return path validated, default `/dashboard` | PASS | `LoginPage.tsx` alert L90-95; `useResendTimer` (`useResendTimer.ts:25`, RESEND_OTP_SECONDS) gating resend; `callbackErrorMessage` + banner effect L124-128; `isSafeReturnPath`/`safeReturnPath` L33-63 (blocklist login/register/auth-callback, `//`, defaults to dashboard) | |
| Expected: last-used method pre-selected from localStorage | PARTIAL | `LoginPage.tsx` L116-121 pre-selects the **channel** only for email methods (`email_password`/`email_otp`); phone is the hard default and no method-level UI selection exists; hint text shows the last method | Doc overstates "the last-used method is pre-selected" |

### Story: Create account (register)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: unverified identifier + valid inputs → OTP verified → set password → `/dashboard` | NOT-RUN(b) | `RegisterPage.tsx` step flow: `requestEmailOtp/requestOtp` with `shouldCreateUser: true` + `data:{full_name}` (L107-119) → OTP verify establishes session (L151-165) → `supabaseAuth.updatePassword` + `fetchCurrentUser()` → `navigate(ROUTES.DASHBOARD, {replace:true})` (L180-202) | |
| AC2: mismatched passwords → inline error blocks submission | PASS | `RegisterPage.tsx` `onSubmitSetPassword` L174-178: `Passwords do not match.` | |
| AC3: unchecked terms → inline terms error | PASS | `RegisterPage.tsx` L84-93 (`setTermsError`), rendered with `role="alert"` | |
| Expected: full name required; resend 30s cooldown after confirmed send; errors keep current step | PASS | `RegisterPage.tsx` L82-84 (`Full name is required.`); `resendTimer.start()` only after awaited send (L190); step state untouched on catch | |
| **Known gap (confirmed):** registration never checks identifier status; always `shouldCreateUser: true`, so an existing identifier's OTP can be verified and `updatePassword` overwrites that account's password | FAIL (gap confirmed) | `RegisterPage.tsx:107-119` (no `checkIdentifierStatus` call anywhere in the file); OTP verify L151-165; `updatePassword` L185-201. Doc cited `RegisterPage.tsx:112-146` — actual lines 107-119/151-201 | Account-hijack class issue; see Ranked Errors #1 |

### Story: Password reset (forgot password)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: existing identifier → OTP verified → new password → success screen | NOT-RUN(b) | `ForgotPasswordPage.tsx` `onRequestOTP` (L96-128) → `requestPasswordResetEmailOTP/OTP` (`api/auth.ts` `shouldCreateUser:false`) → `verifyPasswordReset*OTP` → `reset` step → `authApi.updatePassword` → `success` step with "Back to sign in" (L58-83) | |
| AC2: wrong OTP → inline error, stays on verify step | PASS | `onVerifyOTP` catch sets `error`, step stays `verify` (L135-146) | Live OTP needs backend |
| Expected: resend with cooldown; errors keep step; success is a dead-end with link to `/login` | PASS | `resendOtp` gated on `resendTimer.isCoolingDown` (L70-87); success screen renders only Link to LOGIN (L63-66) | |
| **Known gap (confirmed):** request step reveals account existence | FAIL (gap confirmed) | `ForgotPasswordPage.tsx:111-115` `if (!status.exists)` → "No account found with this email or phone…" (doc cited :113 — exact) | Account enumeration; see Ranked Errors #2 |

### Story: Google OAuth sign-in & callback

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: staff Google account → lands on stashed path with session | NOT-RUN(b) | `LoginPage.tsx` `onGoogle` (L260-272) `stashOAuthNext(from)`; `AuthCallbackPage.tsx` `consumeOAuthNext` (L38) → `exchangeCodeForSession` (L51) → `getCurrentUser` → staff gate passes → `navigate(safeNext)` (L66) | |
| AC2: non-staff Google account → session cleared, `/login?error=not_staff` | NOT-RUN(b) | `AuthCallbackPage.tsx:54-59`: `!STAFF_ROLES.has(user.role)` → `signOut()` + `clearAuth()` + navigate `?error=not_staff`; `LoginPage.tsx` renders friendly banner (L20-29, 124-128) | `STAFF_ROLES = {agent, admin}` (L18) |
| AC3: callback without `code` → `/login?error=auth` | PASS | `AuthCallbackPage.tsx:45-47` | |
| Expected: return path survives OAuth round trip; double-invoke guarded | PASS | `stashOAuthNext`/`consumeOAuthNext` sessionStorage (`supabaseAuth.ts:96-126`); `handledRef` guard `AuthCallbackPage.tsx:23` | |
| **Known gap (confirmed):** next-path handling fragile in dev StrictMode | FAIL (gap confirmed) | `AuthCallbackPage.tsx:23-38`: `handledRef.current = true` before `consumeOAuthNext` (L38); a re-run after an interrupted first pass would consume/drop the stash | Doc cited `AuthCallbackPage.tsx:38` — exact |

### Story: Session lifecycle & route protection

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: unauthenticated on `/tours` → `/login`, returns to `/tours` after sign-in | NOT-RUN(b) | `ProtectedRoute.tsx:29-33` `Navigate to LOGIN state={{from: location}}`; `LoginPage.tsx` `safeReturnPath` reads `location.state.from` (L54-63) and navigates there after password/OTP/set-password; Google path preserves it via sessionStorage | Round trip needs live backend |
| AC2: expired access token → one refresh attempt before sign-out | PASS | `client.ts:107-151`: `MAX_TOKEN_RETRY_ATTEMPTS = 1` (L9), retry once with `tryRefreshToken`, then `expireSessionIfStillStale` → `supabaseAuth.signOut()` + `notifyAuthExpired()`; covered by `client.test.ts` (19 tests) | |
| AC3: 500 on dashboard call → stays signed in, error state | PASS | `client.ts` 5xx/network retry max 3, no sign-out (L169-179); `authStore.isAuthError` only 401/403/SESSION_EXPIRED (L19-35); `authStore.test.ts` "preserves the current session on transient current-user errors" | |
| Expected: 5xx/network never sign out; expired sessions redirect with `next` | PASS | `App.tsx:37-52` `onAuthExpired` → `/login?next=<path>` with blocklist (login/register/callback); `authStore.fetchCurrentUser`/`checkAuth` preserve session on transient errors | |
| **Known gap (confirmed):** public pages share the authed client — a 401 on a public endpoint triggers refresh → sign-out cascade | FAIL (gap confirmed) | `client.ts:107-151` (401 block applies to every request incl. `/public/tours/:id`); request interceptor attaches Bearer whenever tokens exist (L62-73), so `hadAuthHeader` guard doesn't protect signed-in public viewing; `App.tsx:37-52` then hard-redirects to login | See Ranked Errors #3 |

---

## 3. Public Tour Viewing

### Story: Public tour viewer

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: `?scene=<id>` → that scene renders first | PASS | `PublicTourPage.tsx` initial-scene effect (L160-178): `requestedScene || configuredInitialScene || sortedScenes[0].id`, `sceneExists` validated | |
| AC2: navigation hotspot click → transition to target scene | PASS | `PanoramaViewer.tsx:676-677` and `726-727`: navigation + `target_scene_id` → `onSceneChange(target_scene_id)`; public page wires `onSceneChange={setCurrentScene}` (PublicTourPage.tsx L449-451) | |
| AC3: `?navbar=false` hides thumbnail strip | PASS | `PublicTourPage.tsx` `viewerSettings` (L120-146): `show_navbar = (base.show_navbar ?? true) && navbarParam`; strip gated `showNavbar && sortedScenes.length > 1` (L490) | |
| AC4: custom-HTML hotspot renders in sandboxed iframe with CSP | PASS | `HotspotContentModal.tsx` `SandboxedHtml`: `sanitizeHotspotHtml` + `<meta http-equiv="Content-Security-Policy" content={HOTSPOT_HTML_CSP}>` + `sandbox="allow-popups"` + `referrerPolicy="no-referrer"`; covered by `HotspotContentModal.test.tsx` (2 tests) + `hotspotContent.test.ts` (7) | |
| Expected: loading spinner → "Tour Not Found" / "No rooms available"; SEO meta + JSON-LD; shortcuts guarded against inputs | PASS | Spinner L372-375; not-found L379-387; zero scenes L389-398; `MetaTags` + `VirtualTourStructuredData` L401-427; keyboard handler skips INPUT/TEXTAREA/SELECT/contenteditable L191-198 | JSON-LD `@type` is `ImageGallery` — see Ranked Errors #13 |
| **Known gap (confirmed):** any fetch failure (network/5xx/non-404) shows "Tour Not Found" — errors conflated with 404 | FAIL (gap confirmed) | `PublicTourPage.tsx:379-387` — the only error branch is `if (!tour)`; `isError` from the query is never read (unlike `EmbedTourPage.tsx:372-378,388-399` which distinguishes) | See Ranked Errors #5 |

### Story: Tour likes

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: successful like → heart stays filled | PASS | `PublicTourPage.tsx` `handleLikeToggle` (L340-368): optimistic `setIsLiked(next)`, revert only in `catch`; heart renders `text-red-500`/`fill-current` when liked (L498-504) | |
| AC2: failed like → reverts to unliked | PASS | `catch { setIsLiked(!next) }` (L362-364); `isLiking` guard prevents parallel toggles | |
| Expected: like persists server-side per session | NOT-RUN(b) | `tours.ts` `likePublicTour`/`unlikePublicTour` POST/DELETE `/public/tours/:id/like` with `x-session-id` header | |
| **Known gap (confirmed):** like state never hydrated — `isLiked` starts `false`, no fetch of existing like | FAIL (gap confirmed) | `PublicTourPage.tsx:60` `const [isLiked, setIsLiked] = useState(false)`; no hydration call anywhere; previously liked tour always renders unliked | See Ranked Errors #6 |

### Story: Public analytics tracking

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: tour load → `tour_view` and `session_start` posted | PASS | `usePublicTourTracking.ts`: `tour_view` once per mount via `hasTrackedViewRef` (L49-55); `session_start` on `tourLoaded` (L57-66) | |
| AC2: scene change → `scene_view` for new scene | PASS | `usePublicTourTracking.ts:105-111` effect on `currentSceneId` | |
| AC3: page close → `session_duration` with keepalive | PASS | `usePublicTourTracking.ts:67-103`: `fetch(url, {keepalive: true})` with Authorization header, `sendBeacon` legacy fallback | Failures silent (console.debug) |
| Expected: tracking never blocks rendering; one session id per tab | PASS | `getSessionId()` sessionStorage-backed with fallback (L9-24); all `trackEvent` calls are fire-and-forget | |

---

## 4. Embed & Share

### Story: Share modal (link, QR, social, embed)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: copy link → success toast + check icon | PASS | `ShareModal.tsx` `handleCopyLink` (L72-90): `copyToClipboard` → toast + `setCopiedLink(true)` 2s; failure → error toast | |
| AC2: QR tab renders QR for share URL; PNG + SVG downloads work | PASS | `ShareModal.tsx` auto-generate on open (L58-70), 200px preview; `handleDownloadQR` (L102-116) → `downloadQRCodePNG/SVG` 512px (`qrCode.ts`) | |
| AC3: embed options → iframe includes corresponding query params | PASS | `ShareModal.tsx` embed tab (width/height inputs L203-260); `embedCode.ts` `generateIframeCode` → `buildQueryParams` maps autoplay/navbar/minimal/autohide/fullscreen/vr/rotate/branding/scene (boolean strings `true`/`false`); covered by `embedCode.test.ts` (44 tests) | UI exposes only width/height; other options use defaults |
| Expected: share URL single source via `generateShareUrl`; copy failures surface | PASS | `embedCode.ts` `generateShareUrl`: `${backend}/share/tours/${id}?redirect=${origin}/view/${id}`; used by ShareModal + copy handling above | |
| **Known gap (confirmed):** custom domains fully implemented but wired to no page | FAIL (gap confirmed) | `components/features/CustomDomainSetup.tsx` + `api/customDomains.ts` exist; only imported by its own unit test (`test/user-behaviors/account/custom-domain-setup.test.tsx`), no page/route imports it | Share links always use app origin |

### Story: Embed viewer (iframe + postMessage protocol)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: embed loads → parent receives `ready` with metadata | PASS | `EmbedTourPage.tsx` ready post with title/sceneCount/currentSceneId (both camelCase + snake_case) (L222-248); covered by `EmbedTourPage.test.tsx` (1 test) + `embedMessages.test.ts` (7) | |
| AC2: `goToScene` for existing scene navigates; inbound origin-checked | PASS | `EmbedTourPage.tsx:264-313`: `event.source !== window.parent && event.source !== window` rejected; `goToScene` validates `sortedScenes.some(...)`; `nextScene`/`previousScene`/`toggleFullscreen` handled | |
| AC3: `?minimal=true&autohide=true` → chrome limited to arrows/counter, controls fade after 3s | PASS | `EmbedTourPage.tsx`: `minimalChrome` hides logo (L414-419), floor plans (L421-427), full navbar (L430-491), shows only arrows + compact counter (L493-526); autohide effect (L330-370) hides controls after 3000ms inactivity | |
| AC4: tour fetch error → `error` message posted + error screen | PASS | `EmbedTourPage.tsx:372-378` posts `{type:'error'}` on `tourError`; error screen L388-399 | |
| Expected: watermark respects `branding`; cross-origin post falls back to `*` only when parent origin inaccessible | PASS | `viewerSettings.branding.show_watermark = base && showBranding` (L126-146); `postMessage` try/catch `window.parent.postMessage(..., window.parent.origin)` → catch → `*` (L168-180) | |
| **Known gap (confirmed):** `embed.js` origin param unread | FAIL (gap confirmed) | `public/embed.js` `buildEmbedUrl` appends `origin=<embedding page>` (L90-100) and registers it in `ALLOWED_ORIGINS`, but `EmbedTourPage` never reads an `origin` query param — the param is dead weight | See Ranked Errors #10 |
| **NEW:** zero-scene or missing-tour embed renders "Tour not available" with **no** `error` postMessage | FAIL | `EmbedTourPage.tsx` `!tour || !scenes || scenes.length === 0 || !currentScene` → plain text screen (L400-407); only `tourError` (fetch failure) posts to the parent | Protocol gap: a parent (e.g. Flutter WebView) gets no signal that content failed; see Ranked Errors #12 |

---

## 5. 3D Viewing & Lab

### Story: 3D world viewer

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: tour with mesh URL → canvas viewer renders; errors show fallback link | PASS | `View3DPage.tsx` `SkyboxViewer` (L20-33): `useSkyboxRenderer` status `error` → "Failed to load the 3D world" + `TourFallbackLink` to `/view/:id`; covered by `View3DPage.test.tsx` (5 tests) | |
| AC2: tour without world → "3D world not available" + fallback link | PASS | `View3DPage.tsx:95-103` | |
| Expected: no chrome; loading spinner; legacy `viewer_url` iframe | PASS | Spinner L33-38, L56-61; legacy iframe L75-84 | |
| **Known gap (confirmed):** legacy iframe has no `sandbox`/`referrerpolicy` | FAIL (gap confirmed) | `View3DPage.tsx:78-82`: `<iframe src allow="fullscreen; xr-spatial-tracking" title>` — no sandbox, no referrerpolicy | See Ranked Errors #11 |

### Story: Splat Lab (Gaussian-splat pipeline)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: video → Start Pipeline → job created and uploaded with progress | PARTIAL | `useSplatPipeline.ts` `createAndStart`: `POST /lab/jobs` (with filenames) → per-file `POST /lab/jobs/:id/upload-video?filename=` presigned → `PUT` → `POST /lab/jobs/:id/start` → 3s poll (`lab.ts`); `SplatLabPage.tsx` sets job with `status:'uploading', progress:0` | Upload phase has **no per-file progress** — the progress bar sits at 0% while the video PUTs; button just shows "Starting Pipeline…" spinner; see Ranked Errors #14 |
| AC2: ready job → download splat + SuperSplat links work | PASS | `SplatLabPage.tsx` `isReady` block: `Download splat` (`job.splat_url`, `download` attr) + `Open in SuperSplat` (`job.supersplat_url`, new tab) (L212-260) | |
| AC3: `GPU_REQUIRED` failure → GPU warning banner | PASS | `SplatLabPage.tsx` `isGpuError = job.error_message?.includes('GPU_REQUIRED')` (L175) → `GpuWarningBanner` (L90-125): Luma AI link + disabled "Request GPU Access" with explanatory title | |
| Expected: header stats; delete hover-only; failed stage estimated from progress | PASS | Stats strip (L450-470); hover-only delete (L540-560); `getStageState` estimates failed stage from progress (L31-60) | |

### Story: Dollhouse editor (splat scene composer)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: transformed model → panel values update | PASS | `DollhouseEditorPage.tsx` `handleTransformChange` (L58-64) via TransformControls `onChange`; panel shows live Pos/Rot (L210-240) | |
| AC2: connect mode + floor click → Door/Portal marker + connection in list | PASS | invisible floor mesh in connect mode (L168-183) → `handlePlaceConnection` → yellow Door/Portal Html marker + connections list with Del (L185-200, L250-270) | |
| AC3: Save Tour disabled with explanatory title | PASS | `DollhouseEditorPage.tsx` Save button `disabled` + `title="Not wired up yet — layout persistence is coming in a later pass."` (L86-93) | |
| Expected: in-memory only; dragging disables orbit | PASS | No persistence calls anywhere; `dragging-changed` → `setOrbitEnabled(!e.value)` (L160-167), `OrbitControls enabled={orbitEnabled}` (L203) | |

### Story: Kitchen tour (constrained GS standpoint navigation)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: manifest exists → constrained tour viewer renders | PASS | `KitchenTourPage.tsx` fetch `/splats/kitchen_manifest.json` (L27-44) → `SplatTourViewer` with `/splats/kitchen.splat`; "Advanced free-fly (SuperSplat)" PlayCanvas link (L61-68) | Asset presence is runtime |
| AC2: missing manifest → error alert names missing files | PASS | `KitchenTourPage.tsx:70-76` error branch: "Ensure public/splats/kitchen.splat and kitchen_manifest.json exist" | |

### Story: Local tour harness (dev-only)

| Criteria | Status | Evidence | Notes |
|---|---|---|---|
| AC1: property folder with `tour.json` → scenes render with working hotspots | PASS | `LocalTourPage.tsx` fetch `/seed_properties/:id/tour.json` (L106-113), builds Scene/Hotspot objects (L63-99), renders production `PanoramaViewer` | Runtime asset |
| AC2: `?calibrate=1` → click shows yaw/pitch in badge | PASS | `LocalTourPage.tsx` `handlePositionClick` rounds to 1 decimal (L151-156); calibrate badge renders `calibrate: yaw°, pitch°` (L190-193) | |
| Expected: missing tour.json → error + pointer to generator | PASS | `LocalTourPage.tsx` error branch names the file and `python backend/tools/build_spatial_tour.py` (L163-175) | |
| **Known gap (confirmed):** `/local/:propertyId` registered in the production router | FAIL (gap confirmed) | `router.tsx` registers `ROUTES.LOCAL_TOUR` unconditionally (no env guard); in prod builds the Vite dev middleware doesn't exist so the fetch 404s into the error state | See Ranked Errors #9 |

---

## E2E spec audit (vacuous assertions)

Root cause for the public-viewer file: `testTourId = 'test-tour-id'` is not a UUID and no backend runs under Playwright, so every `/view/:id`, `/embed/:id` load lands in the "Tour Not Found"/"Tour not available" state — the specs were written to pass regardless.

### `e2e/public-viewer.spec.ts` — 19 vacuous assertions

| # | Test (line) | Vacuous assertion | Meaningful assertion |
|---|---|---|---|
| PV1 | "should load the public tour page" (L16-24) | `expect(hasViewer || body.isVisible()).toBe(true)` — body always visible | With a real/fixture tour: expect `canvas` or `[data-testid="panorama-viewer"]` visible. With invalid id: expect `getByRole('heading', {name: 'Tour Not Found'})` |
| PV2 | "should display panorama canvas" (L28-38) | same `hasViewer || body` pattern | Same as PV1 |
| PV3 | "should support mouse drag navigation" (L42-58) | `if (await canvas.isVisible()) {...}` guard — canvas never visible → whole body skipped, test passes | After tour loads, drag and assert viewer yaw changed (expose via `PSV.getPosition()` in `page.evaluate`) or assert no error state |
| PV4 | "should support scroll zoom" (L62-75) | same `if (canvas.isVisible())` guard | Scroll and assert zoom level changed, or at minimum assert canvas remains visible **inside** the branch after asserting a non-error state first |
| PV5 | "should support keyboard navigation" (L79-91) | same guard; only presses arrows, asserts canvas visible | Navigate scenes with N/P and assert the scene badge/counter text changes |
| PV6 | "should display hotspot markers" (L97-104) | `expect(hotspotCount).toBeGreaterThanOrEqual(0)` — always true | With a tour that has hotspots (fixture), expect count > 0 |
| PV7 | "should show hotspot tooltip on hover" (L109-119) | `if (count > 0)` guard + `expect(tooltip.or(page.locator('body')).first()).toBeVisible()` — the known `.or(body)` pattern, always passes | Hover a known navigation hotspot and assert the marker's `aria-label`/tooltip text appears |
| PV8 | "should navigate to linked scene on hotspot click" (L123-135) | `if (count > 0)` guard + `expect(page.locator('body')).toBeVisible()` | Click a navigation hotspot and assert the scene counter/badge changes to the target scene |
| PV9 | "should show info popup on info hotspot click" (L139-152) | guard + `popup.or(page.locator('body')).first()).toBeVisible()` | Click an info hotspot and assert the `HotspotContentModal` dialog (`role="dialog"`) appears with the hotspot title |
| PV10 | "should have fullscreen button" (L158-167) | `if (count > 0)` guard with no fallback assertion | Assert the fullscreen button exists (`aria-label*="fullscreen"`) after tour loads |
| PV11 | "should toggle fullscreen on button click" (L171-181) | guard + `expect(body).toBeVisible()` | Click and assert `document.fullscreenElement` truthy via `page.evaluate` |
| PV12 | "should exit fullscreen on escape key" (L185-190) | only `expect(body).toBeVisible()` after pressing Escape | Enter fullscreen first, press Escape, assert `document.fullscreenElement === null` |
| PV13 | "should support touch drag navigation" (L198-212) | `if (canvas.isVisible())` guard — skipped on fake id | Load a real tour, dispatch touch drag on the canvas, assert no error and viewer responds |
| PV14 | "should support pinch-to-zoom" (L216-217) | `expect(body).toBeVisible()` with comment "verify page loads" | Assert the error state is NOT shown (tour loaded) — that is the only meaningful minimum |
| PV15 | "should have mobile-friendly controls" (L221-227) | `mobileControls.or(page.locator('body')).first()).toBeVisible()` — always passes | Assert the fullscreen/share/info buttons are within the viewport and tappable at 375px |
| PV16 | "should adapt layout for mobile viewport" (L231-245) | `if (viewerContainer.isVisible())` guard — skipped | Assert container width ≤ 375 **unconditionally** after a successful tour load |
| PV17 | "should load embedded tour page" (L251-253) | `expect(page.locator('body')).toBeVisible()` | Assert the embed viewer canvas is visible (not the "Tour not available" text) |
| PV18 | "should respect embed parameters" (L257-265) | `navbar.or(page.locator('body')).first()).toBeVisible()` — always passes | With `?navbar=false` assert the thumbnail strip / scene counter element is NOT visible |
| PV19 | "should start autorotation with autoplay parameter" (L269-275) | `waitForTimeout(1000)` + `expect(body).toBeVisible()` | Evaluate the viewer's current yaw before/after 2s and assert it changed (or assert no reduced-motion) |

### `e2e/landing.spec.ts` — 1 vacuous assertion (+1 soft spot)

| # | Test (line) | Issue | Meaningful assertion |
|---|---|---|---|
| L1 | "should be responsive" (L27-38) | `expect(page.locator('body')).toBeVisible()` at 1280/768/375 viewports — body is always visible; tests nothing | At 375px: hamburger visible + desktop nav hidden; click menu → nav links visible; Escape closes it; assert `document.documentElement.scrollWidth <= window.innerWidth` at each viewport |
| L2 | "should have working navigation links" (L11-24) | `if (!(await loginLink.first().isVisible())) { menuButton… }` guard — conditional fallback; semi-meaningful but the login-link visibility check gates the assertion path and can hide regressions on one viewport class | Assert desktop nav at 1280px and menu-driven nav at 375px as separate explicit steps |

### `e2e/performance.spec.ts` — 1 vacuous assertion (+2 weak)

| # | Test (line) | Issue | Meaningful assertion |
|---|---|---|---|
| P1 | "should have lazy-loaded images where appropriate" (L77-91) | `expect(lazyLoadedCount).toBeGreaterThanOrEqual(0)` — always true; the `imageCount > 3` guard means the landing page (~0 `<img>` tags) skips entirely | Assert specific known images (`img[loading="lazy"]`) in the public viewer thumbnail strip; or drop the guard and assert count > 0 when images exist |
| P2 | "should load landing page within acceptable time" (L8-14) | `loadTime < 5000` around `page.goto` — meaningful but flaky (includes full nav + dev-server compile) | Use `page.goto(..., {waitUntil:'domcontentloaded'})` and measure a stable metric, or assert LCP |
| P3 | "should have proper Open Graph tags" (L33-42) | `totalOgTags >= 1` passes with a single tag | Assert `og:title`, `og:description`, `og:type` each exist with non-empty content |
| P4 | "should not have console errors on page load" (L46-60) | Not vacuous, but the ignore list contains `'404'` which can mask genuine API 404s | Drop `'404'` from the ignore list or narrow to favicon only |

### `e2e/auth.spec.ts` — no vacuous assertions

All 9 tests assert concrete UI (headings, `aria-selected`, `required`, E.164 validation text, terms error, links). Note: "has a link to registration" is satisfied by the `AuthLayout.tsx` footer "Sign up" link, not the login form itself.

### Pattern-adjacent (outside the four audited specs, one line each)

- `e2e/auth.setup.ts:27-31` — `if (page.url().includes('/dashboard') || page.url().includes('/tours'))` early-save guard: if a stale session exists, setup saves storage state **without performing a login**; with the backend down this silently passes.
- `e2e/fixtures/auth.ts` `authenticatedPage` (L44-50) — `waitForURL(...).catch(console.warn)` swallows login failure and hands over an unauthenticated page; downstream specs then run against the login screen without failing.

---

## Ranked errors found

All previously documented known gaps were re-verified against current code and confirmed (each with corrected/confirmed line numbers). New issues found during this pass are marked **NEW**.

| # | Severity | Issue | Evidence | Status |
|---|---|---|---|---|
| 1 | **High (security)** | Registration can overwrite an existing account's password: no identifier-status check, always `shouldCreateUser: true`, and OTP verify + `updatePassword` on an already-existing identifier hijacks that account | `RegisterPage.tsx:107-119` (send OTP), `:151-165` (verify), `:185-201` (updatePassword + navigate dashboard) | Known gap — confirmed (doc cited 112-146; actual 107-201) |
| 2 | High (privacy) | Forgot-password account enumeration: request step reveals whether an identifier has an account | `ForgotPasswordPage.tsx:111-115` ("No account found…") | Known gap — confirmed (:113 exact) |
| 3 | High | Public 401 sign-out cascade: a signed-in user viewing a public tour can be logged out + hard-redirected when any authed request 401s (refresh fails), because public routes share the authed client; `_skipAuthExpiry` only protects `recordLastMethod` | `client.ts:107-151` (401 → `expireSessionIfStillStale` → signOut + `notifyAuthExpired`), request interceptor attaches Bearer unconditionally (L62-73); `App.tsx:37-52` redirects to `/login?next=…` | Known gap — confirmed (doc cited client.ts:89-130; actual block 107-151) |
| 4 | Medium | `GlobalErrorHandler` 401 branch drops the return path: `logout(); window.location.href = ROUTES.LOGIN` with no `next=` (only reachable for non-interceptor 401 rejections, e.g. `_skipAuthExpiry`/no-auth-header cases) | `GlobalErrorHandler.tsx:24-35` | Known gap — confirmed |
| 5 | Medium | PublicTourPage conflates all fetch failures with 404: any network/5xx error renders "Tour Not Found"; `isError` unused, unlike EmbedTourPage which has a distinct error screen + postMessage | `PublicTourPage.tsx:379-387` vs `EmbedTourPage.tsx:372-399` | Known gap — confirmed (doc cited ~382-387; actual 379-387) |
| 6 | Medium (UX) | Like state never hydrated: `isLiked` starts `false` on every load; no API exists to fetch the visitor's existing like, so returning visitors see an unliked heart (and can re-like) | `PublicTourPage.tsx:60`; like flow L340-368 | Known gap — confirmed (:60 exact) |
| 7 | Medium (dev) | AuthCallback next-path fragility: `consumeOAuthNext` runs inside an effect guarded by `handledRef`; under StrictMode double-invoke the sessionStorage stash can be consumed/dropped if the effect re-runs mid-flight | `AuthCallbackPage.tsx:23-38` | Known gap — confirmed (:38 exact) |
| 8 | Medium (UX) | Demo360Viewer CDN blank failure: remote panorama (`photo-sphere-viewer-data.netlify.app`) failure only `console.error`s — the hero renders an empty black box with no fallback/retry | `Demo360Viewer.tsx:113-115` (catch), panorama URL L63 | Known gap — confirmed |
| 9 | Low | `/local/:propertyId` registered in the production router (dev-only harness leaks to prod; always 404s there) | `router.tsx` (LOCAL_TOUR route, no env guard); `LocalTourPage.tsx` error branch | Known gap — confirmed |
| 10 | Low | `embed.js` SDK appends an `origin=` param to the embed URL that `EmbedTourPage` never reads; origin filtering only uses `event.origin` | `public/embed.js` `buildEmbedUrl` (L90-100); no `origin` parse in `EmbedTourPage.tsx` | Known gap — confirmed |
| 11 | Low | View3DPage legacy iframe has no `sandbox`/`referrerpolicy` (only `allow`) | `View3DPage.tsx:75-84` | Known gap — confirmed |
| 12 | Low | **NEW** — Embed zero-scene/missing-tour failure never posted to parent: `!tour || scenes.length === 0` renders "Tour not available" without an `error` postMessage (only fetch errors post). A parent (e.g. Flutter WebView hotspot editor) gets no failure signal | `EmbedTourPage.tsx:400-407` vs error post L372-378 | NEW |
| 13 | Low | **NEW** — JSON-LD mismatch: `VirtualTourStructuredData` emits `@type: "ImageGallery"` (not `VirtualTour`, which the component's own type union allows); PublicTourPage's structured data doesn't describe a virtual tour | `MetaTags.tsx` `VirtualTourStructuredData` → `<StructuredData type="ImageGallery">`; used at `PublicTourPage.tsx:411-420` | NEW |
| 14 | Low | **NEW** — Splat Lab upload phase shows no progress: the Progress bar is fixed at 0% while the video(s) PUT to the presigned URL (`Promise.all` of raw `fetch` PUTs); per-file progress never rendered — doc AC "uploaded with progress" overstates | `useSplatPipeline.ts` `createAndStart` (no progress reporting); `SplatLabPage.tsx` job set with `progress: 0`; `CreateJobForm` submit shows only a spinner label | NEW (doc mismatch) |
| 15 | Low | Footer dead links: Product/Company/Legal/social items are inert `aria-disabled` spans (About, Blog, Careers, Contact, Privacy Policy, Terms of Service, Cookie Policy, API, Twitter, LinkedIn, GitHub) | `PublicLayout.tsx:273-282`, `:299-302`, `:322-325`, `:343-346` | Known gap — confirmed (doc cited 264-312; actual spans above) |
| 16 | Low | Marketing stats inconsistency: Hero "10k+ Tours Created / 80% Time Saved / 95% AI Accuracy" (`HeroSection.tsx`) vs AuthLayout "10K+ Tours Created / 50K+ Active Users / 1M+ Tour Views" vs SocialProofBar "Trusted by 10,000+ real estate professionals" — contradictory claims across the same funnel | `HeroSection.tsx` stats row; `AuthLayout.tsx:60-72`; `SocialProofBar.tsx:37` | Known gap — confirmed |
| 17 | Trivial | Marquee seam: `landing-animate-marquee` translates `-50%` of a flex container whose inter-item `gap-16` (64px) makes half-width ≠ one full set + 6 gaps → ~32px jump at the loop point | `SocialProofBar.tsx` (duplicated logo sets, `gap-16`); `index.css` `@keyframes marquee { to { translateX(-50%) } }` | Known gap — confirmed |
| 18 | Trivial | **NEW** — RegisterPage Google OAuth doesn't stash a return path (LoginPage does via `stashOAuthNext`), so Google signup always lands on `/dashboard` even when the user started from a protected page | `RegisterPage.tsx` `onGoogle` (L193-201) — no stash call vs `LoginPage.tsx:260-272` | NEW |

---

## Status update — 2026-08-01 (post-refactor re-verification)

The table above was compiled against the pre-refactor commit. The 90-file
refactor (tour editor persistence rework, auth hardening, mobile reliability)
fixed several ranked items in the working tree; this pass re-verified each:

| Ranked # | Status now | Evidence (working tree) |
|---|---|---|
| 1 (registration account overwrite) | **FIXED (partially)** — OTP send is gated on `checkIdentifierStatusSafe`; resend path re-checks too. Residual TOCTOU (identifier created between send and verify) needs a backend-side guard; client can't distinguish. | `RegisterPage.tsx:117-123` (gate), `:211-223` (resend re-check), `api/auth.ts:22-46` |
| 2 (forgot-password enumeration) | **FIXED** — generic message regardless of existence | `ForgotPasswordPage.tsx:111-115` |
| 3 (public 401 cascade) | **FIXED** — public paths skip Bearer + `_skipAuthExpiry` | `client.ts:100-106`, `:137-141` |
| 4 (GlobalErrorHandler return path) | **FIXED** — preserves `next=` with auth-page blocklist | `GlobalErrorHandler.tsx:24-38` |
| 5 (PublicTourPage 404 conflation) | **FIXED** — non-404 errors show retryable error screen | `PublicTourPage.tsx:399-412` |
| 6 (like hydration) | **FIXED (client side)** — hydrates from `is_liked`/`like_count` in the public payload; backend must return them | `PublicTourPage.tsx:113-121` |
| 8 (Demo360Viewer CDN fallback) | **FIXED** — `panorama-error` listener + `loadFailed` fallback UI with Retry | `Demo360Viewer.tsx:127-133`, `:162-183` |
| 9 (/local in prod router) | **FIXED** — renders NotFoundPage outside DEV | `router.tsx:320-331` |
| 10 (embed.js origin param unread) | **FIXED** — `parseEmbedOriginParam` validates and uses the param as postMessage targetOrigin + inbound origin gate | `types/embedMessages.ts:79-104`, `EmbedTourPage.tsx:187-207, 334` |
| 11 (View3DPage iframe sandbox) | **FIXED** — sandbox + referrerPolicy added | `View3DPage.tsx:81-86` |
| 12 (embed zero-scene signal) | **FIXED** — posts `tour_error` when content can't render | `EmbedTourPage.tsx:439-454` |
| 13 (JSON-LD `@type`) | **FIXED** — `VirtualTourStructuredData` emits `type="VirtualTour"` | `MetaTags.tsx:228` |
| 18 (Register Google return path) | **FIXED** — stashes return path with auth-page blocklist | `RegisterPage.tsx:237-246` |

Still open (tracked in `docs/FEATURES_AND_USER_FLOWS.md`): #7 (AuthCallback
StrictMode fragility — by design, guarded), #14 (Splat Lab upload progress),
#15/#16/#17 (marketing content decisions).

---

## Report summary

- **Stories verified: 17** (Landing 2, Auth 5, Public viewing 3, Embed & Share 2, 3D & Lab 5)
- **Criteria status counts:** 41 PASS, 1 PARTIAL (Splat Lab upload progress), 0 FAIL-by-implementation, 8 NOT-RUN(b) (needs live backend — all traced code paths support the criterion)
- **All 12 documented known gaps in scope re-verified and confirmed** (line citations corrected where the doc was slightly off)
- **New issues found: 4** (#12 embed failure signal, #13 JSON-LD @type, #14 Splat Lab upload progress, #18 register Google return path)
- **E2E vacuous count: 21** (19 in `public-viewer.spec.ts`, 1 in `landing.spec.ts`, 1 in `performance.spec.ts`) + 2 pattern-adjacent guards (`auth.setup.ts:27-31`, `fixtures/auth.ts` `waitForURL` swallow) and 3 weak-but-not-vacuous assertions (landing L2 guard, performance P2/P3)
- **Unit tests: 9 files / 229 tests — all pass** (embedCode 44, embedMessages 7, hotspotContent 7, client 19, authStore 23, validation 121, EmbedTourPage 1, View3DPage 5, HotspotContentModal 2)
- **Doc-vs-code mismatches flagged:** LoginPage "last method pre-selected" is only channel pre-selection (PARTIAL); Splat Lab "uploaded with progress" overstates upload-phase UI (#14); EmbedTourPage error-vs-"not available" split is a real UX difference from PublicTourPage's conflation (#5 vs #12).

---

# Verification Log — Web: Dashboard, Tours, Editor, Media, Analytics, Settings (Phase 2)

Verified against `docs/FEATURES_AND_USER_FLOWS.md` (web sections 3–7, 11–12) and the code at `web/src`. README-ONLY pass: no code was changed; every issue is logged below.

**Method:** per story, the expected behavior + acceptance criteria in the doc were traced through the actual code (pages, feature components, stores, api clients). Targeted tests were run (`npx vitest run` — see below). Criteria whose outcome is decided by a live backend (real uploads, realtime WebSocket, VR hardware, public-viewer rendering) are marked `NOT-RUN(b)` = "needs backend — static trace only"; the client-side wiring was traced and is cited.

**Test run (2025-07-30, `web/`, vitest 3.2.7):** 12 test files / 67 tests — all passed:
- `src/test/stores/tourEditorStore.test.ts` (30) — undo/redo + draft-mutator semantics pass; the deprecated mutators themselves are dead code in the app (see E-8).
- `src/test/stores/viewerStore.test.ts` (16)
- `src/test/api/toursContract.test.ts` (3)
- `src/test/components/PanoramaViewer.test.tsx` (2)
- `src/test/components/BulkUploader.test.tsx` (2) — preview-URL cleanup
- `src/test/components/HotspotContentModal.test.tsx` (2)
- `src/test/user-behaviors/editor/upload-confirmations.test.tsx` (2)
- `src/test/user-behaviors/editor/scene-analysis.test.tsx` (1)
- `src/test/user-behaviors/editor/floor-plan-editor.test.tsx` (1)
- `src/test/user-behaviors/account/custom-domain-setup.test.tsx` (5)
- `src/test/user-behaviors/viewer/video-player.test.tsx` (2)
- `src/test/pages/ProfilePage.test.tsx` (1) — avatar upload + auth-store hydration

No existing tests cover ToursPage, TourCreatePage, GuidedCapturePage, TourEditPage (the editor), HotspotPanel/HotspotEditorModal mutations, TourSettingsPanel, AITourWizard, TourViewPage, TourAnalyticsPage, MediaLibraryPage, AnalyticsPage, DashboardPage, or the app shell — those are verified by static trace only here.

**Status tallies:** 28 stories, 77 criteria → PASS 55 · PARTIAL 7 · FAIL 3 · NOT-RUN(b) 12. All 20 known gaps from the doc were re-confirmed against code (cited below), plus 4 new findings (E-2, E-4, E-9, E-11).

---

## 3. Dashboard & Tour Management

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Dashboard overview | 4 stat cards + storage bar + views chart + ≤5 recent tours render | PASS | DashboardPage.tsx:28-58 (3 parallel queries), :117-143 (cards), :145-160 (storage cap `Math.min(100, …)`), :162-215 (chart), :217-284 (recent tours, `limit: 5` at :39) | |
| Dashboard overview | Stats error → error card with "Try again" + refetch | PARTIAL | DashboardPage.tsx:63-80 (`isStatsError` early-returns a **full-page** card) | Doc says "scoped error card per widget"; code replaces the entire page (chart + recent tours hidden) until stats recover. Retry works. Doc/code mismatch. |
| Dashboard overview | "Create Tour" → `/tours/create` | PASS | DashboardPage.tsx:86-92 (`Link to ROUTES.TOUR_CREATE`) | |
| Tour list | 300ms debounced search resets pagination | PASS | ToursPage.tsx:36 (`useDebounce(…, 300)`), :52-58 (query key), :62-67 (cursor reset effect) | |
| Tour list | Archive → status `draft`, list refreshes | PASS | ToursPage.tsx:93-101 (`archiveMutation` → `PATCH` `status: archived\|draft`), :102 (`invalidateQueries [TOURS]`) | "Unarchive" label toggles at :332-335. |
| Tour list | Delete confirm → `DELETE /tours/:id` + refresh; cancel = no-op | PASS | ToursPage.tsx:160-174 (`confirm()`), :87-92 (mutation + invalidate) | |
| Tour actions | View Live opens `/view/:id` new tab, published only | PASS | ToursPage.tsx:315-326 (`<a href={/view/${tour.id}} target="_blank">`, rendered only when `status === 'published'`) | |
| Tour actions | Delete accepted → removed; cancelled → nothing | PASS | ToursPage.tsx:160-174, :87-92 | |
| Tour detail & preview | Working 360 preview + 4 stat cards | PARTIAL | TourViewPage.tsx:89-105 (`PanoramaViewer scene={firstScene} hotspots={firstScene.hotspots \|\| []}` — **no** `onHotspotClick`/`onSceneChange`/`onHotspotSelect`); markers render but clicks no-op (PanoramaViewer.tsx:675-680 optional-chained) | Preview hotspots are dead: no click, no navigation (known gap). Panorama itself renders. |
| Tour detail & preview | Draft tour → Share disabled + tooltip | PASS | TourViewPage.tsx:65-85 | |
| Tour detail & preview | Zero scenes → Create Reel disabled + tooltip | PASS | TourViewPage.tsx:86-91 (`disabled={!scenes \|\| scenes.length === 0}`) | |

## 4. Tour Creation (Upload & Guided Capture)

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Create-tour wizard | Valid images → each becomes a scene, tour list refreshes | NOT-RUN(b) | TourCreatePage.tsx:200-219 (`uploadApi.uploadFile` → `addSceneMutation` → `createScene`; `invalidateQueries [TOURS]` at :214-215) | Static trace complete; live upload not exercised. |
| Create-tour wizard | Invalid file type → marked error, not uploaded | PASS | TourCreatePage.tsx:141-158 (`validateImageFile`, status `error` + reason), :233-240 | |
| Create-tour wizard | Edit Info → `PATCH /tours/:id` → back to upload | PASS | TourCreatePage.tsx:100-113 (`updateTourMutation`), :472-474 ("Edit Info" button) | |
| Guided capture | 8 yaws captured → "Continue to review" appears | PASS | GuidedCapturePage.tsx:22 (`YAW_TARGETS_DEG` 0–315), :629-633 (`allYawsDone &&` "Continue to review") | |
| Guided capture | Pipeline → draft tour with 1 scene/frame, editor link works | NOT-RUN(b) | GuidedCapturePage.tsx:331-429 (`updateSession uploading` → per-frame `uploadFile`+`registerFrame` → `completeSession` → `createTour` → `createScene` "Room · yaw°" → `setPhase('done')`) | Static trace complete; needs live backend. Retakes replace same yaw (:290-309); already-uploaded frames skipped on retry (:333-336). |
| Guided capture | Resumed session restores title + camera phase | FAIL | GuidedCapturePage.tsx:184-204 (resume effect restores `title` + `phase('camera')` **only**); frames live in component state :104 and are never reloaded | **E-1** — all captured frames lost on reload of `/tours/capture/:sessionId` (known gap). |

## 5. AI Tour Generation

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| AI tour wizard | ≥1 image → job starts, progress shown | NOT-RUN(b) | AITourWizard.tsx `handleStartGeneration` → `aiApi.generateTour` (api/ai.ts:83-105) → `AIJobStatus`; `canProceed()` gates on `images.length > 0`; combined rejection message + count cap (:48-93) | Static trace complete. |
| AI tour wizard | Job complete → review → "Complete" navigates to editor | PASS | AITourWizard.tsx `handleComplete` → `onComplete` → TourCreatePage.tsx:126-131 (`handleAIComplete` → `navigate(/tours/${tour.id}/edit)`) | |
| AI tour wizard | Job failure → returns to options with error | PASS | AITourWizard.tsx `handleJobError` (`setStep('options')` + error + toast) | |
| AI job status | WebSocket progress; 2s polling fallback | NOT-RUN(b) | AIJobStatus.tsx:139-145 (`useAIJobWebSocket`), :183-201 (polling + 5s connecting grace), :96-113 | Needs live WS/backend. Wifi/WifiOff indicator verified (:246-258). |
| AI job status | Cancel → `POST /ai/jobs/:id/cancel` + `onCancel` fires | PASS | AIJobStatus.tsx:337-344 (`handleCancel` → `aiApi.cancelJob` → `onCancel`) | |
| AI scene analysis | Analysis completes → room type/confidence/quality per scene | NOT-RUN(b) | SceneAnalysis.tsx:103 (`aiApi.analyzeScenes`), results list with confidence/quality; Re-analyze at :234, :403-412 | Static trace complete. |
| AI scene analysis | Apply with titles on → `PATCH /scenes/:id` per scene | PASS | SceneAnalysis.tsx:166-170 (per-scene updates filtered by `applyTitles`/`applyDescriptions`) → TourEditPage.tsx:443-459 (`handleApplySceneAnalysis`) | Apply disabled at :425 when zero selection or both toggles off. |
| AI descriptions | Tone/length → descriptions appear, editable per scene | NOT-RUN(b) | DescriptionGenerator.tsx:71 (`aiApi.generateDescriptions`), inline edit state; Regenerate All :309 | Static trace complete. |
| AI descriptions | Edited description applied → persisted | PASS | DescriptionGenerator.tsx:136-137 (`onApply(editedDescriptions)`) → TourEditPage.tsx:468-479 (`handleApplyDescriptions` → `PATCH /scenes/:id`) | Apply disabled when nothing edited (:419). |
| AI hotspot suggestions | Navigation suggestion applied → hotspot to target scene created | NOT-RUN(b) | HotspotSuggestions.tsx:63 (`aiApi.suggestHotspots`) → TourEditPage.tsx:493-523 (`handleApplyHotspotSuggestions` → `POST /scenes/:sceneId/hotspots`, navigation → `content.kind: 'navigation'` + target) | Static trace complete. |
| AI hotspot suggestions | Deselected suggestion skipped | PASS | HotspotSuggestions.tsx:118 (`onApply(selected)` — only selected suggestions passed) | Apply disabled at :405 with zero selection. |
| 360 reel | Selected scenes → reel job starts | NOT-RUN(b) | ReelGeneratorModal.tsx `handleGenerate` → `aiApi.generateReel` (scene_ids + duration) → `AIJobStatus` | Static trace complete. |
| 360 reel | Done step → preview + Download/Copy work | PASS | ReelGeneratorModal.tsx done step (`VideoPlayer`, `buildDownloadUrl` fl_attachment, `handleCopyLink`) | |

## 6. Tour Editing (Scenes, Hotspots, Settings, Branding, Floor Plans)

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Editor shell | Unsaved changes → blocker dialog Stay/Leave | PASS | TourEditPage.tsx:159-166 (`useBlocker`), :1124-1140 (blocked dialog) | |
| Editor shell | Zero scenes → Publish disabled with reason | PASS | TourEditPage.tsx:564-569 (`publishDisabledReason`), tooltip + `disabled` :631-638 | |
| Editor shell | Save → toast → Unsaved Changes badge disappears | PASS | TourEditPage.tsx:196-202 (`markAsSaved()` on success), badge :617 | |
| Scene management | Upload → each becomes a scene, list refreshes | FAIL | ScenePanel.tsx:271 (upload `invalidateQueries [SCENES, tourId]` **only**) | **E-1 core** — the panel is fed from the stale store copy (TourEditPage.tsx:946 `scenes={currentTour?.scenes \|\| []}`); new scenes appear only after full reload. |
| Scene management | Drag reorder persists + panel shows new order | FAIL | ScenePanel.tsx:231-237 (optimistic `setQueryData` writes the **query cache only**; panel never reads it) + :204-214 | Panel shows old order until reload (store never re-seeded). |
| Scene management | Delete selected scene → selection moves to next | PARTIAL | ScenePanel.tsx:301-304 (`onSceneSelect(remainingScenes[0]?.id \|\| null)`) | Selection moves, but the deleted card stays visible in the stale list (and is re-selectable → broken viewer scene). |
| Hotspot management | Placement mode → panorama click opens editor pre-positioned | PASS | TourEditPage.tsx:344-352 (`handlePositionClick`), :953-963 (placement UI), `h` toggle :247-251 | |
| Hotspot management | Navigation hotspot without target → inline error blocks save | PASS | HotspotEditorModal.tsx:107-137 (`getValidationError`), :582-586 (inline error), :683-686 (save disabled) | |
| Hotspot management | Link hotspot with non-allowlisted protocol blocked | PASS | HotspotEditorModal.tsx:139-145 (`isSafeLinkUrl` http/https/mailto/tel) | |
| Hotspot management | Drag released → position persists via `PUT /hotspots/:id/position` | PARTIAL | TourEditPage.tsx:369-379 (`handleHotspotDrag` → `updateHotspotPosition` + toast) | PUT is issued and toasts, but the viewer marker reads `currentScene.hotspots` (store, :958) — marker does not move until reload. |
| Panorama viewer | `enable_vr` → gyro/stereo available where supported | NOT-RUN(b) | PanoramaViewer.tsx (GyroscopePlugin/StereoPlugin gated on `tourSettings.enable_vr`) | Needs hardware/backend; static wiring verified. |
| Panorama viewer | Invalid hotspot color → fallback used | PASS | PanoramaViewer.tsx:56-58 (`safeColor`), applied :565-650 | |
| Panorama viewer | Scene change mid-load → latest wins, no abort error | PASS | PanoramaViewer.tsx:437-485 (serialized `setPanorama` queue; retry state :112, :366) | |
| Tour settings | Visibility unlisted → `PATCH /tours/:id` persists | PASS | TourSettingsPanel.tsx `handleSave` → TourEditPage.tsx:313-334 (`handleSettingsSave` → `updateTour` PATCH) | Static trace; live persist is NOT-RUN(b). |
| Tour settings | Auto-rotate speed 2 → public viewer rotates at that speed | NOT-RUN(b) | TourSettingsPanel.tsx viewer tab (auto_rotate + 0.1–5 slider) → settings in PATCH payload | Needs live public tour. |
| Tour settings | Copy embed → "Copied!" + clipboard | PASS | TourSettingsPanel.tsx `handleCopyEmbed` → `copyToClipboard` + 2s "Copied!" | |
| Tour branding | Logo upload success → logo URL saved | PASS | BrandingPanel.tsx:171-184 (upload `folder: 'branding'`; `updateSetting('logo_url', public_url)` only on success), :124-127, :233-245 (failed upload blocks save) | |
| Tour branding | Theme preset → public viewer uses primary color | NOT-RUN(b) | BrandingPanel.tsx:219-225 (`handleApplyPreset`) → settings merged in `handleBrandingSave` (TourEditPage.tsx:393-408) | Needs live public tour. |
| Tour branding | Oversized logo → inline error, nothing persists | PASS | BrandingPanel.tsx:103 (`MAX_LOGO_SIZE_BYTES` 2MB), :161-167 | |
| Floor plans | Viewer clicks marker → navigates to scene | NOT-RUN(b) | FloorPlanOverlay.tsx:75 (`onSceneChange(marker.scene_id)`), :171-175 (marker onClick) | Static trace complete. |
| Floor plans | Multi-floor arrows change floor + counter | NOT-RUN(b) | FloorPlanOverlay.tsx:213-230 (up/down + "Floor N" counter) | Static trace complete. |
| Floor plans | Marker placement → saved in tour settings | PASS | FloorPlanEditor.tsx:162-191 (marker x/y %), :224 (`onSave(localFloorPlans)`) → TourEditPage.tsx:410-420 (`handleFloorPlansSave` → `settings.floor_plans`) | |
| Publish flow | Draft + scenes + saved → Publish → badge flips to published | PARTIAL | TourEditPage.tsx:267-272 (`publishMutation` invalidates `[TOUR, id]` **only**) | Badge/button read `currentTour?.status` (store, :614-616) — server is updated but the toolbar still shows `draft` and the Publish button until reload (**E-2**). |
| Publish flow | Unpublish → status `draft`, public page unreachable | PARTIAL | TourEditPage.tsx:279-285 (invalidate `[TOUR, id]` only) | Same stale-store symptom as above; public-page reachability is backend (NOT-RUN(b)). |
| AI apply flows | Accepted analysis → `PATCH /scenes/:id` per scene | PASS | TourEditPage.tsx:443-459 (`handleApplySceneAnalysis` — client-side fan-out; `aiApi.applySceneAnalysis` never called, api/ai.ts:218-226) | |
| AI apply flows | Partial failure → error toast, successful updates persist | PARTIAL | TourEditPage.tsx:449-458 (`Promise.all`; catch toasts error but **skips** `invalidateQueries` in `.then`) | Successful updates persist server-side but the UI never refreshes on partial failure. |
| Collaboration | Valid email invite → collaborator appears | PASS | TourEditPage.tsx:706-725 (`inviteCollaborator` → toast; fetch on popover open :692-697) | Static trace; list refresh needs backend. |
| Collaboration | Owner cannot be removed | PASS | TourEditPage.tsx:749-751 (`c.role !== 'owner'` gates remove button) | |
| Collaboration | Activities grouped by date | PASS | ActivityFeed.tsx:117-124 (grouped by `getLocalDateKey`), :114-115 (action filter) | |

## 7. Media Library

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Media library | Files render with name/size/type | PASS | MediaLibraryPage.tsx:46-54 (query), grid :290-307, list :344-352 | |
| Media library | Bulk delete confirmed → deleted + list refreshes + selection cleared | PASS | MediaLibraryPage.tsx:75-84 (`bulkDeleteMutation`), :86-93 (`onSettled` invalidate + `clearSelection`), :129-145 (confirm) | Uses batch `deleteMediaFiles` (api/upload.ts:84-90, per-file DELETE with partial-failure report). |
| Media library | Video preview → inline player with controls | PASS | MediaLibraryPage.tsx:418-420 (`<video controls>`) | |
| Media library | Search/filter reset pagination + selection | PASS | MediaLibraryPage.tsx:56-64 (`resetToFirstPage` clears cursor + selection) | **E-10** — no debounce: every keystroke fires a request (known gap). |

## 11. Analytics

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Per-tour analytics | Date range change → analytics + heatmap refetch | PASS | TourAnalyticsPage.tsx:60-67 (analytics query key incl. dates), :96-106 (heatmap key incl. dates) | |
| Per-tour analytics | Export CSV → file downloads + success toast | PASS | TourAnalyticsPage.tsx:179-187 (`downloadAnalyticsCSV` + toast) | |
| Per-tour analytics | Heatmap dropdown → scatter reflects that scene | PASS | TourAnalyticsPage.tsx:96-106 (heatmap query key includes `heatmapSceneId`), dropdown :459-475 | **E-5** — heatmap also fires on mount (`enabled: !!id`, no scene gate); `StatCard` `change`/`changeLabel` props dead (no call site passes them). |
| Cross-tour analytics | Published tours load → first tour's analytics + comparison table | PASS | AnalyticsPage.tsx:35-42 (`getTours({limit:50, status:'published'})`), :76-84 (auto-select first), comparison table :316-362 | |
| Cross-tour analytics | Row click → detail + export target update | PASS | AnalyticsPage.tsx:363-381 (`TourRow` onSelect), Export CSV :218-224 | |

## 12. Profile & Settings

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Profile | Valid image ≤2MB → avatar updates + toast | PASS | ProfilePage.tsx:47-72; test `src/test/pages/ProfilePage.test.tsx` (avatar upload stores `profile_image_url`) | |
| Profile | Oversized image → error toast, nothing changes | PASS | ProfilePage.tsx:59-63 (`MAX_PROFILE_IMAGE_SIZE_BYTES` 2MB) | |
| Profile | Dirty form save → `PUT /users/me` + form resets | PASS | ProfilePage.tsx:28-45 (`updateMutation` onSuccess `reset(...)`), :144-146 (`disabled={!isDirty}`) | |
| Settings | Theme applies app-wide + persists | PASS | SettingsPage.tsx:130-150; `useUIStore` persist (stores/uiStore.ts) — covered by `src/test/stores/uiStore.test.ts` | |
| Settings | Notification toggle → `PUT /users/me` + "saving" status | PASS | SettingsPage.tsx:51-69 (optimistic + revert on error), :195-197 (`role="status"` saving label) | |
| Settings | Mismatched passwords → error toast blocks update | PASS | SettingsPage.tsx:92-100 | |
| Settings | Correct current password → success toast + form clears | PASS | SettingsPage.tsx:79-88 (`reset()` on success) | Static trace; backend auth is NOT-RUN(b). |
| App shell | Logout → session ends → `/login` | PASS | Header.tsx user menu → `authStore.logout()` (stores/authStore.ts) | |
| App shell | Collapsed sidebar → rail expands, labels return | PASS | Sidebar.tsx collapse rail (uiStore `sidebarCollapsed`) | |
| App shell | New Tour → `/tours/create` | PASS | Header.tsx:79 (`navigate(ROUTES.TOUR_CREATE)`) | |

---

## Critical path verification — editor store staleness (per-mutation trace)

**Question:** after each mutation type, does the editor UI (viewer markers, ScenePanel list, HotspotPanel list, scene-delete recovery) reflect the change **without a full page reload?**

**Answer: NO — for all 8 mutation types.** The editor UI is driven entirely by `useTourEditorStore.currentTour` (TourEditPage.tsx:147-148, :617 scene count, :946 ScenePanel `scenes` prop, :958/:1052/:1107 viewer `hotspots` prop, :1053/:1108 HotspotPanel props). The store is seeded once by the init guard and never re-synced after any mutation:

- **Store-init guard** — TourEditPage.tsx:536-550: `if (tour && scenes && tour.id === id) { const currentTour = useTourEditorStore.getState().currentTour; if (!currentTour || currentTour.id !== tour.id) { setCurrentTour({ ...tour, scenes }); } }`. Query refetches after invalidations hit this guard and are discarded because `currentTour.id === tour.id`.
- **Hotspot create** — HotspotEditorModal.tsx:281-295: `onSuccess` only `invalidateQueries([SCENES])` + toast + close. No store update.
- **Hotspot update** — HotspotEditorModal.tsx:297-308: same pattern.
- **Hotspot delete** — HotspotPanel.tsx:46-53: `invalidateQueries([SCENES])` + `selectHotspot(null)` + toast. No store update.
- **Scene add** — ScenePanel.tsx:271: `invalidateQueries([SCENES, tourId])` after `uploadSceneFiles`. No store update.
- **Scene delete** — ScenePanel.tsx:190-198 (`deleteMutation` onSuccess invalidates `[SCENES, tourId]`); selection move at :301-304 uses the stale prop list. No store update.
- **Scene reorder** — ScenePanel.tsx:231-237: optimistic `setQueryData` writes the **query cache** (unread by the panel); `reorderMutation` invalidates the cache. No store update.
- **Drag-to-reposition** — TourEditPage.tsx:369-379 (`handleHotspotDrag` → `PUT /hotspots/:id/position` → invalidate `[SCENES, id]` → toast). No store update.
- **AI applies** — TourEditPage.tsx:443-459 (scene analysis), :468-479 (descriptions), :493-523 (hotspots): PATCH/POST fan-out → `invalidateQueries([SCENES, id])` → toast. No store update.
- **Publish/Unpublish** — TourEditPage.tsx:267-272 / :279-285: invalidate `[TOUR, id]` only; badge/button read `currentTour?.status` (:617-618) → stale until reload.
- **Scene-delete recovery effect** — TourEditPage.tsx:552-562: `if (!sceneList.some(s => s.id === currentSceneId)) setCurrentScene(sceneList[0]?.id ?? null)` — reads the **stale** `currentTour.scenes`, so it can never detect a deletion; it only fires for selections that were never in the list.

The store even ships ready-made mutators for this (`addSceneDraft`/`updateSceneDraft`/`removeSceneDraft`/`reorderScenes`/`addHotspotDraft`/`updateHotspotDraft`/`removeHotspotDraft`, tourEditorStore.ts:41-74, 186-320) but they are marked `@deprecated` and **never called** from any component or page (verified by grep) — the doc's known gap is exact.

---

## Ranked errors found

Ranked by user impact × likelihood. All 20 known gaps from the doc are confirmed; E-1..E-4, E-9, E-11 add new file:line evidence or new symptoms.

1. **CRITICAL — Editor stale store: no scene/hotspot mutation reflects in the editor UI without a full reload (E-1, known gap, now fully traced).** Every mutation type (hotspot create/update/delete, scene add/delete/reorder, drag, AI applies) only invalidates TanStack queries while the store copy driving the UI stays frozen: guard TourEditPage.tsx:536-550; mutation onSuccess sites HotspotEditorModal.tsx:284-295/300-308, HotspotPanel.tsx:47, ScenePanel.tsx:193/207/271, TourEditPage.tsx:374/454/475/517. Consequences: deleted scenes remain selectable (broken viewer), new scenes invisible, reorder ignored, markers don't move after drag, AI-applied hotspots invisible. Scene-delete recovery effect (TourEditPage.tsx:552-562) is dead in practice because it reads the stale list.
2. **HIGH — Publish/Unpublish toolbar state goes stale (E-2, new symptom of E-1).** `publishMutation`/`unpublishMutation` only invalidate `[TOUR, id]` (TourEditPage.tsx:267-272, 279-285); the badge and Publish/Unpublish button read `currentTour?.status` from the store (:614-616), so after publishing the toolbar still shows "draft" + Publish until reload — the exact moment the user most needs feedback.
3. **HIGH — GuidedCapturePage: all captured frames lost on session reload (E-3, known gap).** Frames are component state (GuidedCapturePage.tsx:104); the resume effect (:184-204) restores only title + camera phase. A refresh mid-capture (mobile Safari tabs are notorious) silently discards every photo.
4. **HIGH — TourCreatePage: failed uploads can't be retried and "Continue to Editor" permits a zero-scene tour (E-4, known gap, lines pinned).** Errored files are terminal (`status: 'error'`); "Upload N Files" filters only `pending` (TourCreatePage.tsx:185); "Continue to Editor" renders whenever `!isUploading && pendingCount === 0` (:546-548), which is true when **all** files failed. No retry affordance exists.
5. **MEDIUM-HIGH — AITourWizard close orphans the backend job (E-5, known gap).** `handleClose` (AITourWizard.tsx) clears local state and `setJobId(null)` but never calls `aiApi.cancelJob`; X/overlay/step-1 Cancel during processing leaves the job running server-side with no UI to find it.
6. **MEDIUM — Partial AI-apply failure skips the UI refresh (E-6, new).** `handleApplySceneAnalysis`/`handleApplyDescriptions`/`handleApplyHotspotSuggestions` (TourEditPage.tsx:449-458, 473-482, 506-520) put `invalidateQueries` only in `.then`; on any single failure the catch toasts an error and the successful updates never refetch → UI shows stale data even though some updates persisted.
7. **MEDIUM — ToursPage mutations are silent on success (E-7, known gap).** delete/duplicate/archive `onSuccess` only invalidate `[TOURS]` (ToursPage.tsx:87-103); only errors toast. Duplicating a tour gives zero feedback and no link to the copy.
8. **MEDIUM — TourAnalyticsPage: heatmap fires on mount; StatCard has dead props (E-8, known gap).** Heatmap query `enabled: !!id` (TourAnalyticsPage.tsx:96-106) issues an all-scenes heatmap request before any selection; `StatCard`'s `change`/`changeLabel` props (interface :38-44) are never passed by any of the 4 call sites (:310-329).
9. **MEDIUM — HotspotEditorModal disables Save without a visible reason (E-9, known gap).** Save button `disabled={!canSave}` (HotspotEditorModal.tsx:683-686) while the only error text renders inside the Content tab (:582-586) — on the Appearance or Position tabs the button is silently dead (aria-describedby points at a hidden element).
10. **LOW-MEDIUM — TourSettingsPanel Cancel does not discard edits (E-10, known gap).** Local state syncs only on `[tour]` change (TourSettingsPanel.tsx:98-103); Cancel just closes (:683), so reopening shows stale unpersisted edits.
11. **LOW — TourViewPage preview hotspots are dead (E-11, known gap).** Preview passes no click handlers (TourViewPage.tsx:89-105); marker clicks no-op (PanoramaViewer.tsx:675-680) — users cannot preview navigation, only pan.
12. **LOW — Dashboard stats failure hides the whole page (E-12, doc mismatch).** Doc promises a scoped error card; DashboardPage.tsx:63-80 early-returns a full-page card, dropping the chart and recent tours widgets even though they have their own retry states.
13. **LOW — MediaLibrary search has no debounce (E-13, known gap).** `searchQuery` is raw in the query key (MediaLibraryPage.tsx:46-54); every keystroke issues a request.
14. **LOW — Reel "Copy link" gives no toast (E-14, known gap).** ReelGeneratorModal `handleCopyLink` only flips button text; no success/error toast (contrast ShareModal's copy, which toasts).
15. **LOW — Dead code confirmed client-side (known gap).** Floor-plan CRUD API (`toursApi.getFloorPlans`…`deleteFloorPlan`, tours.ts:295-338) unused; `aiApi.applySceneAnalysis`/`applyHotspotSuggestions` (ai.ts:218-241) never called (apply is client-side fan-out, TourEditPage.tsx:443-523); deprecated store draft mutators (tourEditorStore.ts:41-74) never called; `CustomDomainSetup` (wired to no page) and `VideoUploader` (no page) exported only from the features barrel (components/features/index.ts:11,13); header search decorative (Header.tsx:67-70, no handler) + Notifications (Header.tsx:95) and Help & Support / Feedback (Sidebar.tsx:143) hard-disabled.
16. **LOW — Upload orphaning on createScene failure (known gap).** TourCreatePage.tsx:200-208: `uploadFile` succeeds (object lands in Media Library) then `createScene` can fail → file marked error, uploaded object orphaned server-side; no cleanup call.
17. **OBSERVATION — `HotspotPanel` delete invalidates `[SCENES]` without the tour id (HotspotPanel.tsx:47).** Works via prefix matching but also invalidates scenes queries for every other tour page; harmless today, worth id-scoping for consistency.

---

## Doc-vs-code mismatches (doc written by another agent)

- Dashboard "scoped error card per widget" vs full-page early return (DashboardPage.tsx:63-80) — see E-12.
- Media Library "per-file `DELETE /upload/media/:id`, partial failures reported" — code uses batch `uploadApi.deleteMediaFiles` (MediaLibraryPage.tsx:75-93, upload.ts:84-90) which internally does per-file deletes and reports `failed[]`; behavior matches intent, API shape differs from the doc's wording.
- "Tour detail & preview … a working 360 preview" implies interactive preview; actual preview hotspots are dead (E-11).
- All other expected behaviors matched the code as written (including the known gaps, which the doc already flags accurately).

---

# Verification Log — Mobile: Auth, Assets, Capture, Stitch, Queue, Settings (Phase 2)

Method: read-only static trace of `mobile/app/lib` against the user stories in `docs/FEATURES_AND_USER_FLOWS.md` (mobile sections 1–5, 6.1, 12), plus the targeted test run below. No code changes made. Criteria needing a device/backend (camera, Supabase, `api.360ghar.com`, Cloudinary) are marked **NOT-RUN(b)** = needs device/backend — static trace only. Tests run (all 27 passed):

```
cd mobile/app && flutter test test/upload_queue_test.dart test/capture_controller_test.dart test/local_store_test.dart test/orientation_engine_test.dart test/capture_targets_test.dart test/stitcher_test.dart
→ 00:09 +27: All tests passed!
```

Status legend: **PASS** (verified in code/tests, static) · **PARTIAL** (code supports the happy path but a covered failure case violates the criterion) · **FAIL** (code contradicts the criterion) · **NOT-RUN(b)** (needs device/backend; static trace only).

---

## 1. Authentication & Session — Story: "Sign in / sign up (email, Google, Apple) with session restore"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Auth | Missing `SUPABASE_URL`/`SUPABASE_ANON_KEY` → hard failure screen with setup instructions at launch | PASS | `main.dart:25-27`, `_MissingEnvApp` `main.dart:137-155` | Fails at startup, not at first sign-in |
| Auth | Route guard: unauth → `/signin`; signed-in on `/signin`/`/splash` → `/`; no bounce while restoring | PASS | `core/router.dart:66-76` (`redirect`), `restoring` flag `router.dart:45-48,71-73` | Splash parking prevents flash |
| Auth | Auth-stream errors keep the last known user (no sign-out on dropped connection) | PASS | `router.dart:32-38` (`onError` sets `restoring=false`, keeps `currentUser`) | |
| Auth | Provider buttons disabled while busy; spinner on submit | PASS | `sign_in_screen.dart:33,113,150,157` (`_busy ? null : …`) | |
| Auth | AC1: fresh install → `/signin`; persisted session → `/` without flashing `/signin` | NOT-RUN(b) | `router.dart:66-76`; `AuthNotifier` `router.dart:24-43` | Static trace supports it; needs real Supabase session to run end-to-end |
| Auth | AC2: wrong credentials → "Wrong email or password." and stays on `/signin` | PASS | `sign_in_screen.dart:49-61` (`_friendly`: `Invalid login credentials` → message at :52) | Message mapping is code-verified; depends on Supabase error string |
| Auth | AC3: sign-up — confirmed accounts reach asset list; unconfirmed get "Check your inbox to confirm your email." | PARTIAL | `supabase_auth_repository.dart:50-57` throws only when `res.user == null` | See error #9 — with email confirmation on, supabase-dart returns a non-null unconfirmed user (no session), so the inbox message may be unreachable and the router silently parks the user on `/signin` (no message at all) |
| Auth | AC4: Google sign-in — iOS client id fetched from `GET /auth/config` at runtime; missing id → explanatory error | PASS | `supabase_auth_repository.dart:63-79` (`_initGoogle`, throws "Google sign-in isn't available…" :76-79); `backend_api.dart:187-192` (`getAuthConfig`) | Actual Google/Apple sign-in is NOT-RUN(b) |
| Auth | AC5: sign-out — confirm dialog, session dropped, lands on `/signin` | PASS | `asset_list_screen.dart:103-130` (dialog :106-121, `signOut` :124); router redirect `router.dart:75` | |

## 2. Asset Library (List) — Story: "I want to see all my scans with their processing state"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| List | Only owner's assets, newest first, live updates | PASS | `local_asset_repository.dart:31-37` (`watchAssets` filters by `ownerId`, sorts `createdAt` desc); `asset_providers.dart:16-26` (`assetTickProvider`) | Stream re-emits on every `LocalStore` write |
| List | Status badge when not `ready`; colors capturing=dim, stitching/pendingCloudStitch/processing3d=accent, failed=danger | PASS | `asset_list_screen.dart:235-247` (`_StatusBadge`); badge rendered only when `status != ready` (:235) | |
| List | Thumbnail or placeholder, name, relative date | PASS | `asset_list_screen.dart:171-214` (`_AssetCard`), `_relativeDate` :261-269 | |
| List | Pull-to-refresh; load error → "Could not load your scans." + Retry | PASS | `asset_list_screen.dart:69-78` (error state), :95 (`RefreshIndicator` → `ref.refresh(provider.future)`) | Wrong-shape JSON file never reaches this error state — see error #8 |
| List | Empty state explains flow | PASS | `asset_list_screen.dart:140-152` (`_EmptyState`) | |
| List | App bar Settings / Sign out; FAB "Scan a room" → `/capture` | PASS | `asset_list_screen.dart:36-52` | |
| List | AC1: two scans newest-first with correct badges | PASS | `local_asset_repository.dart:31-37`; `asset_list_screen.dart:235-247` | Covered partially by `local_store_test.dart` "watchAssets filters by owner and sorts newest first" |
| List | AC2: status change updates the card without interaction | PASS | `asset_list_screen.dart:22` (`ref.watch(provider)`); queue writes → `LocalStore.watch` re-emit (`local_store.dart:87-93`) | |
| List | AC3: tap card → `/asset/:id` | PASS | `asset_list_screen.dart:170-172` | |
| List | AC4: sign-out from app bar after confirmation | PASS | `asset_list_screen.dart:103-130` | |

## 3. Asset Library (Detail) — Story: "One screen that tells me the state of a scan and lets me view, share, extend, or delete it"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Detail | Hero panorama preview + status line | PASS | `asset_detail_screen.dart:38-56,137-147` (`_statusLine`) | |
| Detail | Action gating: View 360°/Share/Generate 3D need `ready && remoteTourId`; Rooms/Floor plan/Analytics need `remoteTourId`; disabled hint "Available after upload completes" | PASS | `asset_detail_screen.dart:88-126` (`enabled: ready && hasRemote` :89,96,110; `enabled: hasRemote` :103,117,124); `_Action` disabled hint :190-196 | "View 3D world" label swap when `model3dUrl != null` :110 |
| Detail | AC1: `failed` asset shows Retry upload; tap → status `stitching` + enqueue; failure reverts + "Could not retry the upload." | PASS | `asset_detail_screen.dart:78-86` (button), `_retryUpload` :149-168; reset of failed job in `upload_queue.dart:74-79` | Retry re-runs upload only — dead end for stitch failures, see focus (a) |
| Detail | AC2: all rows disabled with upload hint while `remoteTourId == null` | PASS | `asset_detail_screen.dart:88-126` | |
| Detail | AC3: delete — confirm dialog (Cancel/Delete), removes card, returns to `/` | PASS | `asset_detail_screen.dart:171-204`; `local_asset_repository.deleteAsset` `local_asset_repository.dart:58-106` | Deletes assets + rooms + queue jobs + local files + best-effort `DELETE /tours/:id` |

## 4. Guided 360° Capture — Story: "Guided through a complete room capture in under a minute"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Capture | Camera permission; denied → "Camera access is required to scan a room." + Open Settings | PASS | `capture_screen.dart:102-106,137-145` (`_MessageScaffold`, `openAppSettings`) | Permission dialog itself NOT-RUN(b) |
| Capture | Back camera at 1080p (`ResolutionPreset.high`), session dir under `Documents/captures/<ts>` | PASS | `capture_controller.dart:124-139` (`ResolutionPreset.high` :131, session dir :134) | |
| Capture | Orientation engine ~30 Hz, yaw zeroed at start, low-pass accel+mag | PASS | `orientation_engine.dart:44-76` (`start`, `zero`), :119-126 (`Timer.periodic` 33 ms); tests `orientation_engine_test.dart` (4 fusion tests) | |
| Capture | Overlay: target dot, reticle, ghost dots, edge arrow; text instructions incl. roll > 15° | PASS | `target_overlay.dart:14-107` (painter, ghosts :93-102), `instructionFor` :111; `capture_screen.dart:135,150` | Roll text guidance verified; roll value from `orientation_engine.dart:164-166` |
| Capture | 5° alignment + ±2° stability + 400 ms dwell → auto-capture | PASS | `capture_controller.dart:165-196` (`_onOrientation` stability window :170-175, dwell :192-196); `capture_targets.dart:76-88` (`kAlignToleranceDeg=5`, `kStableToleranceDeg=2`, `kDwell=400ms`) | |
| Capture | Manual shutter + Skip always available; haptic per saved frame | PASS | `capture_screen.dart:277-306` (shutter `onTap: controller.captureFrame` :282, Skip :300); haptic via `ref.listen` frame-count diff `capture_screen.dart:116-122` | |
| Capture | Exposure locked after first frame (best-effort); shutter pose read before `takePicture()` | PASS | `capture_controller.dart:215-228` (exposure lock :216, pose snapshot :222-224 before `takePicture` :227) | |
| Capture | 16th target with ≥4 frames → review sheet; <4 → "Need N more shots" | PASS | `capture_controller.dart:231-251` (review :239-243, `needMoreShots` :245-250); tests `capture_controller_test.dart` "skip on last target with too few frames sets needMoreShots" / "…with >= 4 frames goes to review" | |
| Capture | AC1: 16 targets → review with 16 thumbnails | PASS | `capture_targets_test.dart` "16 targets: 8 on the horizon, 4 up, 4 down"; review strip `capture_screen.dart:359-374` | Thumbnails from saved frames |
| Capture | AC2: skipping all still finishes with ≥4; <4 demands more | PASS | `capture_controller.dart:260-286` (`skipTarget`), tests above | |
| Capture | AC3: manual shutter at any time increments frame count | PASS | `capture_screen.dart:282`; `capture_controller.dart:207-258` (`captureFrame`) | |
| Capture | AC4: Save creates local asset ("Untitled room" fallback) with `status: stitching`, returns to `/` | PASS | `capture_controller.dart:292-331` (`saveScan` :298-331, fallback :303); `capture_screen.dart:388-396` (`context.go('/')` :394) | Stitch runs `unawaited` (:330) |
| Capture | AC5: backgrounding pauses camera+sensors; resume re-initializes | PASS | `capture_screen.dart:74-92` (`didChangeAppLifecycleState`); `capture_controller.dart:98-107` (`pauseCamera`) | Device NOT-RUN(b) |

## 5. Add a room to an existing tour (capture-in-asset mode) — Story: "Add extra rooms so one property becomes a walkable multi-room tour"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Add-room | `/capture?assetId=` → same guided flow → "Name this room" → Save creates `Room` (uuid, `remoteSceneId` null), stitches in background, `enqueueRoom`, navigates to room list | PASS | `router.dart:78-83` (query param); `capture_controller.dart:304-315` (`saveScan` room branch), `_stitchRoomAndUpload` :360-382; `capture_screen.dart:396-399` (`context.go('/asset/$intoAssetId/rooms')`) | |
| Add-room | AC1: saving a room adds a tile and eventually shows "Uploaded" | PARTIAL | Tile: `room_list_screen.dart:31-33,118`; "Uploaded" only when `remoteSceneId != null` `room_list_screen.dart:96,118` | Failure case is invisible forever — focus (g): `_stitchRoomAndUpload` swallows errors (`capture_controller.dart:381`) and `_advanceRoom` has no `onGiveUp` (`upload_queue.dart:336`), so a failed room shows "Uploading…" indefinitely, violating "eventually shows Uploaded" |
| Add-room | AC2: room panorama uploads to the same tour; `order_index = index+1` | PASS | `upload_queue.dart:279-337` (`_advanceRoom` uses `asset.remoteTourId` :281-289, `orderIndex: rooms.indexWhere(...) + 1` :326-328); test `upload_queue_test.dart` "room job waits for the tour, then uploads a scene" | Backend behavior NOT-RUN(b) |

## 6. Stitching & Processing — Story: "Stitching should always produce a panorama, so a capture is never wasted"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Stitch | Ladder: OpenCV spherical (≤1600 px, 90 s timeout, 2:1 pad) → naive pure-Dart (isolate, 2048×1024) that always succeeds | PASS | `stitcher_service.dart:54-84` (rung order), `_stitchOpenCv` :86-134 (downscale :92-102, timeout `_openCvTimeout` :41), `_naiveStitch` :158-221; naive caught by no throw — test `stitcher_test.dart` "naive compositing produces a 2:1 equirect with painted regions" | |
| Stitch | `cloudFirst` skips OpenCV rung | PASS | `stitcher_service.dart:69-71` (`if (preferDevice)`); `capture_controller.dart:298-299` (`preferDevice = pref != cloudFirst`) | |
| Stitch | Thumbnail 640 px written next to panorama; both paths stored | PASS | `stitcher_service.dart:75-78,141-152` (`_writeThumbnail` width 640); `capture_controller.dart:341-347` (status/`panoramaPath`/`thumbnailPath` on asset) | |
| Stitch | Naive result → `pendingCloudStitch`; OpenCV result → `stitching` | PASS | `capture_controller.dart:343-347` (`result.naive ? pendingCloudStitch : stitching`) | |
| Stitch | AC1: `deviceFirst` — 16 frames → OpenCV or naive, never an error state | PASS | `stitcher_service.dart:54-84` (catch/timeout fall through :69-74); `capture_controller.dart:334-358` | Camera frames NOT-RUN(b); `stitcher_test.dart` covers naive path |
| Stitch | AC2: `cloudFirst` — no OpenCV attempt, straight to `pendingCloudStitch` | PASS | `stitcher_service.dart:69-71`; `capture_controller.dart:298-299,343-347` | |
| Stitch | AC3: output is 2:1; thumbnail exists next to panorama | PASS | `_padToTwoToOne` `stitcher_service.dart:136-153`; `_writeThumbnail` :141-152; test `stitcher_test.dart` (2:1 assert) | |
| Stitch | Cloud re-stitch (`POST /scenes/:id/stitch`) replaces the scene image server-side; naive pano visible until then | NOT-RUN(b) | `upload_queue.dart:251-256` (`requestStitch`); `backend_api.dart:146-158` | Backend swap not verifiable here; the client-side skip bug is focus (h) |

## 7. Upload Queue & Background Reliability — Story: "Uploads survive a crash or a dead zone"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Queue | Asset pipeline `createTour → presign → putCloudinary → confirm → createScene → publish → [uploadFrames → requestStitch]`; room pipeline `presign → put → confirm → createScene` | PASS | `upload_queue.dart:153-268` (`_advance` cases :163-262), `_advanceRoom` :279-337; test "full pipeline runs in order and marks the asset ready" | |
| Queue | `enqueue` dedupes (one active job per asset); failed job reset via `_resumeStep` with `attempts = 0` | PASS | `upload_queue.dart:64-89` (dedupe :66-72, reset :74-79) | |
| Queue | Single-flight sequential drain; every step persisted before the next API call | PASS | `upload_queue.dart:109-151` (`pump`/`_drain`), upsert after each case :265; test "recovers from a failed step without duplicating earlier ones" (asserts single `createTour`/`presign`) | Crash *between* API success and the post-step upsert can still duplicate a tour — error #11 |
| Queue | `createTour` stores `remoteTourId`; `publish` captures `short_code`; `pendingCloudStitch` job switches to frame upload + `requestStitch` (one frame per pass, resumable) | PASS | `upload_queue.dart:163-168` (tourId), :202-225 (publish; `needsCloudStitch` :204-206; frame init :220-223), :230-262 (uploadFrames) | |
| Queue | Failure: attempts++ with exponential backoff (5 s … 5 min) + re-pump timer; after 8 attempts → `failed`; asset jobs flip asset to `failed`, room jobs get no status update | PASS | `upload_queue.dart:38` (`_maxAttempts = 8`), `_failWithBackoff` :346-364 (delay `min(300, 2^attempts*5)` :362-363); `onGiveUp` asset-only :271-273 vs room :336 | |
| Queue | Connectivity listener re-pumps on network return; `retry(assetId)` resets failed jobs; startup `queue.pump()` | PASS | `upload_queue.dart:46-52` (connectivity), `retry` :384-397; `main.dart:68` | Startup resume caveat = focus (b) |
| Queue | UI feedback: none during progress (status from asset record); terminal failure shows Failed + Retry | PASS (as documented) | `asset_list_screen.dart:235-247`; `asset_detail_screen.dart:78-86`; nothing reads the `upload_queue` collection in UI code | Matches doc's own description; the invisibility gap = focus (c) |
| Queue | AC1: crash between `createTour` and `presign` resumes at `presign` with the same `tourId` | PASS | Step persisted before upsert (`upload_queue.dart:163-168`); resume path `_advance` :153-166 never recreates a tour when `tourId` exists; `_resumeStep` guards `createTour`+`tourId` :375-377 | No test instantiates a second queue mid-pipeline (crash-restart untested) — error #12 |
| Queue | AC2: failed asset job retryable from detail screen, attempts reset | PASS | `asset_detail_screen.dart:149-168`; `upload_queue.dart:74-79` and `retry` :384-397 (`attempts = 0`) | |
| Queue | AC3: enqueueing the same asset twice produces one active job | PASS | `upload_queue.dart:66-72` | |
| Queue | AC4: deleting an asset removes its job and its rooms' jobs | PASS | `local_asset_repository.dart:82-100` (jobs filtered by `assetId` :86-88, rooms deleted :92-96); test "deleted asset drops its queued job" | Room jobs carry the same `assetId` → covered by the same filter |

## 8. Room list (cross-reference for focus g) — Story: "Manage the rooms of a property"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Rooms | Main capture surfaced as "<name> (main)", never deletable; rooms newest last | PASS | `room_list_screen.dart:88-99` (`_mainRoomEntry`), `_RoomTile` delete button only when `uploaded && !isMain` :126-131 | |
| Rooms | Rooms without `remoteSceneId` not tappable, show "Uploading…" | PASS (as coded) / PARTIAL (as a story) | `room_list_screen.dart:96-118,132-134` | The doc's own known gap: any room without `remoteSceneId` — including terminally failed ones — renders "Uploading…" forever; focus (g) |

## 9. Settings & Processing Preferences — Story: "Choose where heavy processing runs"

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Settings | Radio group On-device first (default) vs Cloud first | PASS | `settings_screen.dart:31-62`; default `deviceFirst` `processing_preference.dart:17-20` | |
| Settings | Choice persists to `SharedPreferences` before UI flips; failed write reverts + "Could not save the preference. Try again." | PASS | `processing_preference.dart:24-36` (`set` persists first :29-30, `state = previous` on failure :33-35); `settings_screen.dart:37-45` | |
| Settings | AC1: Cloud first persists across restarts and skips the OpenCV rung | PASS | `processing_preference.dart:24-30`; `capture_controller.dart:298-299`; `stitcher_service.dart:69-71` | |
| Settings | AC2: failed preference write keeps radio on persisted value + snackbar | PASS | `processing_preference.dart:33-35`; `settings_screen.dart:40-45` | |
| Settings | AC3: Insta360 tile three states (searching / none / detected) without crashing on unlinked SDK | PASS | `settings_screen.dart:92-137` (`FutureBuilder` :104-120, `_discover` catches `Insta360NotLinkedException` :133-137) | Device/network NOT-RUN(b) |

---

## Focus-path verdicts (a–h)

- **(a) Failed-stitch dead end — CONFIRMED.** `_stitchAndUpload` catch marks the asset `failed` with no panorama (`capture_controller.dart:354-357`); "Retry upload" (`asset_detail_screen.dart:149-168`) only re-saves status `stitching` + `enqueueUpload`; the job then throws `StateError('panorama file missing')` at `upload_queue.dart:171-172` (pano null) and backoff-fails after 8 attempts (`upload_queue.dart:346-364`). `StitcherService` is invoked in exactly two places — `capture_controller.dart:338` and `:371` (grep over `mobile/app/lib` for `StitcherService`/`.stitch(` returns only these) — **no path re-runs StitcherService**.
- **(b) Presign not re-issued on crash-restart — CONFIRMED.** Startup `main.dart:68 queue.pump()` → `_drain` → `_advance` (`upload_queue.dart:109-166`) runs the persisted step as-is; `_resumeStep` (re-presign logic `upload_queue.dart:371-380`) is called only from `enqueue` (`:75`) and `retry` (`:392`). A job persisted at `putCloudinary`/`confirm` resumes with the stale `presigned` map and burns backoff attempts (8 × 401/403) into `failed`. Refutes the doc's expected-behavior bullet "re-presigns when the stored Cloudinary signature may be expired" for the *startup-resume* path — true only for manual enqueue/retry.
- **(c) Queue failure visibility — CONFIRMED.** `lastError`/`lastStep` written only inside the queue JSON (`upload_queue.dart:353-357`); grep for `lastError`/`upload_queue` shows no widget or provider reads the `upload_queue` collection (only `local_asset_repository.dart:25,86-90` writes it for deletes). During backoff the user sees only the asset record's stale status badge ("Stitching…"/"Uploading…", `asset_list_screen.dart:235-247`), with no retry count or error; terminal failure flips the asset to `failed` (badge + Retry on detail); room-job failures never surface at all.
- **(d) Auth expiry during upload — CONFIRMED (with nuance).** Single-flight 401 refresh at `api_client.dart:41-58`; if `refreshSession()` fails the original error propagates (`:56-59`), the queue catches it and backoff-retries to `failed` (`upload_queue.dart:346-364`). There is no re-auth prompt or queue pause anywhere: grep for `signInWith` shows the only sign-in callers are `sign_in_screen.dart:150,157,176` (and the repo implementations). Nuance: supabase-flutter may emit `signedOut` on refresh failure, which the router honors (`router.dart:75`) and bounces the user to `/signin` with no context about the pending upload — the queue keeps burning attempts in the background.
- **(e) Orphaned capture frames — CONFIRMED.** The only `captures` reference in `lib` is session-dir creation `capture_controller.dart:134` (`Documents/captures/<ts>`); `_teardown` (`:384-389`) only cancels the sensor subscription and disposes the camera — no frame cleanup on cancel. Startup runs only `queue.pump()` (`main.dart:68`); there is no sweep of `Documents/captures`. Cancelled/abandoned sessions accumulate frames indefinitely (successful captures keep frames intentionally for cloud re-stitch).
- **(f) LocalStore quarantine — CONFIRMED (and worse than the known gap).** `readAll` catches only `FormatException` (`local_store.dart:44`); valid-but-wrong-shape JSON throws `TypeError` from `jsonDecode(...) as List` (`:39`) or `Map<String, dynamic>.from(e as Map)` (`:43`) with no quarantine. In `watch`, the throw happens inside the async `onListen` (`:118-119`) → unhandled zone error, the stream never emits and never errors → `assetTickProvider` spins forever (the "Could not load your scans." error state at `asset_list_screen.dart:69-78` is unreachable for this failure); the queue's `_drain` `readAll` (`upload_queue.dart:128`) also throws → pump dies silently.
- **(g) Room failure invisibility — CONFIRMED.** `_stitchRoomAndUpload` swallows every error (`capture_controller.dart:381` `catch (_) {}`); `Room` has no status field (`models.dart:229-290`); `room_list_screen.dart:96-118` renders `'Uploading…'` (accent) for any room with `remoteSceneId == null` and `_advanceRoom`'s `_failWithBackoff` has no `onGiveUp` (`upload_queue.dart:336` vs asset `:271-273`), so terminally failed room jobs leave the room stuck at "Uploading…" forever.
- **(h) Upload-frames skip — CONFIRMED.** `uploadFrames` silently skips missing local frames (`upload_queue.dart:237-249`: `if (file.existsSync())` guard, `frameIndex` still advances at `:249`); `requestStitch` runs only `if (urls.length >= 2)` (`:253`); below that (or all frames missing) the job is still marked done and the asset flipped to `ready` (`:255-262`), so the cloud re-stitch is silently skipped while the asset claims readiness.

---

## Ranked errors found

Known-gap items from the doc are re-confirmed with exact lines; NEW issues are marked **(NEW)**.

| # | Severity | Issue | File:line | Status vs known list |
|---|---|---|---|---|
| 1 | HIGH | Failed-stitch dead end: asset marked `failed` without a panorama; Retry re-enqueues only; job throws "panorama file missing" and fails again; no re-stitch path exists | `capture_controller.dart:354-357`; `asset_detail_screen.dart:149-168`; `upload_queue.dart:171-172` | known gap — CONFIRMED (a) |
| 2 | HIGH | Expired Cloudinary presign on crash-restart: startup `pump()` resumes at `putCloudinary`/`confirm` with a stale signature; `_resumeStep` re-presign only from enqueue/retry | `main.dart:68`; `upload_queue.dart:153-166,371-380` (re-presign call sites `:75,:392`) | known gap — CONFIRMED (b) |
| 3 | HIGH | **(NEW)** LocalStore quarantine catches only `FormatException`; wrong-shape-but-valid JSON throws an uncaught `TypeError` → asset list hangs on a perpetual spinner (error state unreachable), queue pump dies silently, and all reads/writes on that collection fail until manual file fix | `local_store.dart:39,43-44` (quarantine), `:118-119` (watch onListen); `upload_queue.dart:128` | extends known gap (f) |
| 4 | MED-HIGH | Queue failures invisible: `lastError`/`lastStep` persisted but never surfaced; backoff runs 5 s–5 min with no UI; room-job failures never surface | `upload_queue.dart:346-364`; no `upload_queue` reader in UI (grep) | known gap — CONFIRMED (c) |
| 5 | MED-HIGH | Room failure invisible forever: swallowed stitch errors + no `Room.status` + no `onGiveUp` → "Uploading…" indefinitely, contradicting the "eventually shows Uploaded" AC | `capture_controller.dart:381`; `models.dart:229-290`; `room_list_screen.dart:96-118`; `upload_queue.dart:336` | known gap — CONFIRMED (g) |
| 6 | MED | Auth expiry mid-upload: single 401 refresh fails → queue backoff → `failed`; no re-auth prompt or queue pause (user may be silently bounced to `/signin` by the SDK's signedOut event while jobs keep retrying) | `api_client.dart:41-58`; `upload_queue.dart:346-364`; `router.dart:75` | known gap — CONFIRMED (d) |
| 7 | MED | Cloud re-stitch silently skipped: missing frames dropped without error; <2 URLs → `requestStitch` never called but asset marked `ready` + job `done` | `upload_queue.dart:237-249,251-262` | known gap — CONFIRMED (h) |
| 8 | MED | Orphaned capture frames: cancelled sessions leave `Documents/captures/<ts>` frames forever; no startup sweep, no teardown cleanup | `capture_controller.dart:134,384-389`; `main.dart:68` | known gap — CONFIRMED (e) |
| 9 | MED | **(NEW)** Sign-up inbox-check message likely unreachable: `signUpWithEmail` throws only when `res.user == null`; supabase-dart returns a non-null unconfirmed user (no session) → no "Check your inbox" message and the router silently parks the user on `/signin` | `supabase_auth_repository.dart:50-57`; `sign_in_screen.dart:52-56`; `router.dart:66-76` | NEW — violates Auth AC3; needs device/backend to confirm SDK behavior |
| 10 | LOW-MED | **(NEW)** A tour already published can flip back to `failed`: publish marks `ready`, a later `uploadFrames`/`requestStitch` failure hits the asset-level `onGiveUp` → user sees Failed/Retry while the tour is live with the naive pano (retry eventually recovers) | `upload_queue.dart:202-225,271-273` | NEW — UX inconsistency |
| 11 | LOW | **(NEW)** Crash window between API success and post-step upsert can duplicate a tour (`createTour` succeeded, crash before `upsert` at `:265` → restart re-creates the tour; no idempotency key) | `upload_queue.dart:163-168,265` | NEW — small window |
| 12 | LOW-MED | **(NEW)** Test coverage gaps: no test for `uploadFrames`/`requestStitch`, the 8-attempt give-up, `retry()`/`_resumeStep`, crash-restart resume (a second queue instance), or room-job terminal failure | `upload_queue_test.dart` (4 tests: full pipeline, one backoff retry, delete, room-wait only) | NEW — verification gap; the 27 targeted tests all pass but do not exercise the known-gap paths |
| 13 | LOW | **(NEW)** `takePicture` failure is silent: `captureFrame` catch just returns to `aiming` with no message (disk-full/camera error invisible) | `capture_controller.dart:207-219` | NEW |
| 14 | LOW | Deep links: cold-start links dropped (`uriLinkStream` only, no `getInitialUri`); `/view` and `/view3d` both land on the plain detail screen | `main.dart:97,109-116` | known gap — CONFIRMED |
| 15 | LOW | Dead code: `ShareLink.embedCode` getter never called; `ApiShareRepository.getLink` returns `null` stub, never called; `AssetType.lidar` never used; `url_launcher` unused in lib; `_StatusBadge` `ready` branch unreachable | `models.dart:24,334-336`; `api_share_repository.dart:66-67`; `asset_list_screen.dart:235-239` | known gap — CONFIRMED |
| 16 | LOW | `processing3d` never set and 3D job state not persisted: badge/status-line reads exist but no producer; generate-3d only saves `model3dUrl`/`type`; job polling is screen-local | `asset_list_screen.dart:242`; `asset_detail_screen.dart:144`; `viewer_screen.dart:174`; `generate_3d_screen.dart:165-199` (no `AssetStatus.processing3d` write) | known gap — CONFIRMED |

## Summary counts

- Stories verified: 9 (Auth, Asset list, Asset detail, Guided capture, Add-room, Stitch ladder, Upload queue, Room list cross-ref, Settings) — 67 criteria rows.
- Status counts: **PASS (static/tests) 63 · PARTIAL 2 · FAIL 0 · NOT-RUN(b) 2** (auth AC1 session restore; cloud re-stitch server-side swap). PARTIAL: Auth AC3 (inbox message reachability, error #9) and Add-room AC1 ("eventually shows Uploaded", focus g).
- No story's *documented* expected behavior contradicts the code on the happy path — every doc story matches the code; the doc's own "Known gap" lines are all re-confirmed by the focus-path traces, and 6 NEW issues were found (#3, #9, #10, #11, #12, #13).
- Tests: 27/27 passed across the six targeted files; full-suite baseline not run here (per parent instructions).
- Note: `docs/VERIFICATION_LOG.md` does not exist yet (`docs/` currently contains only `FEATURES_AND_USER_FLOWS.md`); this `.part.md` is the Phase-2 deliverable for later consolidation.

---

# Verification Log — Mobile: Tours, LiDAR, Share, Viewer, Analytics, 3D, Cross-App (Phase 2)

Method: every acceptance criterion in `docs/FEATURES_AND_USER_FLOWS.md` sections "Tour Management (Rooms & Hotspots)", "Floor Plans & LiDAR", "Publishing & Sharing", "Tour Viewing (Embed / 3D)", "Analytics", "3D World Generation", "Cross-App Flows (Mobile ↔ Web Viewer)" traced against `mobile/app/lib` (README-ONLY; nothing fixed). Device/backend criteria are marked `NOT-RUN(b)` = "needs device/backend — static trace only". Tests run: `cd mobile/app && flutter test test/embed_code_test.dart` → **4/4 passed**.

**Totals: 13 stories verified across 7 sections, 28 criteria → 23 PASS, 3 PARTIAL, 2 NOT-RUN(b), 0 FAIL. Divergences (embed parity): 7, of which 0 break runtime. E2E vacuous/near-vacuous assertion sites: 54 (plus 7 conditional tests that silently skip).**

Test inventory under `mobile/app/test` (8 files): `capture_controller_test.dart`, `capture_targets_test.dart`, `embed_code_test.dart`, `local_store_test.dart`, `orientation_engine_test.dart`, `stitcher_test.dart`, `upload_queue_test.dart`, `widget_test.dart`. Only `embed_code_test.dart` covers share/viewer logic; **no test exists** for tours/lidar/analytics/threed screens (they are presentation-only with no widget tests).

## 6. Tour Management (Rooms & Hotspots)

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Room list (multi-room tour) | A freshly saved room appears as "Uploading…" and flips to "Uploaded" once its scene is created | PASS | `room_list_screen.dart:158-166` (`uploaded = isMain \|\| room.remoteSceneId != null`; subtitle `'Uploaded'`/`'Uploading…'`); `upload_queue.dart:315-320` (`saveRoom(room.copyWith(remoteSceneId: scene['id']))`) | Main entry always "Uploaded" (`room_list_screen.dart:76-79`). A terminally failed room shows "Uploading…" **forever** — `_advanceRoom` has no `onGiveUp` (`upload_queue.dart:336-337`) and `Room` has no status field (`models.dart:206-225`) → ranked error #4. |
| Room list (multi-room tour) | Deleting a room removes it from the list and (best-effort) from the backend | PASS | `room_list_screen.dart:174-208` (confirm dialog → `deleteRoom`); `local_asset_repository.dart:112-130` (local delete + best-effort `DELETE /scenes/:id`) | Delete button only for uploaded non-main rooms (`room_list_screen.dart:168-173`). |
| Hotspot placement (web embed in edit mode) | Tapping the panorama with ≥1 other uploaded scene creates a hotspot and the embed reloads showing it | PASS | `hotspot_editor_screen.dart:65` (URL `?editmode=1&minimal=1`), `84-97` (`_onViewerMessage`, single-flight `_placing`), `120-126` (destination filter), `176-192` (`createHotspot` → snackbar → `reload()`) | Angles clamped ±180/±90 (`110-113`); `__main__` resolved to lowest `order_index` scene via `getTour` (`152-166`). Web side posts `panoramaClick {yaw,pitch,sceneId}` (`web/src/pages/EmbedTourPage.tsx:195-202`). |
| Hotspot placement (web embed in edit mode) | With zero other scenes, no API call happens and the explanatory snackbar shows | PASS | `hotspot_editor_screen.dart:128-134` (`destinations.isEmpty` → snackbar "Add another room first…" before any API call) | |
| Hotspot placement (web embed in edit mode) | A network error on create shows an error snackbar and re-enables placement | PASS | `hotspot_editor_screen.dart:86-93` (catch → snackbar), `94-95` (`_placing = false` in `finally`) | Raw error text shown to user (line 90) → ranked error #8. Write-only editor (no list/edit/delete; `BackendApi.deleteHotspot` `backend_api.dart:88` never called; `Room.hotspots` never populated `models.dart:212,223`) → ranked error #5. |

## 7. Floor Plans & LiDAR

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Floor plan gallery | A tour with floor plans renders one image per plan | PASS | `floor_plan_screen.dart:20-26` (`GET /tours/:id/floor-plans`), `66-95` (`CachedNetworkImage` per plan, `errorWidget` → "Image unavailable") | |
| Floor plan gallery | A tour without plans shows the empty state with the LiDAR CTA | PASS | `floor_plan_screen.dart:73` (`plans.isEmpty` → `_Empty`), `97-130` ("Open LiDAR scan" → `context.push('/lidar')`) | |
| LiDAR room scan (Apple RoomPlan) | Unsupported device shows the fallback screen, not a crash | PASS | `lidar_scan_screen.dart:23` (`checkCapability`), `158-175` (`!cap.supported \|\| !roomPlanAvailable` → `_Unsupported`), `176-178` ("Use guided photo scan" → `context.go('/capture')`) | Static trace; native capability call not executed here. |
| LiDAR room scan (Apple RoomPlan) | A completed scan lists measurements with accuracy labels and can share the USDZ | NOT-RUN(b) | `lidar_scan_screen.dart:117-131` (`_stop` → `getMeasurements`), `179-205` (rows "±2 cm"/"estimate"), `139-157` ("Share 3D scan" → SharePlus with `usdzPath`) | Needs a RoomPlan-capable device. Known gap: scan is not wired into the asset pipeline (USDZ only shared; floor-plan screen is read-only). |

## 8. Publishing & Sharing

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Publish tour + public link, QR, embed | First visit to Share with no `shareCode` calls `POST /tours/:id/publish` once and persists the code | PASS | `api_share_repository.dart:42-53` (`code == null` → `publishTour` → `_saveAsset(copyWith(shareCode: code))`) | The upload queue's publish step already captures `short_code` (`upload_queue.dart:199-219`), so most assets arrive with `shareCode` set — no second publish. |
| Publish tour + public link, QR, embed | Second visit uses the persisted code with no API call | PASS | `api_share_repository.dart:39-42` (`var code = asset.shareCode; if (code == null) {…}`) | |
| Publish tour + public link, QR, embed | Copy link / copy embed code show snackbar confirmations | PASS | `share_screen.dart:121-129` ("Link copied"), `227-233` ("Embed code copied") | |
| Publish tour + public link, QR, embed | A publish network failure shows the friendly error and allows retry (invalidate) | PASS | `api_share_repository.dart:46-51` (`SharePublishException`); `share_screen.dart:68-92` (error state + "Try again" → `ref.invalidate(shareLinkProvider(assetId))`) | Dead code confirmed: `ShareLink.embedCode` (`models.dart:334-336`) never used; `getLink` stub (`api_share_repository.dart:66`, interface `repositories.dart:34`) has no call sites; `url_launcher` in `pubspec.yaml:44` unused → ranked #11. |

## 9. Tour Viewing (Embed / 3D)

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| In-app WebView viewer | A ready asset with a tour id loads the embed and clears the loading spinner on page finish | PASS | `viewer_screen.dart:58-62` (`_maybeStartLoad` guard), `66-70` (`didChangeDependencies`), `87-90` (provider listener — never from `build`), `38-40` (`onPageFinished` → `_loading = false`) | |
| In-app WebView viewer | mode=3d loads `/view3d/<tourId>`; mode=pano loads `/embed/<tourId>?minimal=1&branding=0` | PASS | `viewer_screen.dart:33-36`; routes registered `web/src/constants/routes.ts:22-23` | Web parses `minimal=1`/`branding=0` via `parseBooleanParam` (`web/src/utils/url.ts:1-11`). |
| In-app WebView viewer | Retry after a web-resource error reloads the same URL | PASS | `viewer_screen.dart:73-82` (`_retry` → `_load(_tourId)`) | Caveat: `e.isForMainFrame ?? true` (line 44) surfaces subframe errors as a full "Could not load the tour." → ranked error #7. |

## 10. Analytics

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Tour view analytics | A tour with data renders Views, Time spent, and Showing requests from the API payload fields | PASS | `api_share_repository.dart:70-87` (`total_views`, summed `session_durations`, summed `hotspot_clicks` values); `analytics_screen.dart:52-83` (three `_Stat` cards) | "Showing requests" = sum of `hotspot_clicks` values — a heuristic, matches doc intent. |
| Tour view analytics | A zero-view tour shows the share CTA linking to the share screen | PASS | `analytics_screen.dart:49` (`a.views == 0` → `_ZeroViewsCta`), `88-107` (→ `/asset/:id/share`) | |
| Tour view analytics | Pull-to-refresh re-fetches from the backend | PASS | `analytics_screen.dart:41-46` (`RefreshIndicator` → invalidate + await future) | Raw error text `'Analytics unavailable\n$e'` (line 37) → ranked error #8. |

## 11. 3D World Generation

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Cloud 3D world job (with polling) + on-device photogrammetry | Starting generation calls `POST /tours/:id/generate-3d` and polls the returned job id | PASS | `generate_3d_screen.dart:84-105` (`_start` → `generate3dWorld` → `_jobId` → `Timer.periodic` 5 s `_check`) | 5 s polling, 360-poll / 5-consecutive-failure caps (`63-76`, `118-135`). |
| Cloud 3D world job (with polling) + on-device photogrammetry | On "completed", the asset persists `model3dUrl` and the UI offers "View 3D world" | PASS | `generate_3d_screen.dart:123-142` (`saveAsset(model3dUrl: '${viewerBase}/view3d/<tourId>', type: model3d)`), `201-207` ("View 3D world" button); detail action flips via `asset.model3dUrl` (`asset_detail_screen.dart:109`) | |
| Cloud 3D world job (with polling) + on-device photogrammetry | On "failed", the job's error message is shown and Retry restarts | PASS | `generate_3d_screen.dart:143-148` (failed → `error_message`), `208-211` ("Retry generation" → `_start`) | |
| Cloud 3D world job (with polling) + on-device photogrammetry | Photogrammetry shares a USDZ or shows the iOS-17/LiDAR-unsupported message | NOT-RUN(b) | `generate_3d_screen.dart:27-69` (`_PhotogrammetryButton` → `LidarScanner.buildPhotogrammetry` → SharePlus; `PHOTOGRAMMETRY_UNSUPPORTED` snackbar) | Needs device. Known gap: `AssetStatus.processing3d` never set + job state widget-local → ranked error #2. |

## 13. Cross-App Flows (Mobile ↔ Web Viewer)

| Story | Criteria | Status | Evidence (file:line or test name) | Notes |
|---|---|---|---|---|
| Mobile publish → web public viewer | A published tour's share URL contains the tour's short code and resolves to the web viewer route; reopening Share after restart shows the same URL without a new publish call | PARTIAL | URL = `${Env.apiRoot}/v/<code>` (`models.dart:331-332`, `env.dart:9-12`); fallback `${viewerBase}/view/<id>` (`api_share_repository.dart:54-56`); `shareCode` persisted (`upload_queue.dart:208-216`, `api_share_repository.dart:48-53`); web `PUBLIC_TOUR '/view/:id'` registered (`routes.ts:21`) | "Contains short code" + "no re-publish" PASS by trace. "Resolves to the web viewer route" is the **backend** `/v/<code>` OG redirect — needs backend to execute: NOT-RUN(b). Mobile-side URL is a backend route, not the web route itself. |
| Mobile share → embed code → web `/embed/:id` | The copied snippet contains the viewer host, the tour id, and the sandbox/allow attributes; pasting it into an HTML page loads the embed | PARTIAL | `embed_code.dart:22-45` (`generateEmbedCode`: src=`viewerBase/embed/<tourId>`, allow/sandbox/referrerpolicy/allowfullscreen/loading=lazy/style); `share_screen.dart:215-242` (`_EmbedSection` copies code); `EMBED_TOUR` registered (`routes.ts:23`) | Snippet contents PASS by trace; actual paste-and-load needs a browser + published tour: NOT-RUN(b). |
| Mobile viewer screen → web `/embed/:id` and `/view3d/:id` | pano mode loads the embed URL with `minimal=1&branding=0`; 3d mode loads `/view3d/<tourId>`; both clear the loading spinner on page-finish | PASS | `viewer_screen.dart:33-40` | Web parses `1`/`0` correctly (`web/src/utils/url.ts:1-11`). |
| Hotspot editor → web `/embed/:id?editmode=1&minimal=1` | A panorama tap triggers exactly one `createHotspot` call with clamped angles and a valid `target_scene_id`, and the embed reloads showing the marker | PASS | `hotspot_editor_screen.dart:65` (URL), `84-97` (single-flight `_placing`, type filter `panoramaClick`), `110-113` (clamp), `120-166` (destinations + `__main__` resolution), `176-192` (create → reload) | Web reads `editmode` as string `'1'` (`EmbedTourPage.tsx:88`) — matches. |
| Deep links into the app | Tapping a `/v/<code>` link for an owned asset opens that asset's detail screen | PARTIAL | `main.dart:93-97` (`uriLinkStream` subscription), `100-115` (match `shareCode` → `go('/asset/<id>')`) | PASS warm-start only. Cold-start links dropped (no `getInitialUri`) → ranked #1. `/view` **and** `/view3d` both land on plain detail (`main.dart:111-115`) → ranked #6. Non-owned links silently ignored (`main.dart:105-116`) → ranked #9. |

**Flagged story mismatches (expected behavior vs code):**
- Deep links: the story's intent ("tap my own share link and land on the tour") holds only for warm starts on owned assets; cold starts, `/view3d` mode, and non-owned links diverge from intent.
- Room list: the doc's own "Known gap" (failed rooms stuck on "Uploading…") makes AC1's "flips to Uploaded" conditional on the job succeeding — confirmed, not a doc error.
- All other expected behaviors matched the code; no story's expected behavior was contradicted beyond the documented gaps.

## Embed parity divergence table

`mobile/app/lib/features/share/domain/embed_code.dart` vs `web/src/utils/embedCode.ts` — byte-level diff of both generators and of the actual runtime URLs the app builds (`viewer_screen.dart:33-36`, `hotspot_editor_screen.dart:65`).

| # | Aspect | Mobile (`embed_code.dart`) | Web (`embedCode.ts`) | Runtime impact | Severity |
|---|---|---|---|---|---|
| 1 | Default iframe height | `480` (bare int, line 27) | `500` → formatted `'500px'` (`DEFAULT_OPTIONS.height=500`; `formatDimension`, lines 104, 126-128) | iframe renders 480 vs 500 px tall | Cosmetic |
| 2 | Query-param value format | `minimal=1`, `branding=0`, `autoplay=1` (lines 14-19) | `minimal=true`, `branding=false`, `autoplay=true` (URLSearchParams booleans, `buildQueryParams` lines 69-99) | None — web `parseBooleanParam` accepts `'1'/'0'` (`web/src/utils/url.ts:1-11`); `editmode` compared as string `'1'` (`EmbedTourPage.tsx:88`) | Cosmetic |
| 3 | Params emitted by default | none (bare `/embed/<id>`) | `autoplay=true` plus all 8 options explicit (`navbar=true`, `minimal=false`, `autohide=false`, `fullscreen=true`, `vr=true`, `rotate=false`, `branding=true`) | None — web page defaults equal the explicit values (`EmbedTourPage.tsx:80-87`, `?? true`/`?? false`) | Cosmetic |
| 4 | Host source | `Env.viewerBase` compile-time constant (`env.dart:14-17`, `https://360viewer.360ghar.com`) | `window.location.origin` at runtime (`getBaseUrl`, lines 44-51) | None in prod (same origin); mobile must use the constant (WebView) | Cosmetic |
| 5 | HTML escaping of `src` | `_escapeHtmlAttr` on tour id (lines 47-53) | none | None (server-minted UUIDs) | Cosmetic |
| 6 | Iframe attribute template | 11 attributes, 2-space indent (lines 29-45) | identical (lines 130-145) | None — template is byte-identical | None |
| 7 | Param surface | `minimal`, `branding`, `autoplay` only | `scene`, `autoplay`, `navbar`, `minimal`, `autohide`, `fullscreen`, `vr`, `rotate`, `branding` | Mobile exposes a subset; every param the web parses | Cosmetic |

**Divergence count: 7; runtime-breaking: 0.** All differences are cosmetic because (a) the web boolean parser accepts `1/0` and `true/false` interchangeably, (b) the web embed page's own defaults equal the explicit values the web generator emits, and (c) the iframe attribute template is byte-identical.

**Test self-reference confirmed:** `mobile/app/test/embed_code_test.dart` asserts only Dart constants — `height="480"`, `minimal=1&branding=0`, host `https://360viewer.360ghar.com` — against the Dart implementation itself. It never imports or checks `web/src/utils/embedCode.ts` (500, `true/false`, px suffix), so it cannot catch any row in this table. Root `AGENTS.md`'s byte-parity contract is not mechanically enforced.

**Behavioral note (not a divergence):** the mobile in-app viewer URL (`?minimal=1&branding=0`, no `autoplay`) yields web default `autoplay=true` → auto-rotate is ON in the in-app preview, exactly as with the web generator's explicit `autoplay=true`. Both snippets auto-rotate by default.

## E2E spec audit

All specs run under every project (`playwright.config.ts:24-78`), including `chromium-authenticated` (storageState `e2e/.auth/user.json`), but every spec either guards on URL or hits a nonexistent tour id (`test-tour-id`). 54 vacuous/near-vacuous assertion sites across 6 specs; 7 more conditional tests silently skip when unauthenticated. `auth.spec.ts`, `landing.spec.ts`, `dashboard.spec.ts`, `auth.setup.ts` contain real assertions (selectors verified against `LoginPage.tsx:299,347-360,385,415,435`).

### public-viewer.spec.ts (19)

| File:line | Why vacuous | Meaningful assertion |
|---|---|---|
| 24-28, 34-40 | `expect(hasViewer \|\| body.isVisible()).toBe(true)` — body always visible; `/view/test-tour-id` shows "Tour Not Found" (`PublicTourPage.tsx:379-385`) | Fixture tour → `canvas` count === 1 |
| 46-61, 64-73, 77-90 | `if (await canvas.isVisible())` — canvas never exists; zero assertions execute | Drag/scroll/keypress then assert viewer still present, no error text |
| 100-106 | `expect(hotspotCount).toBeGreaterThanOrEqual(0)` — always true; selector `[data-testid="hotspot"], .hotspot, .hotspot-marker` matches nothing even on a real tour (PSV renders `.psv-marker`/`.psv-nav-marker`, `PanoramaViewer.tsx:549-564`) | Fixture tour with 2 hotspots → `[data-marker-id]` count === 2 |
| 112-122 | `tooltip.or(page.locator('body')).first()` — body always visible | Hover marker → tooltip with the hotspot label text |
| 127-139 | `if (count > 0)` guard never fires + body assertion | Click nav marker → scene counter/title changes |
| 144-157 | `popup.or(body)` — body always visible | Click info marker → dialog contains hotspot content |
| 166-174 | `if (count > 0)` guard never fires | Assert `aria-label="Enter fullscreen"` button exists |
| 178-188, 192-199 | `if (isVisible)` skip + body assertions | Click fullscreen → `document.fullscreenElement` set; Escape exits |
| 207-215, 219-223 | `if (canvas.isVisible())` skip + body | Touch tap → drag state; pinch → zoom (or assert no crash + controls) |
| 227-234 | `mobileControls.or(body)` | Assert scene-counter/thumb controls visible on 375px viewport |
| 238-251 | `if (viewerContainer.isVisible())` — on 404 no container → skip | Assert viewer container width ≤ 375 |
| 257-260 | embed page: body visible | Harness page listening for `ready` postMessage with sceneCount |
| 263-271 | `navbar.or(body)`; asserts nothing about navbar | `?navbar=false` → no thumbnail strip (`button[aria-label^="Open "]` count 0); default → present |
| 275-281 | body visible | `?autoplay=true` → rotation active / counter rendered |

### ai-features.spec.ts (13)

Every test wraps in `if (!page.url().includes('/login'))` (L22,36,52) or `if (!page.url().includes('/login') && !page.url().includes('/404'))` (L70,84,108,128,152,169,192,215,237,259) and ends in `X.or(page.locator('body')).first()).toBeVisible()` (L47,100,118,140,161,182,203,223,244,265,277) or `count >= 0` (L146). Unauthenticated → redirected to `/login` → whole body never runs; under `chromium-authenticated`, `/tours/test-tour-id/edit` never mounts the editor, so inner `if (count > 0)` guards skip too. Meaningful: fixture tour + authenticated state → open AI wizard → assert dialog title; click Analyze → assert `[data-testid="analysis-results"]` rows with room types.

### tour-create.spec.ts (6 vacuous + 4 conditional)

| File:line | Why vacuous | Meaningful assertion |
|---|---|---|
| 26-37 | `expect(isOnCreate \|\| isOnLogin).toBe(true)` — the URL is always one of the two | Assert the three chooser cards (Guided capture / Upload / AI) |
| 40-53 | `expect(hasFormElements \|\| page.url().includes('/login')).toBe(true)` — true whenever redirected | When authenticated, assert title input is present |
| 55-71 | conditional `expect(hasError)` — runs only if submit visible; selector `[role="alert"], .error, .text-red` over-broad | Assert the specific validation message for an empty title |
| 74-87, 89-104, 123-143 | conditional — skipped when redirected to login | Assert dropzone accepts image types; fill+assert title persists |
| 106-120 | `progressElements.or(body)` | Upload a fixture image → per-file progress appears |
| 145-159 | `expect(hasVisibilityOptions \|\| body.isVisible())` — tautology | Assert visibility select with draft/private defaults |
| 166-178 | `expect(isValidState).toBe(true)` — URL always matches one branch | Assert editor toolbar or an explicit 404 heading |
| 180-188 | `scenePanel.or(body)` | Assert scene panel exists with 0+ scene cards |

### tour-edit.spec.ts (10 vacuous + 2 near-vacuous + 3 conditional)

All gated by `if (!login && !/404)` (L14,23,39,59,80,98,115,132,152,172,186,202,220,232,243) — unauthenticated runs execute nothing; with the fixture-less `chromium-authenticated` run the page 404s/tour-not-found so counts are 0.

| File:line | Why vacuous | Meaningful assertion |
|---|---|---|
| 13-20 | `scenePanel.or(body)` | Scene panel with N cards from fixture |
| 22-36 | `expect(classList).not.toBeNull()` — an attached element always returns a class string | Assert `aria-current`/selected styling on the clicked card |
| 38-56 | `expect(firstSceneText).not.toBeNull()` — always true for an attached element | Read order before/after `dragTo`, assert it changed |
| 58-74 | `detailsVisible \|\| body.isVisible()` — tautology | Assert settings panel shows scene title |
| 79-95 | `hotspotCount >= 0` | Fixture scene with 2 hotspots → `[data-marker-id]` count 2 |
| 97-112 | `hotspotEditorModal.or('[role="dialog"]')` — any dialog passes | Assert modal title "Edit hotspot" |
| 114-129 | body visible after Add Hotspot click | Assert placement mode entered / modal opened |
| 131-149 | conditional fill — runs only when a hotspot exists | Fill title → save → toast + invalidated scenes |
| 151-166 | `typeSelector.or(modal).or(body)` — tautology | Assert 6 type options in the modal |
| 171-183 | `floorPlanVisible \|\| body` — tautology | Fixture with floor plans → overlay visible |
| 185-199, 242-260 | body / `dialog.or(success).or(body)` | Assert upload dialog opens; publish → confirmation + status badge |
| 201-215 | `markerCount >= 0` | Fixture plan with markers → marker count > 0 |
| 219-229, 231-240 | conditional visibility of Save/Publish | Assert Save disabled without changes, enabled after edit |

### tours.spec.ts (3)

| File:line | Why vacuous | Meaningful assertion |
|---|---|---|
| 29-35 | `/tours/test-tour-id/view` is an **unregistered route** (no `/tours/:id/view` in `router.tsx:129-331`; falls to `*` NotFoundPage `router.tsx:331-332`) → body assertion | Use `/view/<fixture-id>` or assert the 404 page content |
| 39-43, 45-50 | embed page body assertions | Harness-page `ready` message; `?navbar=false` hides strip |

### performance.spec.ts (1)

| File:line | Why vacuous | Meaningful assertion |
|---|---|---|
| 80-93 | `expect(lazyLoadedCount).toBeGreaterThanOrEqual(0)` — always true | With known landing images, assert ≥1 `loading="lazy"` |

### What real embed/share/public-viewer coverage would require

1. **A resolvable tour**: seed the backend with a published tour (scenes, hotspots, settings) or intercept `**/api/v1/public/tours/**` via `page.route()` with a fixture JSON (2+ scenes, one nav hotspot, one info hotspot, floor plans). The Vite proxy forwards `/api/*` to `:3600` (`web/CLAUDE.md` Gotchas), so interception is straightforward.
2. **Real tour ids**: replace `test-tour-id` everywhere with the fixture id.
3. **Embed postMessage verification**: a harness page (route or `public/` asset) with `<iframe src="/embed/<id>">` + a parent `message` listener capturing `ready` / `sceneChange` / `hotspotClick` / `error`; top-level embeds post to in-page listeners (`EmbedTourPage.tsx:117-130`), which a `page.evaluate` listener can assert.
4. **Authenticated flows**: use the existing `chromium-authenticated` project (`playwright.config.ts:70-77`) with a real session or route-mocked auth; replace the login-guard skips with hard assertions.
5. **Assertions against real DOM**: PSV canvas, `[data-marker-id]`/`.psv-marker`, `button[aria-label^="Open "]` (navbar), `aria-label="Enter fullscreen"`, "Tour Not Found" vs error states, share-modal tabs, embed-param behavior (`?navbar=false`, `?minimal=true&autohide=true`).
6. **Editor/analytics data**: mocked or seeded `/tours/:id`, `/tours/:id/scenes`, `/tours/:id/analytics` so editor and analytics specs exercise real UI instead of 404.

## Ranked errors found

Ranked by user impact × likelihood; all confirmed by static trace (device/backend items marked accordingly). Items 1-11 include the known gaps; 12-14 are new.

| Rank | Severity | Error | Evidence (file:line) | Impact |
|---|---|---|---|---|
| 1 | High | **Cold-start deep links dropped** — only `AppLinks().uriLinkStream` subscribed; no `getInitialUri` | `main.dart:93-97` | A share link that launches the app never arrives; user lands on the asset list and the tour is never opened. |
| 2 | High | **3D job state not persisted + `AssetStatus.processing3d` never set** — `_jobId/_progress/_done` are widget-local; grep shows `processing3d` only read (`asset_detail_screen.dart:144`, `asset_list_screen.dart:242`, `viewer_screen.dart:174`) | `generate_3d_screen.dart:63-76` | Kill the app mid-generation → job id lost → reopening starts a **second** backend job; "Building 3D…" badge never shows; detail screen can't resume. |
| 3 | High | **Cloud re-stitch silently skipped** — `if (urls.length >= 2)` skips with <2 frames; missing frame files advance without error; asset still marked `ready` | `upload_queue.dart:253`, `234-238`, `255-257` | Naive-composite panorama permanently shipped as final quality; user never told the OpenCV re-stitch did not happen. |
| 4 | High | **Room pipeline failures invisible** — `_stitchRoomAndUpload` swallows errors; `_advanceRoom` calls `_failWithBackoff` with no `onGiveUp`; `Room` has no status field | `capture_controller.dart:381-383`; `upload_queue.dart:336-337`, `279-339`; `models.dart:206-225` | Failed rooms show "Uploading…" forever with no retry path; breaks room-list AC1 for the failure case. |
| 5 | Medium-High | **Hotspot editor is write-only** — no list/edit/delete of existing hotspots; `BackendApi.deleteHotspot` (`backend_api.dart:88`) never called; `Room.hotspots`/`Hotspot.remoteId` never populated or read | `hotspot_editor_screen.dart` (whole); `models.dart:212,223` | A misplaced hotspot cannot be fixed from the app; reloading the embed is the only "read" path. |
| 6 | Medium | **`/view` and `/view3d` deep links both land on the plain asset detail screen** — no viewer/3D routing | `main.dart:111-115` | Viewer deep links never open the viewer or the 3D mode. |
| 7 | Medium | **Viewer error surface fires on subframe errors** — `e.isForMainFrame ?? true` treats unknown/subframe failures as main-frame | `viewer_screen.dart:44` | A failed subframe (thumbnail/image) shows "Could not load the tour." over a working WebView. |
| 8 | Medium | **Raw errors surfaced to users** — `'Analytics unavailable\n$e'`; floor-plan `Text('$e')`; hotspot-create snackbar `Text('$e')` | `analytics_screen.dart:37`; `floor_plan_screen.dart:63`; `hotspot_editor_screen.dart:90` | Dio/transport internals leak into UI copy. |
| 9 | Medium | **Non-owner / unmatched deep links silently ignored** | `main.dart:105-116` | No fallback (e.g., open the web viewer); confusing for links to tours not on this device. |
| 10 | Low | **Stitch-failure dead end** — "Retry upload" only re-enqueues the upload, which fails at "panorama file missing"; no re-stitch path | `capture_controller.dart:355-357`; `asset_detail_screen.dart:149-163`; `upload_queue.dart:172` | A failed stitch is unrecoverable from the UI. |
| 11 | Low | **Dead code** — `ShareLink.embedCode` (`models.dart:334-336`, a second iframe format `?embed=1` 800x450), `getLink` stub (`api_share_repository.dart:66`, interface `repositories.dart:34`, no call sites), `deleteHotspot` (`backend_api.dart:88`), `url_launcher` dependency (`pubspec.yaml:44`) | as cited | Two divergent iframe snippets exist; maintenance/confusion surface. |
| 12 | New | **`WebViewController` created inside `build()`** in the hotspot editor — side effect in build, while the sibling viewer screen explicitly documents "never from build" | `hotspot_editor_screen.dart:195` vs `viewer_screen.dart:58-62` | Controller rebuilt if `tourId` ever flips mid-session; violates the pattern the codebase itself prescribes. |
| 13 | New | **Silent no-op resolving `__main__` on a zero-scene tour** — returns without any user feedback | `hotspot_editor_screen.dart:164` | A tap does nothing with no explanation. |
| 14 | New | **In-app preview auto-rotates by default** — `?minimal=1&branding=0` omits `autoplay`, so web default `autoplay=true` applies (same as web's snippet — not a parity break) | `viewer_screen.dart:35`; `EmbedTourPage.tsx:80` | Behavioral note: the "minimal" preview starts rotating without user intent. |

### Regression guard

If this pass fixes anything, the minimum regression coverage is: `flutter test test/embed_code_test.dart` (parity pin, currently self-referential — extend it to assert the *effective* runtime semantics: `minimal=1`/`branding=0`/`autoplay=1` parse on the web side via `parseBooleanParam` equivalence), plus widget tests for `room_list_screen.dart` ("Uploading…"→"Uploaded" flip, delete confirm), `hotspot_editor_screen.dart` (destination sheet, no-op empty case), `analytics_screen.dart` (three cards, zero-view CTA), `generate_3d_screen.dart` (poll → completed persists `model3dUrl`), and `viewer_screen.dart` (URL selection, retry).

---

## Fixed by W3d

Dead-code inventory (E-15 + Embed/Share known gap #140) pass on `web/`: dead features wired up, dead code removed. No commits made.

### Wire-ups (dead → real)

| Feature | Approach | Evidence |
|---|---|---|
| Header search | Search input is now a real `<form>`; Enter submits and navigates to `/tours?search=<query>` (empty query → `/tours`). ToursPage seeds its search state from the `?search=` param and syncs when the param changes (ref-guarded so in-page typing is never clobbered) | `Header.tsx` (`handleSearchSubmit`); `ToursPage.tsx` (searchParams seed + sync effect) |
| Notifications bell | Replaces the disabled placeholder. `useUserNotifications` (WS `/ws/user`) feeds an in-session notification list shown in a DropdownMenu: unread badge on the bell, title/message/time per item, empty state ("No notifications yet"). Read-state is session-local only — the backend exposes no read endpoints, so there is deliberately **no** mark-read button | `Header.tsx` (notifications block) |
| Sidebar Help & Support / Feedback | Were permanently disabled buttons; now real `mailto:` links. No hosted help/FAQ URL exists in config or the landing footer, so both use `mailto:support@360ghar.com` with prefilled subjects (company domain verified from `RegisterPage.tsx` policy links to `https://360ghar.com`) | `Sidebar.tsx` (`bottomNavItems` + render) |
| CustomDomainSetup | Wired into `SettingsPage` as a new "Custom Domains" card: fetches published tours (`toursApi.getTours({status:'published'})`) for the loading/empty/populated states, and opens the `CustomDomainSetup` dialog (self-contained; calls `customDomainsApi` when no callbacks passed — no tour prop required) | `SettingsPage.tsx` (Custom Domains card) |
| VideoUploader | Wired into the video-hotspot **edit** form. NOTE: the video URL field lives in `HotspotEditorModal.tsx`, not `HotspotContentModal.tsx` (that file is the viewer-side display modal, kept as-is). "Upload video" button opens `VideoUploader`; `onUploadComplete` fills the Video URL input. Manual URL entry remains | `HotspotEditorModal.tsx` (video block) |

### Removed dead code (grep-verified zero consumers at removal time)

- API: `toursApi.getScene/getHotspots/getHotspot/getPublicTourScenes/getFloorPlans/getFloorPlan/createFloorPlan/updateFloorPlan/updateFloorPlanMarkers/deleteFloorPlan`; `aiApi.analyzeScene/suggestTourHotspots/generateSceneDescription/getJobs/applySceneAnalysis/applyHotspotSuggestions`; `uploadApi.uploadFiles/getMediaFile`; `captureApi.listSessions/getStatus`; `authApi.register`; `usersApi.getProfile` (duplicate of `authApi.getCurrentUser`, which has the call sites — kept)
- Kept `captureApi.cancelSession` — **GuidedCapturePage.tsx:675 uses it** in the discard-session flow (coordination with W3c's page)
- Stores: `viewerStore.currentSceneId/setCurrentScene/reset`; `collaborationStore.setActivities/addActivity/setLoadingActivities/setCollaborators/setLoadingCollaborators/clearCollaboration`; `authStore.setTokens/setLoading/setError/register` + `resetAuthListener` export; `uiStore.setSidebarCollapsed`
- Hooks (files deleted): `useDisclosure`, `useClickOutside`, `useKeyPress` (+`useEscapeKey`); trimmed `useWindowSize/useIsTablet/useIsDesktop` from `useMediaQuery.ts` (kept `useMediaQuery` + `useIsMobile` — TourEditPage uses `useIsMobile`)
- Feature flags: `ENABLE_ANALYTICS`, `ENABLE_VR_MODE`, `ENABLE_AI_FEATURES` (config.ts, constants/index.ts, .env.example, CLAUDE.md env table)
- Storage keys: `STORAGE_KEYS.USER`, `TOUR_DRAFTS`, `VIEWER_PREFERENCES` (queryKeys.ts)

### Tests

- Updated: `viewerStore.test.ts`, `authStore.test.ts` (register/setTokens/setLoading/setError suites removed), `uiStore.test.ts` (setSidebarCollapsed removed)
- Added: `Header.test.tsx` (search submit navigates with `?search=`; notifications empty state + renders WS item with unread badge), `SettingsPage.test.tsx` (custom-domains section, empty state, dialog opens), `HotspotEditorModal.test.tsx` (Upload video button; mocked `VideoUploader` fills the URL field; manual input fallback)
- Validation: `npx tsc --noEmit`, `npx eslint` on changed files, `npx vitest run` — see run results at the time of writing (rerun after concurrent agent churn)

### Coordination notes

- Touched `ToursPage.tsx` (additive param seeding) and `HotspotEditorModal.tsx` (video upload button) — both were unmodified by other agents when edited; the changes are additive and do not conflict with W3c/W3a work. `GuidedCapturePage.tsx` was **not** modified.
- `HotspotEditorModal` renders `DialogContent` without a `Dialog` root in `TourEditPage` (TourEditPage.tsx:1259) — Radix throws without the context; pre-existing, outside W3d's file ownership, flagged for the editor owner.
- Follow-up: `docs/technical/accessibility.md` still cites removed hooks (`useKeyPress`, `useEscapeKey`, `useClickOutside`) — docs/ tree owned by the parent agent.
## Fixed by W3a

Tour-editor cluster fix pass on `web/` (E-1, E-2, E-6, E-9, E-10 + store de-slop). No commits made.

| Error | One-line summary | Key files |
|---|---|---|
| E-1 (CRITICAL — editor stale store) | Added `mergeScenes` store action + a TourEditPage effect watching the `[SCENES, tourId]` query; every scene/hotspot mutation that invalidates the query (create/update/delete hotspot, scene add/delete/reorder, drag, AI applies) now lands in `currentTour.scenes` without a reload — viewer markers, ScenePanel, HotspotPanel, and the scene-delete recovery effect all re-render (fresh scenes/hotspots array references) | `stores/tourEditorStore.ts` (`mergeScenes`), `pages/tours/TourEditPage.tsx` (sync effect) |
| E-2 (publish/unpublish toolbar staleness) | Publish/Unpublish `onSuccess` now patches the store's status (`updateTourDraft` + `markAsSaved`, guarded on `!hasUnsavedChanges`) so the badge and Publish/Unpublish button flip immediately; unpublish also gained the missing error toast | `pages/tours/TourEditPage.tsx` (publishMutation/unpublishMutation) |
| E-6 (partial AI-apply failure skips refresh) | All three AI apply handlers switched to `Promise.allSettled`; the scenes query is always invalidated (successful parts persist in the UI) and partial failures surface as a warning toast with per-count details | `pages/tours/TourEditPage.tsx` (handleApplySceneAnalysis/Descriptions/HotspotSuggestions) |
| E-9 (Save disabled without visible reason) | The hotspot validation error now renders persistently above the footer (any active tab, `role="alert"`) instead of only inside the Content tab | `components/features/HotspotEditorModal.tsx` |
| E-10 (Settings Cancel doesn't discard) | Sync effect now resets the form whenever the dialog opens; deps are the persisted field values + `open` (not the `tour` object, whose identity changes on every scenes merge) | `components/features/TourSettingsPanel.tsx` |
| E-15 adjacent (dead code) | Removed from `tourEditorStore.ts`: deprecated draft mutators (add/update/removeSceneDraft, reorderScenes, add/update/removeHotspotDraft), `discardChanges`, and the undo/redo engine (undo/redo/canUndo/canRedo, `past`/`future`, `HISTORY_LIMIT`); removed Ctrl+Z/Ctrl+Y undo/redo keyboard shortcuts from TourEditPage | `stores/tourEditorStore.ts`, `pages/tours/TourEditPage.tsx` |
| Extra — hotspot selection | HotspotEditorModal selects the created/edited hotspot (`selectHotspot`) on save success so the user sees context in the viewer and HotspotPanel | `components/features/HotspotEditorModal.tsx` |
| Extra — saving state | Settings/branding/floor-plan saves now set an `isSavingSettings` state surfaced via the panels' `isLoading` prop | `pages/tours/TourEditPage.tsx`, panels |

### Tests

- Updated `src/test/stores/tourEditorStore.test.ts` (23 tests): removed dead-action/undo-redo suites, added `mergeScenes` suite (new array reference, preserves other fields, preserves draft/unsaved state, no-op without a tour, keeps selection).
- Added `src/test/components/TourSettingsPanel.test.tsx` (1 test): Cancel discards edits — edit → cancel → reopen shows persisted values.
- Added `src/test/components/HotspotEditorModal.test.tsx` (2 tests): mutation-sync contract — after a successful create/update the store's scenes contain the new/updated hotspot and it is selected (mocked `toursApi` + a `ScenesSync` harness mirroring TourEditPage's merge effect).

### Validation (all green)

- `npx vitest run src/test/stores/tourEditorStore.test.ts src/test/components/TourSettingsPanel.test.tsx src/test/components/HotspotEditorModal.test.tsx` → 26/26 pass; full `npx vitest run` → 36 files / 367 tests pass
- `npx tsc --noEmit` → clean
- `npx eslint` on TourEditPage, tourEditorStore, TourSettingsPanel, ScenePanel, HotspotPanel, HotspotEditorModal → clean

### Coordination notes

- `HotspotEditorModal.tsx` was concurrently modified by W3d (VideoUploader in the video type block) — my edits (mutation onSuccess selection, persistent validation error, store import) were applied around it and preserve it; both changes are additive.
- `docs/FEATURES_AND_USER_FLOWS.md` known-gap lines for the editor-stale-store and settings-Cancel were annotated **FIXED**, and the "undo/redo operate on the store's capped undo stack" expected-behavior line was updated (engine removed).

## Fixed by W3g

**Cross-app embed parity + CI** — closed all 7 rows of the "Embed parity divergence table" above and replaced the self-referential mobile test with a shared golden fixture.

- **Canonical contract (new):** `docs/embed-parity-golden.html` (repo root) pins the exact default iframe snippet. Placeholders: `__VIEWER_BASE__` (web resolves the embedding page origin; mobile uses `Env.viewerBase`) and `__TOUR_ID__`. Default height `500` → `height="500px"`; booleans lowercase `true|false`; full param surface `scene, autoplay, navbar, minimal, autohide, fullscreen, vr, rotate, branding` (web's documented order/format in `web/docs/features/player-embed.md`); iframe attribute template unchanged (already byte-identical).
- **Mobile** `mobile/app/lib/features/share/domain/embed_code.dart`: full param surface with nullable args on `generateEmbedUrl` (null → omitted, mirrors web's raw generator) and web's DEFAULT_OPTIONS on `generateEmbedCode` (all 8 params emitted by default); height now `500px`; removed `_escapeHtmlAttr` (web emits the raw URL; tour ids are server-minted UUIDs) — resolves rows 1, 2, 3, 5, 6, 7.
- **Tests:** `mobile/app/test/embed_code_test.dart` reads `../../docs/embed-parity-golden.html` (relative to package root `mobile/app`) and asserts byte equality; `web/src/test/utils/embedCode.test.ts` reads `../docs/embed-parity-golden.html` via `process.cwd()` (web/) — `new URL(..., import.meta.url)` is rewritten by Vite to a dev-server URL under jsdom and `?raw` imports outside the project root are denied, so a CWD-based fs read is the CI-robust option. Both suites pass; each fails loudly if the other side drifts.
- **CI:** `ci.yml` e2e-smoke now runs on every web-touching PR (was manual-dispatch-only) with dummy `VITE_SUPABASE_URL`/`VITE_SUPABASE_PUBLISHABLE_KEY` baked into the build — `supabaseAuth.ts` throws at import when unset, which blanked every page and made the smoke fail even without a backend. Verified locally: all 13 auth+landing chromium specs pass with no backend. `harness.yml` gained a golden-presence step; both workflows trigger on `docs/embed-parity-golden.html` and carry comments documenting the enforcement.
- **Root `AGENTS.md`** contract sentence now names the golden fixture and both asserting suites; `web/docs/features/player-embed.md` notes the canonical `true|false` emission and the fixture.
- **Validation:** `vitest run src/test/utils/embedCode.test.ts` 45/45 pass; `tsc --noEmit` clean; `flutter test test/embed_code_test.dart` 6/6 pass; `flutter analyze` reports only pre-existing issues in `main.dart:109` (cold-start deep links) and `upload_queue.dart` (unused import/field) — none in changed files; mobile harness scripts pass. Full web suite still has pre-existing failures in `ForgotPasswordPage/PublicTourPage/RegisterPage/Header/EmbedTourPage` tests (present with this change stashed — parent's WIP, unrelated).
## Fixed by W3e

**Mobile core-reliability cluster** — closed focus-path verdicts (a)-(h) of the "Mobile: Auth, Assets, Capture, Stitch, Queue, Settings" section. All fixes live in files owned by W3e (models, upload queue, api client, local store, capture controller, asset detail screen); `main.dart`/`asset_providers.dart`/room list/generate-3d are untouched (coordination notes at the bottom).

- **(a) Failed-stitch dead end — FIXED.** New `retryStitch()` (`capture_controller.dart:41-86`) re-runs the stitch ladder for a failed asset with frames but no panorama, then enqueues the upload; returns `null` or a user-facing `"Stitching failed: <reason> — try re-capturing"`. The detail screen's Retry button routes there (`asset_detail_screen.dart:_retryUpload`, label "Retry stitching & upload") and shows the message via snackbar. The queue's presign step now throws a readable `StateError` ("The panorama file is missing from this device (stitching did not complete). Delete this scan and re-capture it.") that surfaces through `lastError` (`upload_queue.dart` presign case; same for rooms).
- **(b) Expired Cloudinary presign on crash-restart — FIXED.** Presigns persist `presignedAt` (epoch-ms) (`upload_queue.dart` presign cases); `_presignStale()` (`upload_queue.dart:468-476`) treats absent/>55-min signatures as stale; `_advance` and `_advanceRoom` re-issue the signature before continuing at `putCloudinary`/`confirm` on every resume — not only enqueue/retry. `_resumeStep` now also clears `presignedAt`.
- **(c) Queue failures invisible — FIXED.** `UploadQueue.watchJob(assetId)` exposes a live per-asset job stream backed by LocalStore's watcher (`upload_queue.dart:76-82`). Backoff persists `nextRetryAt` so the detail screen renders "Upload paused — retrying in N s" with the last error (live countdown ticker), and terminal failures show the actual error text (truncated to 220 chars) (`asset_detail_screen.dart:_QueueStatus`). No `asset_providers.dart` change needed.
- **(d) Auth expiry during upload — FIXED.** `api_client.dart` exposes `authExpiredStream` (fires once per expiry episode when the single-flight 401 refresh fails, reset on the next authed success). The queue holds affected jobs in a new `waiting-auth` state instead of burning attempts (`_failWithBackoff` auth check, `upload_queue.dart:428-438`); `pump()`/`_drain` resumes `waiting-auth` jobs via `_resumeStep` on the next pump (app start, connectivity return, re-auth) and a still-expired session re-holds them. The detail screen shows a "Session expired — please sign in again" banner + Sign in (→ `/signin`), plus a per-asset auth-hold notice.
- **(e) Orphaned capture frames — FIXED (logic; call pending).** `sweepOrphanedCaptures({store, docsDir, maxAge})` (`capture_controller.dart:89-130`) deletes `Documents/captures/<ts>` dirs older than 24h (age from the epoch-ms dir name, mtime fallback) with no asset/room path reference. **W3f must call it once at startup in main.dart after `LocalStore` is constructed** (one additive line, e.g. `unawaited(sweepOrphanedCaptures(store: store));`) — main.dart was not modified by this pass (owned by W3f).
- **(f) LocalStore wrong-shape quarantine — FIXED.** `readAll` now validates shape per collection (top-level `List`; every entry a Map) and catches `FormatException` **and** `TypeError`, quarantining the file to `.corrupt-<ts>` and returning `[]` (`local_store.dart:_quarantineAndReset`). The assets stream and queue pump no longer die on valid-JSON-wrong-shape files; `watch` emits `[]` instead of hanging.
- **(g) Room failure invisibility — FIXED.** `Room.status` (`'uploading'|'ready'|'failed'`, null = not started) and `Room.lastError` added (`models.dart`). `_stitchRoomAndUpload` sets `uploading` before work, `ready` on stitch success, `failed` + reason on stitch failure (`capture_controller.dart`). `_advanceRoom` saves `status: 'ready'` on scene creation and its `_failWithBackoff` gets an `onGiveUp` that marks the room `failed` with the error (`upload_queue.dart` room catch). **W3f:** `room_list_screen.dart:96-118` should render `room.status == 'failed'` (with `lastError`) instead of "Uploading…" for any room without `remoteSceneId`.
- **(h) Cloud re-stitch silently skipped — FIXED.** `uploadFrames` counts missing local frames into `missingFrames`; `requestStitch` now: ≥2 URLs → cloud stitch + `ready`; <2 URLs with missing frames → asset `failed` with `"Only <n> of M frames uploaded — please re-capture"` in the job's `lastError`; <2 URLs with nothing lost → `ready` + logged skip reason (`upload_queue.dart`). Bonus: `enqueue` seeds `presign`+`tourId` when `asset.remoteTourId != null` so a re-enqueue never re-creates an existing tour.
- **DE-SLOP:** removed dead `ShareLink.embedCode` and unused `AssetType.lidar` from `models.dart`. `AssetStatus.processing3d` is still read-but-never-set — **W3f contract:** `generate_3d_screen.dart` should `saveAsset(fresh.copyWith(status: AssetStatus.processing3d))` while the job is `processing`, then `ready`/`failed` on completion (tracked TD-018).

**Tests added** (all in the three owned test files):
- `capture_controller_test.dart`: retryStitch success (re-stitch → enqueue → ready), retryStitch failure message + asset stays failed, retryStitch with no frames, sweepOrphanedCaptures (old+unreferenced swept, fresh kept, referenced kept).
- `upload_queue_test.dart`: stale-presign resume re-issues the signature, fresh-presign resume doesn't, enqueue-with-tour never re-creates a tour, auth-expired hold (waiting-auth, 0 attempts) + resume, missing-panorama readable failure, <2-frames-with-missing → failed + message, <2-frames-without-loss → ready + logged reason, room terminal failure marks the room failed (8 attempts), room success sets `ready`, `watchJob` emits job updates.
- `local_store_test.dart`: wrong-shape top-level object quarantined, list-with-non-objects quarantined, both collections recover after quarantine, `watch` survives wrong-shape JSON.

**Validation:** `flutter analyze` → no issues; `flutter test` → all W3e-owned tests pass (the 3 owned files: 32/32). Full-suite runs show 10-11 failures, all in **W3f's new in-flight files**, unrelated to this pass: `test/deep_links_test.dart` (8: test data uses custom scheme `360tours://` which starts with a digit and is rejected by `Uri.parse` — invalid per RFC 3986) and `test/hotspot_editor_test.dart` (2: `resolveMainSceneId` type error in `hotspot_editor_screen.dart:69` and a destination-filter/test mismatch) — W3f to fix. `./scripts/check_docs_harness.sh` and `dart run scripts/check_architecture.dart` pass (soft line-count warnings only on 5 files incl. 3 owned).

**Coordination notes for W3f:** (1) call `sweepOrphanedCaptures(store: store)` from main.dart startup; (2) render `Room.status`/`lastError` in room_list_screen; (3) set `AssetStatus.processing3d` in generate_3d_screen; (4) fix deep_links_test custom scheme + hotspot_editor failures (their files, not touched here); (5) `asset_providers.dart` untouched — all new state lives in `asset_detail_screen.dart`/`upload_queue.dart`; (6) `docs/FEATURES_AND_USER_FLOWS.md` not edited by this pass (outside ownership) — the room-list AC1 "eventually shows Uploaded" and detail-retry criteria now hold on the model/queue side and need doc sync once W3f wires the room-list rendering.
## Fixed by orchestrator (Phase-4 e2e validation)

**Web auth cold-load race — users with valid sessions dumped on /login (NEW: found during hermetic e2e bring-up).**

Symptom: with a stored Supabase session, direct navigation to a protected route (`/tours/:id/edit`, `/tours/create`) landed on `/login` even though `GET /api/v1/users/me` succeeded (200×3) and the store flipped `isAuthenticated: true` ~100 ms after the redirect. Root cause was three compounding defects:

1. **Store booted with `isLoading: false`** (`authStore.ts`). The first render therefore mounted the RouterProvider and `ProtectedRoute` rendered `<Navigate to="/login" replace>` before `AuthInitializer`'s effect ran `checkAuth()`. The router then sat on `/login` while auth completed; nothing redirects an authenticated user away from the login page.
2. **`mapEvent` collapsed `INITIAL_SESSION` into `SIGNED_IN`** (`supabaseAuth.ts`) — and auth-js 2.95 additionally emits a raw `SIGNED_IN` from `_recoverAndRefresh` at boot. Every cold load with a stored session therefore triggered the listener's "hydrate user" branch (a third `/users/me` call) — harmless per se, but wrong event semantics.
3. **`checkAuth` read tokens before the async boot restore settled** — `cachedSession` is populated asynchronously by `supabase.auth.getSession()` at module import; `getTokens()` could return null during the window, silently signing a valid-session user out (this race flips run to run; it was the original reason the hermetic specs flaked between "3× /users/me fired" and "0 requests fired").

Fixes:
- `supabaseAuth.ts`: exported `sessionReady: Promise<void>` (the boot-time `getSession()` restore, now with the module-level `void supabase.auth.getSession().then(...)` refactored into it); `checkAuth` awaits it before reading tokens.
- `authStore.ts`: initial `isLoading: true` (boot starts in the "checking" state, so `AuthInitializer` gates the router on the spinner and `ProtectedRoute` only redirects after `checkAuth` conclusively settles).
- `supabaseAuth.ts`: `mapEvent` now maps `INITIAL_SESSION` → `'INITIAL_SESSION'` (added to `SupabaseAuthEvent`); the listener's token-hydration runs for any session-bearing event, but the user-fetch only on genuine `SIGNED_IN`.
- Tests: `authStore.test.ts` initial-state assertion updated (`isLoading: true`, asserted against `getInitialState()` since the shared beforeEach resets to an idle state); e2e `tour-edit.spec.ts` scene-selection expectation updated (first scene is auto-selected on load — the W3a select-after-save behavior); e2e `ai-features.spec.ts` locators switched to exact/substring-safe matching (`'Tour Generation'` collided with the `'AI Tour Generation'` dialog heading; `/Processing/` collided with the `Cancel Processing` button).

Validation: full chromium e2e suite **61/61 pass** (was 52 pass / 9 fail at the previous cutoff — all 9 hermetic mocked-auth specs now green); vitest **396/396**; `tsc --noEmit` clean; `eslint` clean. The debug-spec scaffolding used to isolate the race was removed.

## Code-review fix pass (42 verified findings, web + mobile)

Source: a high-effort review of the whole monorepo (4 finder angles, one independent
verifier per candidate location): 48 candidates, 42 verified, 6 refuted. All 42 are
fixed. Highlights and the checks that now protect them:

**Production breakage.**
- *Uploads sent JSON, not multipart.* The axios instance default
  `Content-Type: application/json` made axios 1.18 `transformRequest` serialize any
  `FormData` with `JSON.stringify(formDataToJSON(data))`, so every file was dropped
  (`{"file":{},…}`). Bulk scene upload, floor plans, profile image and AI tour
  generation were all affected. The request interceptor now clears the content type
  for `FormData` bodies so the platform emits the boundary; the two hand-set
  `multipart/form-data` headers were removed (they omitted the boundary).
  Guard: `src/test/api/upload.test.ts` asserts the adapter receives a `FormData`
  instance, never a string, and that ordinary object bodies keep the JSON type.
- *The auth bootstrap gated every public route.* The Phase-4 fix above put the whole
  router behind `authStore.isLoading`; that also blocked `/view/:id`, `/embed/:id`,
  `/view3d/:id` and the landing page, which are anonymous by contract — a slow or
  failing `GET /users/me` blanked an embedded viewer for the entire retry window.
  The gate moved to the routes that actually depend on the session (`ProtectedRoute`,
  `RootRedirect`); `isLoading: true` at boot is unchanged, so the cold-load race the
  Phase-4 entry describes stays fixed.
  Guard: two e2e specs load `/view/:id` and `/embed/:id` with `/users/me` stalled.
- *Mobile upload jobs parked forever.* A 401 held the job on `waiting-auth` and
  `_drain` released it every pass, so the terminal branch was unreachable: the room
  row read "Uploading…" indefinitely with no retry, no delete and no error. Holds are
  now bounded (`_maxAuthHolds`), any successful call clears the budget, and the room
  tile renders the parked state ("Paused — sign in to resume") as well as a
  pre-enqueue stitch failure (`room.status == 'failed'`, the open **W3f** item above).
  Delete is now available in every state.
- *Duplicate remote resources on retry.* `_advance` re-entered `case 'createTour'`
  after a throw that followed a successful POST (the backoff path never runs
  `resumeStep`), the room pipeline could re-POST `createScene`, and `enqueueRoom`
  rewound a completed job to `presign`. All three are guarded and covered by
  `upload_queue_test.dart`.
- *Silent infinite auto-capture loop.* `captureFrame` swallowed every exception and
  returned to `aiming`, so a persistent `takePicture()` failure re-fired every 400 ms
  forever with nothing shown. It now logs, counts consecutive failures and stops on
  `CapturePhase.error` with a user-facing reason.
- *WebSocket zombie reconnects.* The connect effect's cleanup closed the socket
  without invalidating the connection id, so `onclose` passed the stale-connection
  guard and opened a fresh socket after unmount. Guard:
  `src/test/hooks/useWebSocket.test.ts`.
- *Login destroyed a valid session on a transient error.* `login`/`loginWithPassword`
  ran `authApi.logout()` for any thrown error, including a 5xx from
  `completeSession`'s `/users/me` — the opposite of the store's own `isAuthError`
  rule. Guard: two cases in `authStore.test.ts`.

**Hardening.** Return-path allowlists resolve against the origin (`/\evil.com`
normalizes to a cross-origin URL and previously passed; `utils/url.ts` +
`url.test.ts`); the embed's `postMessage` guard checks sender **and** origin again;
`embed.js` compares a real origin and owns a per-instance allowlist; the JS embed
snippet cannot be closed by a `</script>` in an id; AI hotspot suggestions reset on
scene change and apply to the analyzed scene; 429 retries are idempotent-only with
their own budget; the public analytics beacon no longer attaches a Bearer token;
`initial_view: null` no longer throws inside the viewer init; the password-reset flow
is enumeration-uniform (same notice, same step, no dispatch for unknown identifiers);
the JSON-LD `@type` is a real schema.org term again.

**Dedup / docs.** One `escapeHtml`; `usePublicViewer` + `utils/publicViewer` replace
the duplicated scaffolding in `PublicTourPage`/`EmbedTourPage` (guarded by new e2e
assertions on the embed's `ready`/`sceneChange` contract); five marker templates
collapsed to one spec table (icon geometry and colours byte-compared against the
previous implementation); `upload_step_rules.dart` extracts the queue's pure resume /
staleness / auth-expiry rules with `upload_step_rules_test.dart`; `web/CLAUDE.md`,
`web/DESIGN.md`, `docs/technical/seo.md`, `mobile/docs/RELIABILITY.md`,
`docs/FEATURES_AND_USER_FLOWS.md` and the mobile feature map corrected.

**Landing de-slop** (design-law findings): eyebrow kickers, icon tiles, hover-lift,
gradient orbs, floating particles, the hero pill badge, pill+glow CTA buttons and the
float/pulse-glow animations removed; mono is system-only; the Clash Display decision
is recorded in `DESIGN.md` as an open item rather than swapped. Two contrast bugs were
found while checking the result: `.landing-headline` is unlayered CSS so it beat
Tailwind's `text-white`, painting the dark sections' headings near-black on near-black
(fixed), and the CTA trust line sat below AA (raised to `white/60`).

**Pre-existing issues found and not changed.** `lg:grid-cols-[1.1fr,1fr]`
(`HeroSection`) compiles to invalid CSS — Tailwind v4 needs `_`, not `,` — so the hero
has silently been single-column; restoring the two-column split is a design decision,
not a mechanical fix. The numbered-steps-on-a-rail composition in `HowItWorks` and its
giant ghost numerals are still named design-law tells. `npm run build` was already red
at HEAD (`RegisterPage.tsx:246` literal-type error that `npm run type-check` does not
catch); fixed in passing.

**Validation.** web: `npm run test:run` 418/418, `npm run build` clean,
`tsc --noEmit` clean, `eslint` clean, chromium e2e 52/52 (run with `E2E_PORT` — the
config is now port-overridable because Playwright's `reuseExistingServer` will happily
point the suite at a foreign dev server on :3000; local runs also need
`VITE_SUPABASE_URL`/`VITE_SUPABASE_PUBLISHABLE_KEY`, which are empty in `.env.example`
and make every spec render a blank app without them). mobile: `flutter analyze` clean,
`flutter test` 88/88, `check_docs_harness.sh` and `check_architecture.dart` pass.
Each new test was confirmed to fail with its fix reverted.

## 2026-10-16: mobile contract pass (tours mobile, pass A)

Adopted the backend contract changes (contract-audit `contract-changelog.md`
sections 1, 4, 8 and gate 11.2) in `mobile/app`. Behaviour changes:

- Every response is a typed DTO (`lib/core/models/api_dtos.dart`); every failure is an
  `ApiException` read from `{error:{code,message,details}}`; lists follow `next_cursor`;
  wire enums are generated (`tool/gen_enums.py`) and an unknown value reads as null.
- Requests carry declared keys only: no `order_index`, `folder_type` `tour_original`,
  `file_size` required, hotspot edit is one `PATCH /hotspots/:id`, names cut to 255.
- Upload queue: the main scene id is stored on the asset (no `__main__` sentinel, a done
  job never creates a second scene); `Idempotency-Key` on tour and scene creates; a 4xx
  other than 408 and 429 fails the job at once; the cloud stitch outcome is read from
  `GET /ai/jobs/:id` (`awaitStitch`); startup and sign-in sweep for stuck uploads.
- Local store: schema header, bounded quarantine, owner filter before parse, strict models.
- Known errors left: floor plans cannot be created from the app (TD-020); the backend
  ignores `Idempotency-Key` on tour and scene create (TD-021); quarantined data has no
  restore UI (TD-022); the local store is not purged on sign-out (TD-023).

Fixtures come from the backend's Pydantic models (`tool/api_fixtures.py`); regenerating
them on 2026-10-16 changed nothing. Validation: `flutter analyze` clean, `flutter test`
(see `contract-audit/handoffs/C-tours-mobile.md` for the count), `check_docs_harness.sh`
and `check_architecture.dart` pass.

## 2026-10-16: mobile contract pass (tours mobile, pass B)

Second pass over `mobile/app` against the same contract changes. Re-checked every ledger
id of the slice against the code and the tests, then closed the gaps that pass A left:

- Required response fields are strict: a page without `has_more`, a tour without `status` or
  `visibility`, a hotspot without `type` or `is_active`, a job without `status` or `progress`
  is `BAD_RESPONSE`, not a default. `GET /tours/{id}` public shape has a fixture and a test.
- Quarantined data has a way back: `recoverQuarantined` restores records and files that this
  build can read, at start and after sign-in (TD-022 closed).
- Sign-out empties the image caches (`purgeAccountCaches`). The local store is kept (TD-023).
- `Env.apiRoot` follows `API_BASE` when `API_ROOT` is not set.
- Known errors left: floor plans cannot be created from the app (TD-020); the backend ignores
  `Idempotency-Key` on tour and scene create (TD-021); the local store is not purged on sign-out
  (TD-023).

Validation: `flutter analyze` clean, `flutter test` 250 passed (pass A: 234), `gen_enums.py
--check` clean, `api_fixtures.py` re-run (one new fixture), `check_docs_harness.sh` and
`check_architecture.dart` pass.

## 2026-10-18: AI-first tour creation (linking quality + floor plan from tour)

Closed the gap that made the AI-first flow untrustworthy rather than incomplete: the whole-tour
AI path existed, but a creator could not see whether the rooms were actually linked, and a tour
with no uploaded plan had no plan at all. Shipped end to end (backend → web → mobile):

- **Linking quality report.** `graph_summary` (`tour_ai/spatial.py`) counts scenes, links,
  rooms without links, one-way links, unreachable scenes, doorways with no matching room and
  doorways whose room was left unlinked, and writes a warning line for each. `generate_tour` and
  `optimize_tour` now return it as `spatial_summary`.
- **Re-run linking on an existing tour.** `POST /ai/tours/{tour_id}/connect-spatial` deletes the
  job's own previous auto hotspots (hand-placed ones are kept) and re-links the tour.
- **Schematic floor plan from the tour.** `POST /tours/{tour_id}/floor-plans/generate` +
  `tour/floorplan_layout.py` (deterministic grid placement, doorway openings, Pillow PNG with a
  "schematic, not to scale" footer) + `tour/floor_plans.generate_floor_plan` (Cloudinary upload,
  creates or replaces the `Estimated layout (AI)` row). No migration: the plan is a normal
  `floor_plans` row and stays editable.
- **Web.** Wizard review step shows Room Connections (counts + warnings) and offers "Sketch
  plan"; the editor gained "Connect Rooms with AI" (`ConnectRoomsDialog`, job-monitored, reports
  warnings, invalidates scenes/hotspots/tour) and "Generate from tour" inside the floor-plan
  dialog (confirms before discarding unsaved edits). Contract synced (`npm run api:sync`,
  `api:types`).
- **Mobile.** The floor-plan screen generates a plan (app-bar action + empty state), refetches,
  and snackbars the estimate note; markers now render as numbered pins with a legend that opens
  the scene's hotspot editor; `FloorPlanDto` carries `markers` (`FloorPlanMarkerDto`). TD-020 is
  now partly done (measured LiDAR plans remain open).

### Self-review pass on this work (same day, after the numbers below)

A read-every-line audit of the shipped slice found five real defects. Each fix carries a test that
fails without it (checked by reverting the fix and re-running):

1. **CRITICAL — the linking-quality report never reached the client.** `graph_summary` returned the
   report and `update_job_status` passed it as `spatial_summary`, but none of the three result
   models (`TourGenerationResult`, `OptimizeTourResult`, `SpatialConnectResult`) declared the key,
   and Pydantic's default `extra="ignore"` drops undeclared keys in `validate_ai_result` before the
   result is stored. So `ai_jobs.result` never carried the summary, the web reader got null, and
   both the wizard's Room Connections block and the Connect Rooms warnings were dead code in
   practice. Fixed with a `SpatialGraphSummary` model declaring all eight keys
   (`app/schemas/tour.py`) plus the field on all three result models.
   `test_spatial_summary_survives_result_validation_for_every_spatial_job_type` pins the round trip
   for each job type; `test_graph_summary_reports_only_keys_the_result_model_declares` fails the
   moment `graph_summary` grows a key the model does not declare.
2. **Connect Rooms fell back to its pre-run screen after a finished run.** With no readable report
   the dialog rendered the start state again ("N scenes will be analysed" + Connect Rooms), which
   reads as "nothing happened". Now a finished run without a report shows an explicit notice and
   Re-run. `ConnectRoomsDialog` had **no test file**; added `src/test/components/ConnectRoomsDialog.test.tsx`
   (5 tests: job start, report rendering with warnings, no-report notice, zero-room report, failed
   job reason).
3. **Mobile floor-plan pins collapsed into one band.** The `Align` children sat in a loose,
   unbounded `Stack`, so the overlay shrink-wrapped to the pin height and every pin rendered
   within ~28 px of the top instead of at its stored x/y. Fixed by putting the pins in
   `Positioned.fill(child: Stack(...))`; `a pin sits at the marker percentage of the drawing`
   asserts a pin centre lands at the stored percentage.
4. **`graph_summary` blamed the wrong thing.** A doorway whose room type has a scene but whose link
   the matcher refused (stairs with no counterpart, a duplicate target) was reported as "leads to
   rooms without a scene". Split into `unmatched_openings` (no scene of that room type at all) and
   new `unlinked_openings` (scene exists, no link placed), each with its own warning line.
5. **`spatial_summary` was `{}` when a run skipped spatial linking**, so "no linking was attempted"
   was indistinguishable from "linked nothing". It is now null, and the reader treats a report of
   zero analysed rooms as no report.
6. **The OpenAPI path baseline was never updated**, so
   `tests/unit/app/test_app_composition.py::test_openapi_paths_match_refactor_baseline` failed
   (it is a whole-app characterization test, not one of the tour suites the first pass ran).
   `tests/fixtures/openapi_path_baseline.json` now carries
   `/api/v1/ai/tours/{tour_id}/connect-spatial` and `/api/v1/tours/{tour_id}/floor-plans/generate`
   and equals the live path list exactly.

Also in this pass: the connect-spatial route gained its missing API coverage
(`tests/api/test_ai_spatial_connect_api.py`, 3 tests — queues a `spatial_connect` job, scopes it to
the tour, 404s for a non-owner, requires auth) and the dead no-op `QUERY_KEYS.HOTSPOTS`
invalidation was removed from `handleRoomsConnected`.

Verification: backend `uv run pytest` on the touched suites — 94 passed (layout engine 9, graph
summary 7, generate endpoint 4, connect-spatial endpoint 3, tour contract 52, plus the surrounding
tour/AI suites) and `tests/unit/app/test_app_composition.py` 6 passed after the baseline update;
`ruff check app/ tests/` clean, `docs/openapi.json` regenerated and `--check` reports in sync,
`validate_docs_contracts.py` passed (`tour/floorplan_layout.py` registered). Web
`npm run type-check`, `npm run lint`, `npm run build` clean; `npm run test:run` — 66 files / 625
tests pass (aiResults summary parsing, wizard review warnings + sketch plan, floor-plan generate
action incl. the unsaved-edits confirmation, Connect Rooms dialog). Mobile `flutter analyze` clean,
`flutter test` — 263 passed (new `floor_plan_screen_test.dart`: markers, legend navigation, pin
geometry, generate from empty state and app bar, server-reason failure), `check_docs_harness.sh` and
`check_architecture.dart` pass. Criteria that need a live backend or a device (a real Cloudinary
upload of the generated PNG, a real spatial job on the hosted API) are NOT-RUN(b) — the traced paths
and the mocked/unit coverage support them.

**Known gap, deliberate:** mobile shows the generated floor plan and edits navigation links in the
hotspot editor, but not the linking-quality report. The mobile app has no whole-tour AI generation
flow (`generate_tour` is web-only; mobile's only AI job is cloud stitching), so there is no job
result carrying `spatial_summary` to render there.

**Pre-existing failures, not from this work (reported, not fixed):** the whole backend suite was run
and every failure has one root cause — the local test database's `visit_status` enum has not had
`supabase/migrations/20261014000100_enum_labels_to_values.sql` applied, so it lacks `requested`:
`tests/unit` 2722 passed / 6 failed / 12 errors, `tests/api` 681 passed / 25 failed / 2 errors, all
`invalid input value for enum visit_status: "requested"`. That migration and the `VisitStatus`
member rename in `app/models/enums.py` are uncommitted work in progress on the visits/engagement
surfaces, untouched by this change; applying the migration to the local test database is left to
its author.

# Verification Log — Capture stitch replay (tours v2 WS1 M1.0)

Dates: 2026-12-15 and 2026-12-16. Code: `360ghar-backend/app/services/capture_stitch/` (commits `1dc3a36`..`5141732` and later on `refactor/untangle-2026-12-15`). Plan: `360ghar-backend/docs/superpowers/plans/2026-12-15-capture-replay-harness.md`. Contract: `docs/capture-log-v1.md`.

**Tests:** `uv run python -m pytest -q tests/unit/services/capture_stitch/` — 54 passed (with and without the repo conftest). `uv run ruff check app/`, `uv run mypy app/services/capture_stitch/` and `uv run python scripts/validate_docs_contracts.py` pass.

**Seed-set evaluation** (2026-12-16, deterministic alignment). Synthetic captures from the first 20 seed panoramas (`360ghar-backend/seed_data/hardcoded/properties/`, sorted, 1774×887 WebP, git-ignored), seed noise ±1° jitter + 2° drift, replay at 2048 px wide. Command (in `360ghar-backend`): `uv run python scripts/eval_capture_stitch.py --limit 20 --camera <main|ultrawide> --out <dir>`. Targets from the plan: median truth error < 0.3°, median coverage ≥ 0.98.

| Camera | Frames | Failed | Truth error mean (median / max) | max_main (median / worst) | Main-component fraction (median) | Coverage (median / min) | Overlap diff, grey (median / max) | Seam residual mean / worst p95 at 8192 | Status |
|---|---|---|---|---|---|---|---|---|---|
| main (480×640, f = 470) | 25 | 0 | 0.122° / 0.320° | 0.063° / 0.206° | 0.82 | 1.0 / 0.9993 | 3.28 / 5.47 | 0.60 px / 2.53 px | PASS |
| ultrawide (480×640, f = 250) | 19 | 0 | 0.050° / 0.067° | 0.071° / 0.189° | 1.0 | 1.0 / 0.9997 | 2.35 / 3.41 | 1.64 px / 6.52 px | PASS |

Worst 3 by mean truth error — main: 00102 bathroom 0.320° (components 10 + 8), 00102 master bedroom 0.267° (13 + 5), 00104 bathroom 0.223° (16 + 5). Ultrawide: 00102 living room 0.067°, 00102 bathroom 0.065°, 00101 bathroom 0.057° (one component each). Seed error before alignment: mean 0.77°.

**Full-size mode-A smoke** (2026-12-16, local, not in CI): 25 frames of 4032×3024 with the contract golden's intrinsics, 90° roll (portrait hold), from an 8192 px procedural panorama, replayed at 8192 px: 14.5 s, peak RSS 4.5 GB, one component, coverage 0.9999, truth mean 0.005°, seam residual 0.31 px — PASS. CI runs a reduced version (`test_replay_mode_a_shape`).

**Errors found and fixed:**

| # | Error | Evidence | Fix |
|---|---|---|---|
| 1 | A pair with confidence > 1 and no homography skipped the pose-prior gate and entered the bundle adjustment | 00103 entrance: pair (0, 10), `H` = None; the 22-frame adjustment stayed at the seed poses (pose correction 0.0°, seam residual 22.6 px, truth 0.769°). 00101 bathroom: one frame moved 12.2° | `align._gate_pairs` rejects a pair without a 3×3 homography and decides both directions together (`69056e7`) |
| 2 | `BundleAdjusterRay` refined focal length despite a zero refinement mask, but the composer uses the logged intrinsics | focal 468.7–471.1 after adjustment, logged 470. In the main-component gauge: median max_main 0.102° (Ray) vs 0.078° (Reproj) | `BundleAdjusterReproj` with a zero mask (`69056e7`) |
| 3 | Truth error fitted the global rotation on all frames, so isolated seed poses skewed main-component frames up to 1.5° | 00101 kids bedroom: max 1.54° with an all-frame fit, 0.18° with a main-component fit | Fit on the largest component; report `max_main` and `components` (`d73ce28`) |
| 4 | Alignment was not repeatable: OpenCV's matcher draws from the global RNG | 00103 living room, 16 RNG seeds: 8 runs attached a weakly constrained frame to the main component (max_main 0.91° vs 0.05°) | `align_frames` seeds the RNG; `test_alignment_is_repeatable` (`8cac65b`) |
| 5 | Block gains were estimated on full-resolution placements | 25 × 12 MP frames: 50 s and +3.3 GB at 4096 px; killed (exit 137) at 8192 px | Gains estimated on the 1024 px seam copy, applied at full resolution (`5141732`) |
| 6 | Seam residual cannot see frames outside the match graph | 00102 bathroom (components 10 + 8): seam residual < 1 px | New `overlap_diff_gray` (true / aligned / seed poses: 1.35 / 2.06 / 4.29 on 00102 bathroom) and `main_component_fraction` (`5141732`) |

**Limits.** Synthetic frames come from one centre of projection, so they show no parallax, and the seed panoramas are low resolution. A frame attached by one edge whose inliers cluster in a small area keeps part of its seed error inside the main component; a per-frame constraint check is M1.3 work. Real captures (mode A, mode B, tripod reference) are the M5 device gate in `mobile/docs/exec-plans/active/ws1-m1-0-capture-spike.md`. NOT-RUN(b): no device capture yet.

## Mobile capture lab and `pano_capture` (WS1 M1.0, M0–M3)

Date: 2026-12-16. Commits on `refactor/untangle-2026-12-15` in `360-tours`: `79a58db` (capture log model), `546f3ef` (pose conversion), `de34b31` (Pigeon API), `e1051f3` (Swift modes A and B), `1d297f4` (Capture lab), then review fixes (photo size after the preset applies, interrupted-session guard, landscape check, quaternion normalisation, clock and yaw origin, share again). Plan: `mobile/docs/exec-plans/active/ws1-m1-0-capture-spike.md`.

| Check | Command (from `mobile/app` unless stated) | Result |
|---|---|---|
| App tests | `flutter test` | 434 passed, 1 skipped (existing) — PASS |
| Plugin tests | `cd packages/pano_capture && flutter test` | 3 passed — PASS |
| Analyzer | `flutter analyze` (app and plugin) | no issues — PASS |
| Harness | `./scripts/check_docs_harness.sh`, `dart run scripts/check_architecture.dart` (from `mobile/`) | pass (9 existing size warnings) — PASS |
| Swift compiles | `flutter build ios --simulator --debug` | built in 444 s (first), 15–34 s (incremental) — PASS |
| Device slice links | `flutter build ios --debug --no-codesign` | built `build/ios/iphoneos/Runner.app` in 199 s; no signing material used — PASS |
| Golden parity | `test/capture_log_test.dart` | Dart encoder equals `docs/capture-log-v1.example.json` byte for byte — PASS |

**End-to-end contract check** (local, not in CI). A synthetic capture (`00101` kids bedroom, main camera, portrait, 33 frames of 640×480) was fed through the Capture lab controller with a fake plugin that returns the synthetic frames and poses. The lab's zip and the original synthetic folder were both replayed with `uv run python scripts/replay_capture.py <input> --out <dir> --width 2048` in `360ghar-backend`:

| Field | Synthetic folder | Lab zip |
|---|---|---|
| mode | `synthetic` | `arkit_main` |
| frames / components | 33 / [29, 1, 1, 1, 1] | 33 / [29, 1, 1, 1, 1] |
| pairs kept / rejected | 75 / 37 | 75 / 37 |
| pose correction mean / max | 0.7456° / 1.5853° | 0.7456° / 1.5853° |
| seam residual mean / p95 at 8192 | 0.7197 / 2.2927 px | 0.7197 / 2.2927 px |
| overlap diff (grey) | 2.943 | 2.943 |
| capture duration | 48.0 s | 48.0 s |

All fields other than `mode` are equal — PASS. The Dart log, the boundary mapping, the zip layout and the backend loader agree.

**Not verified here:** the Swift capture paths on a physical iPhone (ARKit high-resolution frames, ultra-wide photos, exposure/white-balance/focus lock, CoreMotion sign conventions). NOT-RUN(b): needs a device. These are M5.

### M5 device gate (human run, to fill)

Per room: mode A handheld, mode B handheld, mode A on a tripod with a nodal slider. Replay each zip at 8192 px (`uv run python scripts/replay_capture.py <zip> --out <dir>`). Targets: pose correction mean < 1°; tracking good ≥ 95 % (A); median time ≤ 90 s (A) / ≤ 50 s (B); `main_component_fraction` ≥ 0.9. Compare `overlap_diff_gray` only within a room.

| Room | Mode | Phone (model) | Frames | Time (s) | Tracking good | Pose correction mean / max | Main-comp fraction | Overlap diff | Seam mean / p95 | Isolated | Coverage | Status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Small bedroom | A handheld | | | | | | | | | | | NOT-RUN(b) |
| Small bedroom | B handheld | | | | | | | | | | | NOT-RUN(b) |
| Small bedroom | A tripod | | | | | | | | | | | NOT-RUN(b) |
| Living room | A handheld | | | | | | | | | | | NOT-RUN(b) |
| Living room | B handheld | | | | | | | | | | | NOT-RUN(b) |
| Living room | A tripod | | | | | | | | | | | NOT-RUN(b) |
| Bathroom | A handheld | | | | | | | | | | | NOT-RUN(b) |
| Bathroom | B handheld | | | | | | | | | | | NOT-RUN(b) |
| Bathroom | A tripod | | | | | | | | | | | NOT-RUN(b) |

## Tours v2 P0: WS0 foundations, WS1 M1.1-M1.2 capture UX and preview, WS7 store readiness, E4 housekeeping, early WS3 links

**Date:** 2026-12-16 to 2026-12-21 (commit dates from `git log` of the lane ranges below).

**Sources:** this section copies the recorded results only. Rows marked "(seed)" are the done tasks of `p0_seed.json` (work done before the continuation run). Rows marked T1 to T10 are the tasks of the continuation run, and rows marked "Fix" are its review-fix pass. The docs step ran no check. No result is changed or upgraded.

**How to read the results:**

- PASS, FAIL and NOT-RUN are the values that each lane recorded.
- Backend `types` gate (`mypy app/`): every run exits 1 with the same 13 errors in 7 files that were there at the lane start `21079e5` (plan S2). The lane recorded this gate as FAIL in T1, T2, T4, T9, T10 and the fix pass, and as PASS (no new error) in T3, T5, T6, T7 and T8. Both values are kept as recorded.
- Expected red steps (tests written before the code) are kept as recorded: backend T9 Step 2 (FAIL, expected), tours-web T3 red run (PASS: the expected red was seen), tours-web T4 red step (FAIL, expected).
- `flutter build apk --debug` (tours-mobile T8, T9, T10) is FAIL (TD-026: `permission_handler_android` needs compileSdk 37). The later commit `eb2f129` changes the SDK; this log has no check result for it.
- Paths: `<tours-v2>` is the orchestration folder of this build, `<old-scratchpad>` is an earlier scratch folder, and `<fvm-3.44.6>` is the local Flutter 3.44.6 install.

**What did not run in P0 (all lanes):** no device run (iPhone, Android phone, VR headset), so the M5 device gate above stays unfilled and no default capture mode is chosen. No deploy and no hosted write (Railway worker, Cloudflare R2, Modal GPU, Cloudinary, Supabase migrations, Cloudflare Workers, store consoles). A read-only live call is recorded in the web-ui T6 row: `pnpm build` prerenders `/faq` and sends `GET /api/v1/faqs/public` to `https://api.360ghar.com`. The web-ui fix-pass `pnpm build` row does not say whether it made the same call. No push and no CI run.

| Lane | Repo | Commit range | Commits | Check rows | PASS | FAIL | NOT-RUN |
|---|---|---|---|---|---|---|---|
| backend | 360ghar-backend | `21079e5..d7258b4` | 25 | 94 | 87 | 7 | 0 |
| tours-mobile | 360-tours (`mobile/`) | `2bab39d..d414f47` | 38 | 88 | 84 | 3 | 1 |
| tours-web | 360-tours (`web/`, `README.md`, `.claude/`) | `2bab39d..8026398` | 22 | 80 | 79 | 1 | 0 |
| vr | 360-vr | `702b255..dd8b74a` | 17 | 37 | 36 | 0 | 1 |
| ghar-app | 360-ghar-app | `20214db..468dcb0` | 15 | 39 | 38 | 1 | 0 |
| web-ui | 360ghar-web-ui | `f90475d..8eb5519` | 13 | 32 | 29 | 0 | 3 |
| admin | 360ghar-admin-dashboard | `ec69c6c..54ff5df` | 23 | 45 | 45 | 0 | 0 |

### Lane: backend (360ghar-backend)

- **Plan:** `360ghar-backend/docs/superpowers/plans/2026-12-16-tours-v2-ws0-foundations.md`
- **Commit range:** `21079e5..d7258b4` (25 commits, 2026-12-16 to 2026-12-18).
- Lane start `21079e5`: full-suite baseline 5395 passed, 2 skipped.
- **Commits after the recorded gates:** None.
- **Run tasks** (this run): T1, T2, T3, T4, T5, T6, T7, T8, T9, T10, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests tests/unit/models/test_tour_v2_models.py tests/unit/schemas/test_tour_v2_schemas.py tests/api/test_tour_v2_fields.py tests/unit/services/test_hotspot_auto_source.py tests/unit/schemas/test_tour_contract.py tests/contract/test_enum_parity.py tests/api/test_tour_round1_api.py tests/api/test_tour_round2_api.py` | PASS | 122 passed, 1 skipped (the PG enum parity case skips without CONTRACT_DRIFT_DATABASE_URL; it passed in the contract run below) |
| T1 | `$G lint` | PASS | ruff: All checks passed |
| T1 | `$G types` | FAIL | Exit 1, but none of the errors comes from T1. The repo run gives 13 errors in 7 files that T1 does not touch: redis.py, jwt_verification.py, openapi.py, mcp/apps_sdk.py, mcp/auth_provider.py, tour_ai/panorama.py, tour_ai/stitch.py. In a like-for-like run (a copy of app/ outside the repo, same venv), HEAD and the working tree give the same 14 errors, all in capture_stitch/. Recorded as S2 in the plan. |
| T1 | `$G drift` | PASS | OK: models match the database. The 1 allowlisted difference is pre-existing; T1 adds no allowlist line. |
| T1 | `CONTRACT_DRIFT_DATABASE_URL=postgresql://test_user:test_password@localhost:55432/drift_db_lane uv run python -m pytest -q tests/contract/test_enum_parity.py tests/contract/test_schema_drift.py` | PASS | 5 passed |
| T1 | `uv run python scripts/generate_openapi.py && git diff --exit-code docs/openapi.json (after commit)` | PASS | 303 paths; no diff after the commit |
| T1 | `uv run python scripts/validate_docs_contracts.py` | PASS |  |
| T1 | `uv run ruff format --check <7 new files>` | PASS | 3 new T1 files were reformatted before the commit |
| T1 | `GATES_DB=test_db_lane $G tests (full suite)` | PASS | 5445 passed, 2 skipped. This is the baseline 5395 at 21079e5 plus 50 new tests, with no new failure. |
| T2 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" tests tests/integration/tour_queue tests/unit/worker tests/unit/core/test_database_pooler_config.py tests/unit/services/test_tour_ai_job_cancel.py` | PASS | 65 passed (run again after the last change) |
| T2 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" lint` | PASS | ruff: All checks passed |
| T2 | `MYPY_CACHE_DIR=<new dir under lanes/backend> GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" types` | FAIL | Exit 1. Same 13 errors in 7 files as the baseline list in S2, so T2 adds no error. A run with the repo .mypy_cache shows 14: the extra app/utils/validators.py:5 'unused type: ignore' comes from the stale cache. Fresh-cache copies of HEAD and of the working tree give the same 13 errors. |
| T2 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" drift` | PASS | Ran because the AIJob.payload model changed. 'models match', 1 allowlisted difference, as before. |
| T2 | `"$G" tests (with no paths: a zsh glob error left the file list empty, so the full suite ran)` | PASS | 5496 passed, 2 skipped, 0 failed (baseline at 21079e5: 5395 passed, 2 skipped). Ran after the last code change. |
| T2 | `"$G" tests tests/unit/models/test_tour_v2_models.py tests/api/test_tour_v2_fields.py tests/unit/schemas/test_tour_contract.py` | PASS | 78 passed (T1 tests, after the payload model change) |
| T2 | `uv run python scripts/validate_docs_contracts.py` | PASS |  |
| T2 | `uv run python scripts/generate_openapi.py && git diff --exit-code docs/openapi.json` | PASS | OpenAPI unchanged |
| T2 | `uv run ruff format --check <files written in T2>` | PASS | 15 files formatted. app/core/config.py and database.py were not format-clean at HEAD; those diffs are in old lines, so I left them. |
| T2 | `.venv/bin/python -m app.worker against local drift_db_lane (gate env), SIGTERM after 6 s` | PASS | Exit 0. 'starting' and 'stopped' log lines, no traceback, no warnings. Schema check, recovery and claim ran on the migrated schema; no rows written. |
| T2 | `Mutation checks: remove skip_locked=True; remove the payload IS NOT NULL filter` | PASS | Each change made its tests fail (lock timeout; 2 payload tests). jobs.py restored and compared byte for byte. |
| T3 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" tests tests/integration/tour_queue tests/unit/services/{tour_ai,test_tour_stitch.py,test_tour_ai_completion.py,test_tour_round2_services.py,test_tour_ai_job_cancel.py} tests/api/{test_scene_stitch_endpoint,test_ai_spatial_connect_api,test_ai_tour_upload}.py tests/unit/core/test_{websocket_channels,websocket_job_polling,websocket,websocket_auth_frames,pr47_review_fixes}.py tests/unit/worker` | PASS | 198 passed on the final tree (83e7cd2). The T3 list alone gave 164 passed; tests/unit/worker gave 40 passed. |
| T3 | `"$G" lint` | PASS | ruff check app/: All checks passed. |
| T3 | `MYPY_CACHE_DIR=<new dir under lanes/backend> "$G" types` | PASS | Exits 1 with 13 errors in 7 files. The messages are the same as the S2 baseline (compared without line numbers). Task 3 adds no error. |
| T3 | `"$G" tests tests/unit/core tests/unit/services tests/unit/worker tests/integration/tour_queue tests/unit/api/test_websocket_token_in_first_frame.py tests/api/{stitch,spatial_connect,ai_tour_upload}` | PASS | Wider check: 1873 passed. This ran before the stitch refresh change; the stitch tests were run again after it (49 passed). |
| T3 | `"$G" tests tests (rest of suite: --ignore unit/core, unit/services, unit/worker, integration/tour_queue)` | PASS | 3702 passed, 2 skipped. An earlier attempt failed with one setup error because a second pytest run on the same database started at the same time (S10). |
| T3 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed (tour_ai/handlers.py added to docs/repo-contract.json). |
| T3 | `uv run ruff format --check <files written>` | PASS | Advisory. 17 files are formatted. 4 files were already unformatted at HEAD and were left as they are: helpers.py, stitch.py, test_scene_stitch_endpoint.py, test_tour_stitch.py. |
| T3 | `new process: import app.worker.runner; load_default_handlers() twice` | PASS | 11 job types registered, no duplicate-registration error. |
| T4 | `$E "$G" tests tests/integration/tour_queue tests/unit/services/test_tour_credits_costs.py tests/api/test_tour_ai_limits_and_credits.py tests/contract tests/unit/app/test_app_composition.py + every test that reaches enqueue_job (tests/unit/services/tour_ai, tests/unit/worker, test_tour_ai_job_cancel, test_tour_round2_services, test_ai_tour_upload, test_scene_stitch_endpoint, test_ai_spatial_connect_api, test_tour_stitch, test_tour_ai_completion, test_tour_contract, websocket polling/channels, tour round1/round2/v2 API, exception handlers, test_ai_phase4)` | PASS | 792 passed, 2 skipped (log lanes/backend/t4_wide2.log) |
| T4 | `$E "$G" tests tests -x -q (full suite)` | PASS | 5598 passed, 2 skipped, rc=0 (baseline 5395/2 plus the new tests). It ran without TOURS_S3_TEST_ENDPOINT. It started before a docstring-only edit to jobs.py. Log: lanes/backend/t4_full.log |
| T4 | `$E "$G" lint` | PASS | ruff check app/: All checks passed |
| T4 | `MYPY_CACHE_DIR=<new dir under lanes/backend> $E "$G" types` | FAIL | rc=1: 13 errors in 7 files, the same list as S2 (redis.py, jwt_verification.py, openapi.py, apps_sdk.py, auth_provider.py, tour_ai/panorama.py, tour_ai/stitch.py). None in T4 files. |
| T4 | `uv run ruff format --check <7 new files>` | PASS | 7 files already formatted (after ruff format and an import-order fix) |
| T4 | `uv run python scripts/validate_docs_contracts.py` | PASS |  |
| T4 | `uv run python scripts/generate_openapi.py (run twice; output unchanged)` | PASS | Adds /api/v1/ai/credits, TourCreditSummary, TourTier, and the 402/429 responses on 6 job routes. Path baseline updated. |
| T4 | `Mutation check: remove FOR UPDATE on the entitlement, run test_parallel_reserves_respect_balance 3 times; restore and run 3 times` | PASS | Fails 3 of 3 without the lock, passes 3 of 3 with it (S11) |
| T4 | `docker exec tours-test-postgres psql -d drift_db_lane: EXPLAIN on the three INSERT ... ON CONFLICT statements` | PASS | The arbiter indexes are uq_ai_credit_ledger_monthly_grant, uq_ai_credit_ledger_job_reason and tour_entitlements_pkey on the migrated schema |
| T5 | `TOURS_S3_TEST_ENDPOINT=http://127.0.0.1:59000 GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests -rs tests/unit/services/{r2,tour_media,test_tour_round2_services.py} tests/integration/r2 tests/api/{test_tour_uploads,test_tour_round2_api}.py tests/unit/app/test_app_composition.py` | PASS | 155 passed, 0 skipped. The moto tests ran against 127.0.0.1:59000. |
| T5 | `$G tests (related suites: tour_queue incl. new worker test, unit/core, unit/worker, unit/services/tour_ai, unit/schemas, contract, tour API suites, job cancel, ws polling, cloudinary)` | PASS | 1305 passed, 2 skipped. The 2 skips are the drift contract tests: CONTRACT_DRIFT_DATABASE_URL is not set, and T5 has no model or migration change. After the second commit: tour_queue + tour_media + uploads gave 115 passed. |
| T5 | `$G lint` | PASS | All checks passed |
| T5 | `MYPY_CACHE_DIR=<new lanes/backend dir> $G types` | PASS | 13 errors in the same 7 files as the S2 baseline. T5 adds no error. |
| T5 | `uv run python scripts/generate_openapi.py + tests/fixtures/openapi_path_baseline.json` | PASS | Added 3 paths: /api/v1/tours/{tour_id}/uploads, /uploads/complete and /uploads/abort. 307 paths. |
| T5 | `uv run python scripts/validate_docs_contracts.py` | PASS | Passed. repo-contract.json lists r2/{keys,memory,service}.py, tour_media/{purge,uploads}.py and the endpoint module tour_uploads. |
| T5 | `uv run ruff format --check <files written>` | PASS | Advisory gate. The new files are formatted. app/core/config.py and app/schemas/tour.py were already unformatted before T5, in lines that T5 did not change. |
| T5 | `fresh-interpreter imports (app.services.tour, tour_ai, tour_media, worker.runner, factory)` | PASS | No import cycle. boto3 is not loaded at import time. |
| T6 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests tests/unit/services/{tour_media,storage,tour_ai,test_storage_service.py,test_storage_contract.py} tests/api/{test_scene_from_upload,test_ai_tour_upload,test_upload_endpoints,test_tour_property_link,test_tour_round1_api}.py tests/unit/app/test_app_composition.py` | PASS | 180 passed. Rerun after the final derive.py edit, with test_pano_derive_worker.py, test_tour_ai_limits_and_credits.py and test_tour_round2_services.py added: 198 passed. |
| T6 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests tests (full suite)` | PASS | 5780 passed, 10 skipped in 12:53. It ran before the ruff format pass on the new files and before a one-line message change in derive.py. The T6 gate was run again after those edits (198 passed). |
| T6 | `$G lint` | PASS | All checks passed (run on the final tree). |
| T6 | `MYPY_CACHE_DIR=lanes/backend/mypy_cache_t6 $G types` | PASS | 13 errors in 7 files. This is the same as the S2/S4 baseline (redis.py 5, jwt_verification, openapi, apps_sdk 2, auth_provider 2, panorama, stitch). No errors are in T6 files. Run on the final tree. |
| T6 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed (final tree). |
| T6 | `uv run python scripts/generate_openapi.py` | PASS | 308 paths. On the final tree, git status is empty after the run, so docs/openapi.json is current. The baseline gained /api/v1/tours/{tour_id}/scenes/from-upload. |
| T6 | `uv run ruff format --check <files written>` | PASS | 24 files are formatted. 4 written files are excluded: app/api/share.py, app/core/exceptions.py, app/schemas/tour.py and app/services/tour_ai/helpers.py. They already fail the check at HEAD (S18), so they were not reformatted. |
| T7 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane backend_gates.sh tests tests/unit/services/compute tests/unit/services/tour_ai tests/api/test_gpu_webhook.py tests/integration/tour_queue tests/contract tests/unit/app/test_app_composition.py tests/unit/worker tests/api/test_auth_webhook.py tests/unit/core/test_docs_contracts.py` | PASS | 629 passed, 2 skipped, on the final tree (a superset of the plan gate plus the advisor's extra gates) |
| T7 | `backend_gates.sh tests tests/unit tests/integration + 9 tour API test files` | PASS | 4057 passed, 8 skipped (wider regression run, before the sweep follow-up) |
| T7 | `backend_gates.sh lint` | PASS | All checks passed |
| T7 | `MYPY_CACHE_DIR=lanes/backend/mypy-t7 backend_gates.sh types` | PASS | 13 errors in 7 files, equal to the S2 baseline (redis, jwt_verification, openapi, apps_sdk, auth_provider, panorama, stitch) |
| T7 | `cd workers/gpu && uv run --python 3.13 python -m pytest -q && uv run ruff check src tests modal_app.py && ruff format --check` | PASS | 64 passed; lint and format clean |
| T7 | `docker build workers/gpu + docker run golden job --no-callback` | PASS | Image 892 MB (python 3.13.18, ffmpeg 7.1.6); golden job gives not_implemented, exit 1; test image removed |
| T7 | `uv run python scripts/generate_openapi.py + tests/fixtures/openapi_path_baseline.json` | PASS | 309 paths; /api/v1/webhooks/gpu/events added; GpuWebhookSignature scheme and GpuEvent body schema |
| T7 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed |
| T7 | `uv run ruff format --check <new and changed .py files>` | PASS | 21 files formatted; config.py and schemas/tour.py already drift at HEAD (S18) and the format diff touches none of the new lines |
| T7 | `mutation checks (worker and API)` | PASS | Every mutation failed at least one test, and the files were restored byte-identical (S21) |
| T8 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane "$G" tests <4 new files> tests/api/test_tour_{round1_api,round2_api,pass_b_api,share_links,property_link,contract_api}.py tests/unit/app/test_app_composition.py tests/contract/test_response_models.py` | PASS | 140 passed at final HEAD f09de2d. 2 SAWarnings from GC after test_property_tour_link_skips_flagged_tour (S30, cause not found). |
| T8 | `"$G" tests tests/unit/services/test_tour* + tour schema contract tests, regression first-request, openapi contract, tour_media, tour_ai, integration/tour_queue, gpu_webhook, ai_jobs_list, tour_ai_limits_and_credits` | PASS | 391 passed at final HEAD. Earlier run: 325 passed across AI job, credit, public and property API tests. |
| T8 | `"$G" lint` | PASS | All checks passed at final HEAD. |
| T8 | `MYPY_CACHE_DIR=tours-v2/lanes/backend/mypy_cache_t8 "$G" types` | PASS | mypy exits 1 at the S2 baseline: 13 errors in the same 7 files. No new error. |
| T8 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed. |
| T8 | `uv run python scripts/generate_openapi.py` | PASS | 319 paths. 10 new paths also added to tests/fixtures/openapi_path_baseline.json. |
| T8 | `uv run ruff format --check <new files>` | PASS | Files I wrote are formatted. S18 files not reformatted. |
| T9 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests tests/unit/test_deeplinks.py tests/unit/test_deeplinks_tours.py tests/unit/test_wiki_splat_lab.py (Step 2, before code)` | FAIL | Expected FAIL, seen: import error (no build_tours_app), 6 failures in test_deeplinks.py and the wiki test failed on 2 lines. Log: tours-v2/lanes/backend/t9_step2.log (S32). |
| T9 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G tests tests/unit/test_deeplinks.py tests/unit/test_deeplinks_tours.py tests/unit/test_wiki_splat_lab.py tests/unit/app/test_mcp_lifespan.py tests/contract/test_postman_docs.py tests/unit/app/test_app_composition.py` | PASS | 357 passed. A rerun with tests/unit/core/test_config.py added gave 383 passed. |
| T9 | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G lint` | PASS | ruff check app/: All checks passed. |
| T9 | `MYPY_CACHE_DIR=<new dir> GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G types` | FAIL | Exit 1: 13 errors in 7 files, the same list as plan S2. These errors were there before this task. No error in a file that this task changed. |
| T9 | `uv run ruff format --check registry.py service.py test_deeplinks.py test_deeplinks_tours.py test_wiki_splat_lab.py` | PASS | 5 files already formatted. app/core/config.py already fails the format check at HEAD (S35). Its new lines are format-clean, and the file was not reformatted. |
| T9 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed. |
| T9 | `uv run python scripts/generate_openapi.py && git diff --exit-code docs/openapi.json` | PASS | No diff. The fallback routes are include_in_schema=False. |
| T9 | `node t9_js_harness.js (fake DOM, Android user agent) on the old and new fallback scripts` | PASS | Old script with no store button: TypeError: Cannot set properties of null (setting 'href'), so no app launch. New tours page goes to tours360://create/42. The estate page still sets its store link and goes to estate360://property/42 (S33). |
| T10 | `uv run python scripts/generate_openapi.py (at HEAD 1b2a7ee, and again after commit e33e15e) then git diff --exit-code docs/openapi.json` | PASS | 319 paths. No diff before or after the commit (exit 0). Task 10 changes no route or schema. |
| T10 | `uv run python scripts/validate_docs_contracts.py` | PASS | Docs contract validation passed with docs/tours-v2.md in required_docs (its local links resolve). Run again at HEAD d069733. |
| T10 | `MYPY_CACHE_DIR=<new dir> TOURS_S3_TEST_ENDPOINT=http://127.0.0.1:59000 GATES_DB=test_db_lane DRIFT_DB=drift_db_lane $G all -rs -> lint (ruff check app/)` | PASS | All checks passed. |
| T10 | `... $G all -> types (mypy app/)` | FAIL | 13 errors in 7 files, the same as the S2 baseline (redis.py 5, auth_provider.py 2, apps_sdk.py 2, jwt_verification.py, openapi.py, panorama.py, stitch.py). No new error. This makes the script exit 1, as at the baseline. |
| T10 | `... $G all -> drift (all migrations into fresh drift_db_lane + verify_schema_drift.py)` | PASS | OK: models match the database (allowlisted differences: 1), the same allowlist as S3. |
| T10 | `... $G all -> tests (full pytest suite, -rs)` | PASS | 5925 passed, 2 skipped, 0 failed, 31 warnings, in 780 s. Baseline at 21079e5: 5395 passed, 2 skipped, 29 warnings (+530 lane tests). The skips are the same 2 contract tests as at the baseline (no CONTRACT_DRIFT_DATABASE_URL). The 2 new warnings are the known S30 SAWarning in test_public_tour_moderation.py. The moto R2 tests ran (8 passed). The run was on the tree before the commit; the later edits were markdown only (a state diagram, the plan, one cancel line). An earlier HEAD run was stopped when Docker Desktop stopped mid-run (S37); it is not counted. |
| T10 | `CONTRACT_DRIFT_DATABASE_URL=postgresql://test_user:test_password@localhost:55432/drift_db_lane GATES_DB=test_db_lane $G tests -rs tests/contract` | PASS | 446 passed, 0 skipped. Run through the gate script, not the bare command. The bare command gets no TEST_DATABASE_URL, so conftest falls back to localhost:5432 and the settings can read .env (D90). |
| T10 | `cd workers/gpu && uv run --python 3.13 python -m pytest -q; uv run ruff check src tests` | PASS | 64 passed; ruff: All checks passed. |
| T10 | `$G tests tests/unit/core/test_docs_contracts.py tests/unit/test_wiki_splat_lab.py tests/unit/core/test_config.py` | PASS | 30 passed, on the final docs tree. |
| Fix | `GATES_DB=test_db_lane DRIFT_DB=drift_db_lane backend_gates.sh tests tests/unit/services/tour_media/test_purge.py tests/unit/services/tour_ai/test_world_providers.py tests/api/test_tour_v2_fields.py` | PASS | 62 passed. Log: tours-v2/lanes/backend/fix2_targeted.log |
| Fix | `backend_gates.sh all -rs -> lint (ruff check app/)` | PASS | All checks passed. Log: tours-v2/lanes/backend/fix2_all.log |
| Fix | `MYPY_CACHE_DIR=<new dir under tours-v2/lanes/backend/> backend_gates.sh all -> types (mypy app/)` | FAIL | Found 13 errors in 7 files. These are pre-existing: the plan records the same 13 errors at baseline 21079e5 (S2), and they match the S39 log (fix_all.log) line for line. The lane changed 2 of the 7 files, openapi.py and stitch.py, but the errors are on unchanged code that moved: openapi.py:261 was line 235 at 21079e5 (`for method in route.methods`), and stitch.py:134 was line 111 (`return image`). The fixes add no mypy errors. This gate makes the script exit 1, as it did at the baseline. |
| Fix | `backend_gates.sh all -> drift (fresh drift_db_lane + verify_schema_drift.py)` | PASS | OK: models match the database (allowlisted differences: 1). |
| Fix | `TOURS_S3_TEST_ENDPOINT=http://127.0.0.1:59000 GATES_DB=test_db_lane DRIFT_DB=drift_db_lane backend_gates.sh all -rs -> full pytest` | PASS | 5936 passed, 2 skipped, 31 warnings in 652 s. Baseline at 21079e5: 5395 passed, 2 skipped. The 2 skips are the same as at the baseline (test_enum_parity.py and test_schema_drift.py skip when CONTRACT_DRIFT_DATABASE_URL is not set). The moto R2 tests in tests/integration/r2/ ran (8 passed). |
| Fix | `CONTRACT_DRIFT_DATABASE_URL=postgresql://test_user:test_password@localhost:55432/drift_db_lane backend_gates.sh tests tests/contract -rs` | PASS | 446 passed, 0 skipped. This covers the 2 tests that the full run skips. |
| Fix | `cd workers/gpu && uv run python -m pytest -q; uv run ruff check src tests` | PASS | 64 passed (exit 0). ruff: All checks passed. |
| Fix | `uv run python scripts/generate_openapi.py && git diff --exit-code docs/openapi.json` | PASS | Wrote 319 paths. No diff (exit 0). |

**Pre-existing failures (fix pass):**

- types gate (mypy app/): 13 errors in 7 files, the same as the 21079e5 baseline (plan S2). The files are core/cache/backends/redis.py (5), core/jwt_verification.py, infrastructure/openapi.py, mcp/apps_sdk.py (2), mcp/auth_provider.py (2), services/tour_ai/panorama.py and services/tour_ai/stitch.py. None comes from the lane's changes.

**NOT-RUN:**

- T2: Railway worker service creation and deploy: NOT-RUN. Deploys are prohibited, and Railway does not read Config as Code for a new service. Task 10 writes the manual setup steps.
- T2: Pooler budget under production load: NOT-RUN, no production access.
- T2: Hosted Supabase migrations: NOT-RUN, the brief prohibits them.
- T2: Plan Step 2 ('expect FAIL') was not seen for most T2 tests, because the queue code was written first. The mutation checks above stand in for it (S6 in the plan).
- T3: drift gate: Task 3 has no migration or model change, so it was not part of the T3 gate list
- T4: $E "$G" drift and CONTRACT_DRIFT_DATABASE_URL tests/contract/test_schema_drift.py: not run, because T4 changes no model or migration.
- T4: Moto R2 tests (TOURS_S3_TEST_ENDPOINT): not run, because they are not part of T4 and do not exist yet (T5).
- T4: No live external checks: T4 calls no external service.
- T5: Live Cloudflare R2. No account is used. The S3 tests run against the local moto server.
- T5: Live Cloudinary delete_by_prefix and delete_folder. Tests mock the SDK.
- T5: Drift contract tests (test_enum_parity, test_schema_drift): CONTRACT_DRIFT_DATABASE_URL is not set. T5 has no model or migration change.
- T5: Bucket CORS setup. It goes into docs/tours-v2.md in Task 10.
- T6: Live Cloudinary upload and delete in pano_derive: the tests mock the SDK, and the brief prohibits live calls.
- T6: Real Cloudflare R2 get and put of originals, VR textures and tiles: no buckets or keys exist. InMemoryObjectStore was used. S3ObjectStore runs boto3 in asyncio.to_thread (checked in the code).
- T6: A derive of a real-photo 16384x8192 original with real uploads. Only a synthetic-image compute timing ran (4.5 s, 1.14 GB peak RSS, S20). Real photo encode time and upload time are not measured.
- T6: Browser rendering of the generated tiles with the PSV EquirectangularTilesAdapter: this is web lane (WS3) work. The level shape was compared against the PSV source types only.
- T7: Modal live checks: deploy, submit, status, cancel, and the callback from Modal over the internet (no account; live calls are not allowed)
- T7: GPU image on a real GPU (CUDA runtime); only the local CPU docker build and the golden-job run were done
- T8: Browser or client check of the new routes (API tests only)
- T8: A real GPU world build: no route enqueues one yet, and the world status change was tested with fake job rows
- T8: Full repo test suite: only the task gates and related suites ran
- T9: On-device App Link / Universal Link check for https://api.360ghar.com/tours/create/{id}: needs real iOS and Android devices with the store build. The Play signing SHA-256 is not known.
- T9: The AASA and assetlinks files on https://api.360ghar.com with the real Apple team ID and the tours fingerprint: deploys and hosted access are prohibited.
- T9: The fallback page in a real browser: only the Node fake-DOM run and pytest ran.
- T9: drift: models and migrations did not change.
- T9: Full suite and fullGates: these run at the end of the lane (Task 10).
- T10: Modal live checks (deploy, submit, status, cancel, webhook over the internet): there is no GPU provider account, and the brief prohibits live calls.
- T10: GPU image on a real GPU (CUDA runtime): there is no GPU here. Task 7 ran the local docker build and a CPU run (S26); Task 10 did not build it again.
- T10: Real Cloudflare R2: presigned PUT and multipart, applying the bucket CORS JSON from docs/tours-v2.md (dashboard or wrangler), and the custom domain media.360ghar.com. There are no R2 buckets or keys. Moto covers only the S3 API.
- T10: Live Cloudinary upload and delete (derive variants, delete_by_prefix): tests mock the SDK, and the brief prohibits live calls.
- T10: Railway: creating the worker service (start python -m app.worker, restart ALWAYS, no health check, no pre-deploy, env) and its deploy; applying the .railway/railway.ts snippet (documentation only); the pooler budget under load; and the move of the API from Config as Code to IaC before 2027-01-01. These need project access, and the brief prohibits deploys.
- T10: Hosted Supabase migrations: the brief prohibits them. Migrations ran only on the local drift_db_lane and test_db_lane.
- T10: Deep-link checks on devices (AASA and assetlinks on api.360ghar.com with the real team ID and the tours signing fingerprint): they need production config and devices.
- T10: Live Agnes calls in the moved handlers: tests mock the provider, and the brief prohibits live calls.
- T10: Browser render of the generated tiles with the PSV EquirectangularTilesAdapter: this is web lane (WS3) work.

### Lane: tours-mobile (360-tours (`mobile/`))

- **Plan:** `360-tours/mobile/docs/exec-plans/active/ws1-m1-1-capture-ux.md`
- **Commit range:** `2bab39d..d414f47` for paths under `mobile/` (38 commits, 2026-12-16 to 2026-12-17).
- **Commits after the recorded gates:** `eb2f129` (2026-12-18, `build(mobile): compile against SDK 37 so the debug APK builds (TD-026)`). This log has no check result for it. The `flutter build apk --debug` rows below stay FAIL as recorded.
- **Run tasks** (this run): T1, T2, T3, T4, T5, T6, T7, T8, T9, T10, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 | `cd mobile/app && flutter analyze` | PASS | No issues found (final tree) |
| T1 | `cd mobile/app && flutter test test/l10n_test.dart test/locale_preference_test.dart test/settings_language_test.dart test/capture_review_sheet_test.dart test/capture_error_text_test.dart test/capture_controller_test.dart test/asset_detail_screen_test.dart test/viewer_screen_test.dart test/deep_links_test.dart` | PASS | All changed and new test files pass. The E4 test failed first on 'View 3D world', and the Riverpod retry test failed first on Save disabled. |
| T1 | `cd mobile/app && flutter test` | PASS | 473 passed, 1 skipped (baseline 434 passed, 1 skipped; minus 1 removed '3d mode' test, plus 40 new cases) |
| T1 | `cd mobile/app && flutter gen-l10n && git status --porcelain lib/l10n` | PASS | empty output after the commits |
| T1 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Docs harness checks passed |
| T1 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 68 files, 8 warnings, 0 errors; capture_screen.dart 395 lines, capture_controller.dart 577 lines |
| T2 | `cd app/packages/pano_capture && dart run pigeon --input pigeons/messages.dart` | PASS | Pigeon v26.3.4 header kept; only messages.g.dart and Messages.g.swift changed; committed unformatted |
| T2 | `cd app/packages/pano_capture && flutter analyze && flutter test` | PASS | No issues; 8 tests passed (lock default and explicit antibanding, previewLongSide default 0 and 960, lock error -> PanoCaptureException, PanoCapturePreview UiKitView on iOS / black box elsewhere) |
| T2 | `cd app && flutter analyze` | PASS | No issues found |
| T2 | `cd app && flutter test test/capture_lab_test.dart test/capture_capability_provider_test.dart test/fake_pano_capture_test.dart test/pano_frame_mapping_test.dart` | PASS | 26 passed; the lab test keeps all old assertions (timestamps [2,4,6]) and also checks the lock call and previewLongSide 0 |
| T2 | `cd app && flutter test` | PASS | 481 passed, 1 skipped (stitcher_perf_test.dart, runs only with --dart-define=PERF=true; predates T2) |
| T2 | `./scripts/check_docs_harness.sh` | PASS | Run again after the follow-up commit |
| T2 | `dart run scripts/check_architecture.dart` | PASS | 69 files, 8 warnings, all from before T2; new and changed files are under 400 lines |
| T2 | `cd app && flutter build ios --simulator --debug` | PASS | The first run failed with 'Cannot find type PreviewHostView in scope' because the new Swift file was not in the Pods project. It passed after pod install in app/ios (Podfile.lock checksum committed). Run again on the final code after 7c6018f: pass |
| T2 | `cd app && flutter build ios --debug --no-codesign` | PASS | Passed on 08be2ee and again after 7c6018f |
| T2 | `podspec platform check` | PASS | pano_capture.podspec still says :ios, '15.0'; ARKit code stays @available(iOS 16) |
| T3 | `cd mobile/app && flutter analyze` | PASS | No issues found. |
| T3 | `cd mobile/app && flutter test <the 14 changed or new D1 test files>` | PASS | The changed and new test files: pose_math, pose_replay, camera_intrinsics, guided_plan, screen_projection, coverage_grid, aim_tracker, pivot_monitor, auto_shutter, capture_mode, capture_mode_store, guided_session, capture_log. All pass. |
| T3 | `cd mobile/app && flutter test` | PASS | 579 passed, 1 skipped (the PERF-gated test). |
| T3 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS |  |
| T3 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | Passed with 8 soft-limit warnings. All 8 were there before; none is from a new file. capture_log.dart has 372 lines after the enums moved to their own file. |
| T3 | `dart format --output=none --set-exit-if-changed <own files>` | PASS | 29 files, 0 changed. |
| T4 | `cd mobile/app && flutter analyze` | PASS | No issues found (final state) |
| T4 | `cd mobile/app && flutter test <changed: overlap_residual, preview_stitch, log_basis, panorama_blending_k, preview_stitch_perf, preview_stitch_seed_eval, panorama_blending, panorama_geometry, panorama_quality, stitcher>` | PASS | +69 ~2 (2 PERF-only tests skipped without the define) |
| T4 | `cd mobile/app && flutter test` | PASS | +611 ~3: All tests passed (final state) |
| T4 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Docs harness checks passed |
| T4 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 84 files; 8 soft-limit warnings, all on files that this task did not change (overlap_residual.dart is 392 lines) |
| T4 | `dart format --set-exit-if-changed <11 own files>` | PASS | 0 changed |
| T4 | `flutter test --dart-define=PERF=true test/preview_stitch_perf_test.dart` | PASS | Precise 2001 ms, Quick 2499 ms (earlier 1803/2566); Metal rule not tripped; calibration at 512 and 1024 |
| T4 | `flutter test --dart-define=PERF=true --dart-define=CAPTURE_FIXTURE_DIR=<lane>/seed_eval/{true,noise,outlier,jitter2} test/preview_stitch_seed_eval_test.dart` | PASS | true weak {}, noise weak {}, outlier {5: residual}, jitter2 {1: residual}; backend status unchanged by the seed commands |
| T5 | `cd mobile/app && flutter analyze` | PASS | No issues found (after the last code edit). |
| T5 | `cd mobile/app && flutter test test/guided_capture_controller_test.dart` | PASS | 12 passed. Before the fix, 5 failed. All 5 were test or harness errors: a 1e-6 yaw tolerance against the 6-decimal fixture, a hold helper that missed rejected and failed shots, a skip before the yaw origin, and a pivot scenario that drifted while it aimed at the target. The fixes are in the tests only. |
| T5 | `cd mobile/app && flutter test test/guided_capture_save_test.dart` | PASS | 5 passed: re-shoot in the same session then tour save, skipped re-shoot keeps the old frame, room save, save retry, room for a missing tour. |
| T5 | `cd mobile/app && flutter test test/contract/models_test.dart test/local_store_schema_test.dart` | PASS | 67 passed (captureLogDir round trip, legacy null, copyWith reset, wrong type throws). |
| T5 | `cd mobile/app && flutter test` | PASS | 632 passed, 3 skipped, 0 failed. Log: tours-v2/lanes/tours-mobile/t5_full_test.log |
| T5 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Ran again after the last docs commit. |
| T5 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 91 files, 8 soft-limit warnings. None of the warnings is in a new file. models.dart has 586 lines (574 before); the limit is 600, so Room stays in it. |
| T6 | `cd mobile/app && flutter analyze` | PASS | No issues found |
| T6 | `cd mobile/app && flutter test test/guided_capture_resume_test.dart test/guided_capture_controller_test.dart test/guided_capture_save_test.dart test/capture_controller_test.dart test/upload_queue_test.dart test/local_asset_repository_test.dart test/capture_paths_test.dart` | PASS | +103, all passed; the new resume test file has 24 tests |
| T6 | `cd mobile/app && flutter test` | PASS | +669 ~3 skipped, all passed |
| T6 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Docs harness checks passed |
| T6 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 97 files, 8 soft warnings. upload_queue.dart is 559 lines (limit 600). upload_pipelines.dart is 500 lines, net 0 lines from C2 |
| T6 | `dart format --set-exit-if-changed <own files>` | PASS | 0 changed. Files that were not format-clean were edited by hand |
| T7 | `cd mobile/app && flutter analyze` | PASS | No issues found (final code) |
| T7 | `cd mobile/app && flutter test test/capture_entry_screen_test.dart test/guided_capture_screen_test.dart test/guided_capture_controller_test.dart test/guided_capture_resume_test.dart test/guided_capture_save_test.dart test/env_test.dart` | PASS | entry 10/10, screen 10/10, controller+resume+save+env 44/44. Mutation check: an auto-pick of the only runnable mode fails 3 entry tests; no lifecycle forwarding fails the lifecycle test |
| T7 | `cd mobile/app && flutter test` | PASS | 691 passed, 3 skipped (PERF/seed-eval need dart-defines), 0 failed |
| T7 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | re-run at 733a1c1 |
| T7 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 108 files, 8 soft warnings, all in files from before this task; new screen 357 lines, entry 262, core 385 |
| T7 | `flutter build ios --simulator --debug` | NOT-RUN | not required: no Swift, Pigeon or native config changed |
| T8 | `app/: flutter analyze` | PASS | No issues found (final state) |
| T8 | `app/: flutter test test/deep_links_test.dart test/deep_link_coordinator_test.dart test/capture_route_test.dart test/platform_config_test.dart` | PASS | 54 passed; capture_route_test re-run after the follow-up commit: 6 passed |
| T8 | `app/: flutter test` | PASS | 735 passed, 3 skipped, 0 failed (final state) |
| T8 | `mobile/: ./scripts/check_docs_harness.sh` | PASS |  |
| T8 | `mobile/: dart run scripts/check_architecture.dart` | PASS | 110 files; 8 size warnings, all on files this task did not touch |
| T8 | `plutil -lint ios/Runner/Info.plist` | PASS | OK |
| T8 | `app/: flutter build ios --simulator --debug` | PASS | Built build/ios/iphonesimulator/Runner.app |
| T8 | `app/: flutter build apk --debug` | FAIL | Not caused by T8. Fails at :app:checkDebugAarMetadata: permission_handler_android needs compileSdk 37; the app compiles against 36 (flutter.compileSdkVersion, AGP 9.0.1). T8 changed no dependency and no Gradle file. Logged as TD-026. Log: lanes/tours-mobile/t8_build_apk.log |
| T8 | `app/android: ./gradlew :app:processDebugMainManifest` | PASS | The merged manifest has the autoVerify https filter (api.360ghar.com, /tours/), the tours360 filter and flutter_deeplinking_enabled=false |
| T8 | `dart format --set-exit-if-changed (the 9 Dart files this task wrote or changed; test/fakes.dart edited by hand)` | PASS |  |
| T8 | `mutation run: AppDeepLinks currentUser = auth.currentUser instead of auth.settledUser` | PASS | As expected, the restore case fails (the stack ends [/]). With the same mutation and no frame between the link and the first auth event, the case passes. Source restored. |
| T9 | `cd mobile/app && flutter analyze` | PASS | No issues found |
| T9 | `cd mobile/app && flutter test test/account_deletion_test.dart test/account_deletion_screen_test.dart test/permission_strings_test.dart test/permission_rationale_test.dart test/contract/backend_api_test.dart test/settings_language_test.dart test/l10n_test.dart test/capture_entry_screen_test.dart test/capture_route_test.dart test/platform_config_test.dart` | PASS | All passed. Mutation runs: removing the owner check, the legacy-frame check or the set-aside check, adding a return on !ref.mounted after the DELETE, skipping the confirm, calling Permission.camera.request() directly in the legacy screen, or removing a Hindi key each makes a case fail |
| T9 | `cd mobile/app && flutter test` | PASS | 773 passed, 3 skipped (log: lanes/tours-mobile/t9_full_test.log) |
| T9 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS |  |
| T9 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 8 soft-limit warnings, all in files T9 did not change; capture_screen.dart is 397 lines |
| T9 | `plutil -lint ios/Runner/Info.plist ios/Runner/hi.lproj/InfoPlist.strings ios/Runner.xcodeproj/project.pbxproj` | PASS |  |
| T9 | `cd mobile/app && flutter build ios --simulator --debug` | PASS | Runner.app/hi.lproj/InfoPlist.strings exists with 6 keys; the built Info.plist has CFBundleLocalizations [en, hi] and 6 usage keys; no tracked file changed (log: t9_build_ios_sim.log) |
| T9 | `git diff project.pbxproj \| grep PRODUCT_BUNDLE_IDENTIFIER\|DEVELOPMENT_TEAM\|IPHONEOS_DEPLOYMENT_TARGET` | PASS | 13 added lines, no removed lines, no id/team/target change |
| T9 | `cd mobile/app && flutter build apk --debug` | FAIL | Fails at :app:checkDebugAarMetadata (permission_handler_android needs compileSdk 37), the same failure as before T9 (TD-026). ./gradlew :app:mergeDebugResources passed and merged values/ and values-hi/ (logs: t9_build_apk.log, t9_merge_resources.log) |
| T10 | `cd mobile/app && flutter pub get` | PASS | exit 0; pubspec.lock unchanged |
| T10 | `cd mobile/app && flutter analyze` | PASS | No issues found! |
| T10 | `cd mobile/app && flutter test` | PASS | 773 passed, 3 skipped (preview_stitch_perf_test, preview_stitch_seed_eval_test, stitcher_perf_test: PERF define only) |
| T10 | `cd mobile/app/packages/pano_capture && flutter analyze` | PASS | No issues found! |
| T10 | `cd mobile/app/packages/pano_capture && flutter test` | PASS | 8 passed |
| T10 | `cd mobile/app && flutter gen-l10n && git status --porcelain lib/l10n` | PASS | porcelain output empty |
| T10 | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Docs harness checks passed (run again after both commits) |
| T10 | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 114 files, 8 soft-limit warnings (all files above 400 lines at lane start 2bab39d; all below 600) |
| T10 | `cd mobile/app && flutter build ios --simulator --debug` | PASS | Built Runner.app; Runner.app/hi.lproj/InfoPlist.strings present |
| T10 | `cd mobile/app && flutter build ios --debug --no-codesign` | PASS | Built build/ios/iphoneos/Runner.app |
| T10 | `cd mobile/app && flutter build apk --debug` | FAIL | Execution failed for task ':app:checkDebugAarMetadata': ':permission_handler_android' requires compileSdk 37; ':app is currently compiled against android-36' (AGP 9.0.1). Same as T8/T9; TD-026, not caused by this lane |
| Fix | `cd mobile/app && flutter analyze` | PASS | No issues found! (after all fix commits) |
| Fix | `cd mobile/app && flutter test` | PASS | 798 passed, 3 skipped (PERF-only tests: preview_stitch_perf_test, preview_stitch_seed_eval_test, stitcher_perf_test). Log: lanes/tours-mobile/fix_full_test.log |
| Fix | `cd mobile/app/packages/pano_capture && flutter analyze && flutter test` | PASS | No issues found; 8 passed |
| Fix | `cd mobile && ./scripts/check_docs_harness.sh` | PASS | Docs harness checks passed (also re-run after the last docs commit d414f47) |
| Fix | `cd mobile && dart run scripts/check_architecture.dart` | PASS | 114 files, the same 8 soft-limit warnings as before (all pre-existing files above 400 lines); guided_results_sheet.dart is 233 lines |
| Fix | `cd mobile/app && flutter build ios --simulator --debug` | PASS | exit 0, built build/ios/iphonesimulator/Runner.app. Log: lanes/tours-mobile/fix_build_ios_sim.log |
| Fix | `cd mobile/app && flutter build ios --debug --no-codesign` | PASS | exit 0, built build/ios/iphoneos/Runner.app. Log: lanes/tours-mobile/fix_build_ios_device.log |
| Fix | `cd mobile/app && flutter gen-l10n` | PASS | Regenerated after the ARB change; generated files committed unformatted; a second run leaves lib/l10n clean |

**NOT-RUN:**

- T1: flutter build ios --simulator --debug and flutter build ios --debug --no-codesign: not required for T1, because no Swift, Pigeon or native config changed
- T1: Plugin flutter analyze/test (pano_capture): the plugin did not change
- T1: Hindi copy review by a native speaker: no reviewer (Hindi text is agent-drafted)
- T1: System-default Hindi on a real iPhone: needs CFBundleLocalizations (T9) and a device
- T1: Live camera error and resume dialogs on a device: device only; covered by unit and widget tests
- T2: Live preview in mode A (ARSCNView on the source's ARSession): no device; ARKit and the camera do not run in the simulator
- T2: Live preview in mode B (AVCaptureVideoPreviewLayer, portrait preview connection): no device
- T2: That the ARSCNView leaves the ARSession delegate and its queue unchanged: no device
- T2: Platform-view create and dispose order (attach and detach) on a real engine and device: no device
- T2: Lock and 50 Hz snap result (LockResultMsg, custom exposure applied within 0.5 s) and banding under 50 Hz light: no device
- T2: Mode B stills with .speed prioritization after the lock (exposure kept, full photo size): no device
- T2: Preview JPEG write from a real ARKit or ultra-wide frame: no device. writePreview and the snap rule were checked only by scratch macOS scripts in the lane folder, not by repo tests
- T2: iOS 27 flicker exposure-signal note on hardware: no device
- T2: M5 default-mode gate: still open; not decided, not touched
- T3: Device behaviour (ARKit pivot jitter and thresholds in real hands, auto-shutter feel, dot alignment against the live preview, coverage on a real phone): NOT-RUN. No device is attached, and ARKit and the camera do not run in the simulator.
- T3: Plugin flutter test and the iOS builds: not needed. No plugin, Swift, Pigeon or native config file changed.
- T4: On-device stitch time and peak memory (device only; VM figures and an estimate are recorded)
- T4: Metal decision on device (the VM total is below 30 s, so the rule did not trip)
- T4: M5 device gate (not filled, by rule)
- T5: flutter build ios --simulator --debug and --no-codesign: T5 changed no Swift, Pigeon or native config.
- T5: pano_capture plugin flutter analyze/test: the plugin did not change.
- T5: Device behaviour: live lock and 50 Hz antibanding result, auto-shutter feel, pivot-window lag in real hands, first-shot timing (about 0.15 s after start), preview stitch time on the phone. ARKit and the camera do not run in the simulator, and no device is attached.
- T6: Resume re-anchor accuracy after a real kill on a device: device only, no device attached
- T6: Live camera, ARKit or CoreMotion behaviour across app background and foreground: device only
- T6: iOS simulator run (iPhone 18 Pro): the camera and ARKit do not run in the simulator, and C2 changes no native code
- T6: iOS build: no native or podspec change in C2
- T7: Device behaviour of U1 (live preview, dot alignment, sphere, pivot ring, auto-shutter, lock line, lifecycle on a phone): no device; ARKit and the camera do not run in the simulator
- T7: Device check of the 1.5 s first-shot settle (Change chip reachable, AE settled before the lock)
- T7: Rebuild cost per pose (entry and screen rebuild at 30 Hz; the sphere recomputes its cells on each repaint): device only
- T7: Hindi copy review by a native speaker: no reviewer
- T7: iOS builds: not required (no native change)
- T8: Verified Android app links (adb shell pm get-app-links) and iOS universal links: these need the backend AASA and assetlinks.json entries, the release SHA-256, a deployed backend and a device.
- T8: Opening a create link from the main 360ghar app on a device: needs a device and the 360ghar-app lane.
- T8: flutter build ios --debug --no-codesign: not a T8 gate; it is in the lane fullGates (T10).
- T9: Live DELETE /users/me with a test account: no hosted writes in this lane
- T9: Hindi iOS permission prompts and the Android rationale dialog on a device: no device
- T9: Native-speaker review of the Hindi texts
- T9: flutter build ios --debug --no-codesign and the pano_capture plugin tests: T9 changes no plugin or device-only code; they belong to the end-of-lane gates (Z)
- T10: Live camera, ARKit, CoreMotion and preview behaviour: no device attached; the simulator has no ARKit or camera
- T10: Dot alignment against the live preview, coverage sphere and pivot ring on a phone: device only
- T10: ARKit pivot thresholds and jitter in real hands, pivot window lag, auto-shutter feel, 1.5 s first-shot settle: device only
- T10: AE/AWB/focus lock and the 50 Hz snap result (LockResultMsg), banding under 50 Hz light: device only
- T10: On-device preview stitch time and memory (Metal decision): device only; S1 recorded VM time (Precise 1.8 s, Quick 2.6 s)
- T10: Resume re-anchor accuracy after a real process kill: device only
- T10: Native-speaker review of the Hindi text (ARB, hi.lproj/InfoPlist.strings, values-hi/strings.xml): no reviewer
- T10: M5 default capture mode gate: open in ws1-m1-0-capture-spike.md; never filled in this lane
- T10: Verified Android app links and iOS universal links: need backend AASA and assetlinks.json (release SHA-256), a deployed backend and a device
- T10: Create 360 tour link opened from the main 360ghar app on a device: device and the 360ghar-app lane
- T10: Live DELETE /users/me with a test account: no hosted writes allowed
- T10: Hindi permission prompts on a device: device only
- T10: App Store and Play review results: no store consoles
- Fix: A cold-start create link on a real iPhone and on a real Android phone (no devices). The F1 fix rests on the app_links 7.2.2 native sources (AppLinksIosPlugin.swift, AppLinksPlugin.java) and on unit and router tests with fakes.
- Fix: A create link that arrives while guided capture runs on a device (no device; ARKit and the camera do not run in the simulator). It is covered by the coordinator test and the real-router test.
- Fix: A process kill during a session.json write on a device (no device). It is covered by the file-level tests (an inode check that the file is replaced, not rewritten; a stale temporary file) and by the resume test.
- Fix: The results sheet on a device (no device). It is covered by widget tests at phone size, with large text and in Hindi.
- Fix: A native-speaker review of the new Hindi strings guidedResultsAdvice and guidedResultsHint (no reviewer; the strings are drafted by an agent, see TD-029).
- Fix: flutter build apk --debug: not in fullGates and not run in this fix pass (known TD-026).

### Lane: tours-web (360-tours (`web/`, `README.md`, `.claude/`))

- **Plan:** `360-tours/web/docs/plans/2026-12-16-tours-v2-p0-web.md`
- **Commit range:** `2bab39d..8026398` for paths `web/`, `README.md`, `.claude/` (22 commits, 2026-12-16 to 2026-12-17).
- The range includes `454a7ec` (`web/vite.config.ts`), an owner commit from a separate session, not a lane commit.
- **Commits after the recorded gates:** `99107d8` (2026-12-21, `chore(api): sync the backend OpenAPI after tours v2 P0; label the new job types`). This log has no check result for it.
- **Seed tasks** (done before the continuation run, from `p0_seed.json`): T1, T2.
  - T1: `f20f756` docs(tours): drop Splat Lab text, fix the spatial tour skill, `2a0678c` docs(web): record T1 in the P0 plan
  - T2: `4ae2d1b` feat(web): add app link and WebXR helpers, `f227ee2` docs(web): record T2 in the P0 plan
- **Run tasks** (this run): T3, T4, T5, T6, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 (seed) | `pre-flight: git log --oneline -20; git status --short (360-tours)` | PASS | Status empty. No earlier T1 commits. HEAD eadc07d. user.email = saksham1991999@gmail.com. |
| T1 (seed) | `pre-flight: npm run type-check (web/)` | PASS | Second run exit 0. The first run printed an empty exit code (zsh PIPESTATUS); it was not a failure. No foreign error. |
| T1 (seed) | `grep -n 'Splat Lab' README.md` | PASS | Prints nothing (exit 1). Rerun at HEAD 2a0678c. |
| T1 (seed) | `grep -rn seed_properties .claude/skills/spatial-360-tour` | PASS | One line only: SKILL.md:231, the ln -s harness symlink line. |
| T1 (seed) | `grep -n 'that folder\\|tour.json there' .claude/skills/spatial-360-tour/evals/evals.json` | PASS | Prints nothing. |
| T1 (seed) | `grep -n position_m SKILL.md references/tour-schema.md` | PASS | estimated shows in both files (SKILL.md:244,246; tour-schema.md:63,69,71). |
| T1 (seed) | `python3 -m json.tool .claude/skills/spatial-360-tour/evals/evals.json` | PASS | exit 0 |
| T1 (seed) | `python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" .claude/skills/spatial-360-tour/scripts/overlay_tour_hotspots.py` | PASS | exit 0. git diff shows that all hunks are in the docstring (lines 2-26). |
| T1 (seed) | `git check-ignore --no-index -v web/seed_properties` | PASS | web/.gitignore:28:seed_properties. A scratch repo showed that the new rule ignores a symlink and the old rule does not. |
| T1 (seed) | `python3 .claude/skills/spatial-360-tour/scripts/overlay_tour_hotspots.py ../360ghar-backend/seed_data/hardcoded/properties/00173-aurelia-sky-residence --out <old-scratchpad>/overlay-00173` | PASS | Exit 0: 8 overlays, 0 errors, 0 warnings. Before and after: same seed-folder file list and mtimes, no _overlay/, same backend git status. The --tour draft form on a scratch copy also gave exit 0. |
| T1 (seed) | `ls on every path written (README, skill, SOP)` | PASS | All exist, including ../360ghar-backend/.env.example, .gitignore, app/services/tour_ai/spatial.py, and the seed properties path from web/. |
| T1 (seed) | `npm run type-check (web/)` | PASS | exit 0 |
| T1 (seed) | `npm run lint (web/)` | PASS | exit 0 |
| T1 (seed) | `npm run test:run (web/)` | PASS | 75 files, 724 tests passed |
| T1 (seed) | `git status --short -- web README.md .claude/skills/spatial-360-tour .agents; git diff --quiet HEAD -- embed parity files + web/vite.config.ts` | PASS | Lane clean. Embed parity files and vite.config.ts are unchanged. |
| T2 (seed) | `npm run type-check (pre-flight, web/)` | PASS | exit 0 at HEAD 2a0678c before any edit; no foreign failure |
| T2 (seed) | `npm run type-check` | PASS | exit 0 after the change |
| T2 (seed) | `npm run lint` | PASS | exit 0 |
| T2 (seed) | `npx vitest run src/test/utils/appLinks.test.ts src/test/utils/webxr.test.ts src/test/hooks/useImmersiveVrSupport.test.ts` | PASS | exit 0; 3 files, 78 tests passed (red run before the implementation failed on missing modules, as expected) |
| T2 (seed) | `npm run test:run` | PASS | exit 0; 78 files, 802 tests passed (baseline 75 files, 724 tests) |
| T2 (seed) | `npx prettier --check <the 7 T2 source and test files>` | PASS | exit 0 after prettier --write on src/test/utils/appLinks.test.ts only |
| T2 (seed) | `git status --short -- web README.md .claude/skills/spatial-360-tour` | PASS | prints nothing after the commits |
| T3 | `pre-flight: git log --oneline -20; git status --short (360-tours)` | PASS | No earlier T3 commits or files. HEAD f227ee2. Only foreign mobile/ changes (later committed by the mobile lane as f8febfa); not touched. user.email = saksham1991999@gmail.com. |
| T3 | `pre-flight: npm run type-check (web/)` | PASS | exit 0 before any edit; no foreign failure |
| T3 | `red run: npx vitest run src/test/pages/GuidedCapturePage.test.tsx src/test/lib/router.test.ts` | PASS | Expected red before the implementation: 16 failed, 1 passed (/view3d case). |
| T3 | `npm run type-check` | PASS | exit 0 at HEAD 10ed9f5 |
| T3 | `npm run lint` | PASS | exit 0 at HEAD 10ed9f5 |
| T3 | `npx vitest run src/test/pages/GuidedCapturePage.test.tsx src/test/lib/router.test.ts src/test/api/uploadMedia.test.ts src/test/lib/accountStorage.test.ts src/test/api/routesExist.test.ts` | PASS | exit 0; 5 files, 84 tests passed (page 15, router 2, upload 4, accountStorage 7, routesExist 56 = 54 call cases + 2 fixed cases) |
| T3 | `npm run test:run` | PASS | exit 0; 78 files, 803 tests passed (baseline 78/802). Net +1: page +11, router +1, captureApi tests -4, routesExist cases -7. |
| T3 | `E2E_PORT=3197 VITE_API_BASE_URL=http://127.0.0.1:3600/api/v1 VITE_SUPABASE_URL=http://127.0.0.1:54321 VITE_SUPABASE_PUBLISHABLE_KEY=e2e-placeholder npx playwright test e2e/capture-handoff.spec.ts --project=chromium --reporter=list` | PASS | exit 0; 4 passed (setup + 3). lsof on port 3197 printed nothing first. |
| T3 | `acceptance 7: grep -rn "captureApi\|@/types/capture\|@/api/capture\|registerFrame\|YAW_TARGETS_DEG\|WEB_DEVICE" src e2e (ts/tsx, minus schema.gen.ts); grep -n CAPTURE_SESSION src/constants/queryKeys.ts; grep -rn captureFrames src` | PASS | The first run of grep 1 failed on a zsh glob (unquoted --include=*.ts). The rerun with quoted globs printed nothing. grep 2 printed nothing. grep 3 printed exactly one line: src/test/lib/accountStorage.test.ts:45 (the raw setItem of the old key). |
| T3 | `acceptance 8: git diff --quiet HEAD -- web/src/utils/embedCode.ts docs/embed-parity-golden.html mobile/app/lib/features/share/domain/embed_code.dart web/src/pages/EmbedTourPage.tsx; git diff --quiet HEAD -- web/vite.config.ts` | PASS | both exit 0 |
| T3 | `git diff --numstat -- web/src/constants/queryKeys.ts (before commit)` | PASS | 0 2: only the two CAPTURE_* lines removed (sed line delete; masked keys untouched) |
| T3 | `npx prettier --check on the 9 T3 files other than router.tsx and uploadMedia.test.ts` | PASS | exit 0 after prettier --write on GuidedCapturePage.tsx and its test only. router.tsx (blank line) and uploadMedia.test.ts (3 long lines) keep Prettier drift that was at HEAD f227ee2 before T3; T3 did not format those lines. |
| T3 | `git status --short -- web README.md .claude/skills/spatial-360-tour (after the last commit)` | PASS | prints nothing; full git status also empty |
| T4 | `pre-flight: git log --oneline -20; git status --short (360-tours)` | PASS | HEAD e3b4fa6. No earlier T4 commits or files. Foreign uncommitted: mobile/app/pubspec.yaml, mobile/app/l10n.yaml (not touched). user.email = saksham1991999@gmail.com. |
| T4 | `pre-flight: npm run type-check (web/)` | PASS | exit 0, no foreign error. Log: lanes/tours-web/t4-pre-typecheck.log |
| T4 | `npx vitest run src/test/pages/TourCreatePage.test.tsx (before the page change)` | FAIL | Expected red step: the 3 new cases failed (no button 'Capture with the app'), 6 passed. After the page change: 9 passed. |
| T4 | `npm run type-check` | PASS | exit 0 |
| T4 | `npm run lint` | PASS | exit 0 |
| T4 | `npx vitest run src/test/pages/TourCreatePage.test.tsx src/test/content/bestPages.test.ts src/test/pages/BestPage.test.tsx src/test/scripts/prerenderSeoPages.test.ts` | PASS | 4 files, 71 tests passed |
| T4 | `npm run test:run` | PASS | 78 files, 806 tests passed (803 + 3 new) |
| T4 | `E2E_PORT=3197 VITE_API_BASE_URL=http://127.0.0.1:3600/api/v1 VITE_SUPABASE_URL=http://127.0.0.1:54321 VITE_SUPABASE_PUBLISHABLE_KEY=e2e-placeholder npx playwright test e2e/tour-create.spec.ts --project=chromium --reporter=list` | PASS | 9 passed (setup + 8; baseline 7). Port 3197 free before and after. |
| T4 | `grep -rn -i 'in the browser' src public scripts (web/)` | PASS | Prints nothing (exit 1). |
| T4 | `git diff --quiet HEAD -- web/src/utils/embedCode.ts docs/embed-parity-golden.html mobile/app/lib/features/share/domain/embed_code.dart web/src/pages/EmbedTourPage.tsx web/vite.config.ts` | PASS | exit 0. Embed parity files and vite.config.ts unchanged. |
| T4 | `git status --short -- web README.md .claude/skills/spatial-360-tour` | PASS | Prints nothing after commit 653e31e. Lane clean. |
| T4 | `Prettier drift check: git show e3b4fa6:<file> \| npx prettier --stdin-filepath <file> vs working file` | PASS | T4 adds no drift. TourCreatePage.tsx, its test and bestPages.ts had the same drift at HEAD; e2e/tour-create.spec.ts is clean. |
| T5 | `pre-flight: git log --oneline -20; git status --short (360-tours)` | PASS | No T5 commits or files existed. HEAD 653e31e. Only foreign uncommitted mobile/ changes (not touched). user.email = saksham1991999@gmail.com. |
| T5 | `pre-flight: npm run type-check (web/)` | PASS | exit 0, no foreign error (log t5-pre-typecheck.log) |
| T5 | `pre-edit: PW npx playwright test e2e/public-viewer.spec.ts --project=chromium --reporter=list` | PASS | 12 passed (setup + 11), same as the planner baseline |
| T5 | `red run: npx vitest run src/test/pages/PublicTourPage.test.tsx (tests before the page change)` | PASS | Expected red: 5 failed, 9 passed. The 'no navigator.xr' case has no spy, so it passes before the change. |
| T5 | `npm run type-check` | PASS | exit 0 |
| T5 | `npm run lint` | PASS | exit 0 |
| T5 | `npx vitest run src/test/pages/PublicTourPage.test.tsx src/test/components/PanoramaViewer.test.tsx src/test/pages/EmbedTourPage.test.tsx src/test/pages/TourViewPage.test.tsx src/test/utils/webxr.test.ts src/test/hooks/useImmersiveVrSupport.test.ts` | PASS | 6 files, 54 tests passed (PublicTourPage 14) |
| T5 | `npm run test:run` | PASS | 78 files, 812 tests passed (was 806) |
| T5 | `mutation check: remove each showEnterVr condition in turn, run PublicTourPage.test.tsx` | PASS | No vrSupported: the 3 XR hidden cases fail. No vrTourUrl guard: the empty-base case fails. No enable_vr guard: the settings case fails. File restored. |
| T5 | `post-edit: PW npx playwright test e2e/public-viewer.spec.ts --project=chromium --reporter=list` | PASS | 12 passed, same as before the edits |
| T5 | `grep -n 'webxr\\|isSessionSupported' web/src/components/features/PanoramaViewer.tsx` | PASS | prints nothing (exit 1) |
| T5 | `acceptance 8: git diff --quiet HEAD -- web/src/utils/embedCode.ts docs/embed-parity-golden.html mobile/app/lib/features/share/domain/embed_code.dart web/src/pages/EmbedTourPage.tsx` | PASS | exit 0. web/vite.config.ts and TourViewPage.tsx are also unchanged. |
| T5 | `npx prettier --check on the 3 T5 files` | PASS | Clean at HEAD and after the change |
| T5 | `git status --short -- web README.md .claude` | PASS | Lane clean after commit 846bb45 |
| T6 | `pre-flight: git log --oneline -20; git status --short (360-tours)` | PASS | HEAD 21527f5. The six T6 paths had uncommitted edits from the interrupted first T6 attempt. Each one was checked against the code. Two 'Live' status lines, one splat observation and the unlogged gate claims were corrected. Five foreign mobile/app/packages/pano_capture files are modified and were not touched. user.email = saksham1991999@gmail.com. |
| T6 | `npm run type-check (web/; pre-flight and gate, one run)` | PASS | exit 0 at 2026-12-17 00:09 on HEAD 21527f5 plus the uncommitted T6 Markdown edits. No foreign error. Log: lanes/tours-web/t6b-typecheck.log |
| T6 | `npm run lint (web/)` | PASS | exit 0; t6b-lint.log |
| T6 | `npm run test:run (web/)` | PASS | exit 0; 78 files, 812 tests passed; t6b-test-run.log |
| T6 | `npm run build (web/)` | PASS | exit 0, no warnings, prerendered the 4 best-pages; t6b-build.log |
| T6 | `E2E_PORT=3197 VITE_API_BASE_URL=http://127.0.0.1:3600/api/v1 VITE_SUPABASE_URL=http://127.0.0.1:54321 VITE_SUPABASE_PUBLISHABLE_KEY=e2e-placeholder npx playwright test e2e/capture-handoff.spec.ts e2e/tour-create.spec.ts e2e/public-viewer.spec.ts --project=chromium --reporter=list` | PASS | exit 0: 23 passed (setup 1, capture-handoff 3, tour-create 8, public-viewer 11). Port 3197 was free first. t6b-e2e.log. The gates ran from 00:09 to 00:13. Later edits and both commits changed only Markdown. |
| T6 | `acceptance 7 (web/): dead-code grep with quoted '--include=*.ts' '--include=*.tsx'; grep CAPTURE_SESSION queryKeys.ts; grep -rn captureFrames src` | PASS | The grep ran (exit 1) and printed nothing. CAPTURE_SESSION gave no hit (exit 1). captureFrames gave 1 line, src/test/lib/accountStorage.test.ts:45. The first, unquoted run did not run grep (zsh 'no matches found'); it does not count. t6b-acceptance.log |
| T6 | `acceptance 8: git diff --quiet HEAD -- <embed parity files + EmbedTourPage.tsx>; same against 2bab39d` | PASS | exit 0 against HEAD, and exit 0 against lane start 2bab39d after both commits |
| T6 | `git diff --quiet 454a7ec HEAD -- web/vite.config.ts; git diff --quiet HEAD -- web/vite.config.ts` | PASS | Both exit 0. The owner file was not touched. |
| T6 | `acceptance 9 (360-tours/): Splat Lab grep, seed_properties grep, json.tool evals, evals wording grep, position_m+estimated per file, git check-ignore web/seed_properties` | PASS | Splat Lab: none (exit 1). seed_properties: only SKILL.md:231 (ln -s line). json.tool: exit 0. Wording grep: exit 1. estimated: in both SKILL.md and tour-schema.md. check-ignore: web/.gitignore:28. diff -rq against the .agents copy: 4 files differ (open note; not mirrored). |
| T6 | `git status --short -- web README.md .claude/skills/spatial-360-tour (after the commits)` | PASS | No output (exit 0). Lane clean. Only foreign mobile/ files are modified. |
| Fix | `cd web && npm run type-check` | PASS | exit 0 at 00:33. Tree: HEAD 73cfcb2 plus the uncommitted fixer docs and evals.json edits (later committed as 1e57fd5). Log: tours-v2/lanes/tours-web/fixer-typecheck.log |
| Fix | `cd web && npm run lint` | PASS | exit 0. Log: tours-v2/lanes/tours-web/fixer-lint.log |
| Fix | `cd web && npm run test:run` | PASS | 78 files, 821 tests passed. The baseline after T6 was 78 files, 812 tests; this run adds 9 new tests. Log: tours-v2/lanes/tours-web/fixer-tests.log |
| Fix | `cd web && npm run build` | PASS | exit 0. 0 warnings. It prerenders the 4 best-pages. Log: tours-v2/lanes/tours-web/fixer-build.log |
| Fix | `cd web && E2E_PORT=3197 VITE_API_BASE_URL=http://127.0.0.1:3600/api/v1 VITE_SUPABASE_URL=http://127.0.0.1:54321 VITE_SUPABASE_PUBLISHABLE_KEY=e2e-placeholder npx playwright test e2e/capture-handoff.spec.ts e2e/tour-create.spec.ts e2e/public-viewer.spec.ts --project=chromium --reporter=list` | PASS | 23 passed (setup + 3 lane specs). Port 3197 was free (lsof exit 1). Log: tours-v2/lanes/tours-web/fixer-e2e.log |
| Fix | `npx vitest run src/test/hooks/useImmersiveVrSupport.test.ts src/test/utils/webxr.test.ts src/test/pages/PublicTourPage.test.tsx` | PASS | 3 files, 53 tests passed (targeted, before the commit of 73cfcb2) |
| Fix | `python3 .claude/skills/spatial-360-tour/scripts/overlay_tour_hotspots.py ../360ghar-backend/seed_data/hardcoded/properties/00173-aurelia-sky-residence --tour <lane scratch>/fixer-00173/tour.json --out <lane scratch>/fixer-00173/_overlay` | PASS | exit 0, 'OK: 0 errors, 0 warning(s)', 8 overlays. The draft has provenance ai_generated on all 8 scenes. Seed folder unchanged (same listing, tour.json shasum OK, no _overlay/). Log: tours-v2/lanes/tours-web/fixer-overlay.log |
| Fix | `E4 acceptance 9 greps (from 360-tours/)` | PASS | grep 'Splat Lab' README.md prints nothing. grep -rn seed_properties in the skill shows only the SKILL.md harness lines. The evals 'that folder\|tour.json there' grep prints nothing. position_m with estimated is in both files. json.tool on evals.json exits 0. The ast.parse of the script exits 0. git check-ignore --no-index -v web/seed_properties and web/seed_properties/<id>/tour.json both print web/.gitignore:28. |

**NOT-RUN:**

- T1 (seed): npm run build: this is an end-of-lane gate (T6). T1 changed only docs and .gitignore.
- T1 (seed): Playwright: T1 added or touched no spec.
- T1 (seed): diff -r .claude/skills/spatial-360-tour .agents/skills/spatial-360-tour: .agents is not in the lane scope, so T1 did not mirror it.
- T1 (seed): /local/<id> harness in a browser: the task forbids creating the seed_properties symlink.
- T2 (seed): npm run build: not a T2 gate; T6 runs it with the full lane gates.
- T2 (seed): Playwright: T2 adds and touches no spec.
- T2 (seed): navigator.xr.isSessionSupported('immersive-vr') on a real headset (Quest 3, Vision Pro, Android XR): no device.
- T2 (seed): Store buttons with real store URLs: the store pages do not exist yet; values are unset.
- T2 (seed): 360-vr route /t/:tourId opened from the built link: 360-vr is not deployed (hosted writes prohibited).
- T3: npm run build: an end-of-lane gate (T6), not a T3 gate.
- T3: QR scan with a physical phone, and the universal link opening the tours app: no device, and the association files for the tours app on api.360ghar.com are not deployed.
- T3: Store buttons with real store URLs: the store pages do not exist yet and the values are unset. Unit tests cover the shown and hidden states.
- T3: Backend fallback link https://tours.360ghar.com/tours/create?property_id={id} end to end: the backend deep-link change is not deployed (hosted writes are prohibited).
- T3: Playwright projects firefox, webkit, Mobile Chrome and Mobile Safari: browsers not installed. chromium-authenticated: needs real credentials.
- T3: e2e/tour-create.spec.ts: T3 did not touch it (T4 updates it).
- T4: npm run build: end-of-lane gate (T6).
- T4: Playwright projects firefox, webkit, Mobile Chrome, Mobile Safari: browsers not installed; chromium-authenticated needs real credentials.
- T4: Signed-out fallback link /tours/create?property_id=42 through sign-in end to end: checked by code reading only (LoginPage password, OTP and Google stash keep the query); RegisterPage not checked.
- T4: Backend fallback page https://tours.360ghar.com/tours/create?property_id={id} live: backend change not deployed (hosted writes prohibited).
- T4: Live universal link opening the tours app: needs a device and the association files.
- T5: Enter VR on a real headset (Quest, Vision Pro, Android XR): no device.
- T5: 360-vr route /t/:tourId opened from the link: 360-vr is built by another lane and is not deployed (no hosted writes).
- T5: npm run build: this is an end-of-lane gate (T6).
- T5: Playwright projects other than chromium: browsers not installed; chromium-authenticated needs real credentials.
- T6: QR scan with a physical phone and the universal link opening the tours app: needs a device and the tours-app association files on api.360ghar.com (backend lane, WS7 identity).
- T6: Backend fallback page link https://tours.360ghar.com/tours/create?property_id={id} end to end: the backend tours deep-link entry is not in backend code yet and nothing is deployed (hosted writes prohibited).
- T6: Store buttons with real store URLs: the store pages do not exist; the values are unset.
- T6: Enter VR on a real headset (Quest 3, Vision Pro, Android XR): no device.
- T6: 360-vr route /t/:tourId opened from the web link: 360-vr is not deployed (hosted writes prohibited).
- T6: Playwright projects firefox, webkit, Mobile Chrome, Mobile Safari: browsers not installed. chromium-authenticated: needs real credentials.
- T6: Workers Builds variables VITE_TOURS_APP_STORE_URL, VITE_TOURS_PLAY_STORE_URL, VITE_VR_BASE_URL on the hosted Worker, and any deploy: hosted writes prohibited.
- T6: /local/:propertyId harness in a browser through the seed_properties symlink: the plan does not create the symlink; the ignore rule was checked instead.
- Fix: The 'Enter VR' link showing or hiding on a real devicechange (a headset that connects or disconnects): no device. The hook tests use an EventTarget fake XR system.
- Fix: The /local/:propertyId harness in a browser with a copied seed folder: no task creates web/seed_properties inside the repo. A cp -R run into the lane scratch folder showed the correct layout (seed_properties/<id>/tour.json). It also showed that a trailing slash on the source copies only the contents; the docs now warn about this (8026398).
- Fix: The spatial-360-tour skill evals, including the new provenance assertion: no eval run in this task. The overlay run proves only that the script accepts the provenance key.
- Fix: Sync of .agents/skills/spatial-360-tour/ with the .claude copy: outside the lane scope (see rejected F2).
- Fix: Playwright projects firefox, webkit, Mobile Chrome, Mobile Safari and chromium-authenticated: browsers not installed, and no real credentials.

### Lane: vr (360-vr)

- **Plan:** `360-vr/docs/plans/2026-12-16-tours-v2-p0-vr.md`
- **Commit range:** `702b255..dd8b74a` (17 commits, 2026-12-16 to 2026-12-17).
- The range includes `5a60059` (`build(vr): raise chunk warning threshold`), an owner commit from a separate session.
- **Commits after the recorded gates:** `f85604d` (2026-12-21, `chore(api): sync the backend OpenAPI after tours v2 P0`). This log has no check result for it.
- **Seed tasks** (done before the continuation run, from `p0_seed.json`): T1, T2, T3, T4, T5, T6.
  - T1: `bca4d4c` feat(vr): load 8192 px vr_url textures with a 6144 px fallback
  - T2: `6d8ee6e` refactor(vr): open a tour from a listing or a direct source
  - T3: `1f26e31` feat(vr): parse /t/:tourId and load a public tour by id
  - T4: `c103e73` feat(vr): open a published tour directly at /t/:tourId
  - T5: `ed2fa1d` fix(vr): send view yaw and pitch with scene_view events
  - T6: `e4eea53` feat(vr): call the API host directly in production builds, `8ad0998` docs(plans): record the T6 bundle checks and a NOT-RUN item
- **Run tasks** (this run): T7, T8, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 (seed) | `npm run type-check` | PASS | exit 0 at HEAD 5a60059 (T1 files are unchanged since bca4d4c) |
| T1 (seed) | `npm test` | PASS | exit 0; 3 test files, 32 tests (tourModel 6, sceneTexture 18, logic 8) |
| T1 (seed) | `npm run build` | NOT-RUN | End-of-lane gate (T8), not a T1 gate |
| T2 (seed) | `npm run type-check` | PASS | tsc -p tsconfig.json --noEmit, exit 0, run on the final code |
| T2 (seed) | `npm test` | PASS | 4 test files, 44 tests passed (before T2: 3 files, 32 tests) |
| T2 (seed) | `npm run build` | PASS | Extra check, not a T2 gate. tsc -b && vite build exit 0, 'built in 453ms' |
| T3 (seed) | `npm run type-check` | PASS | exit 0 |
| T3 (seed) | `npm test` | PASS | 6 files, 67 tests passed (new: src/route.test.ts 8, src/tour/directTour.test.ts 15) |
| T3 (seed) | `npm run build` | PASS | extra check, exit 0; dist/ is ignored, tree clean |
| T4 (seed) | `npm run type-check` | PASS | exit 0 |
| T4 (seed) | `npm test` | PASS | 6 files, 80 tests (store.test.ts 22, 12 new for loadDirect/finishExit) |
| T4 (seed) | `npm run build` | PASS | extra check; built in 368ms |
| T4 (seed) | `browser smoke (PLAN Concrete Steps, headless Chromium via 360-tours/web Playwright, no live API)` | PASS | /t/<uuid>?mocktour: enters mock tour (direct, DIRECT_ORIGIN), 0 tour GETs; Esc -> terrace, URL '/', direct null. /t/not-a-uuid: not-found copy, 'Go to the rooftop' link to '/', 0 GETs. /t/<uuid> without mock: exactly 1 GET under StrictMode, error copy (502 from unreachable proxy). |
| T5 (seed) | `npm run type-check` | PASS | exit 0 |
| T5 (seed) | `npm test` | PASS | 7 files, 90 tests passed (new src/tour/viewDirection.test.ts: 10 tests) |
| T5 (seed) | `npm run build` | PASS | exit 0; not a per-task gate, ran as an extra check |
| T6 (seed) | `npm run type-check` | PASS | exit 0, before and after the commit |
| T6 (seed) | `npm test` | PASS | 9 files, 100 tests (baseline was 7 files, 90). Before the guard was added, the 2 HTML-200 tests failed with a SyntaxError. |
| T6 (seed) | `VITE_API_BASE_URL= npm run build` | PASS | Not a T6 gate. The bundle has {VITE_API_BASE_URL:'',PROD:true} and PROD_API_BASE. A scratchpad Vite build with an empty envDir (variable unset) gave {VITE_API_BASE_URL:undefined,PROD:true} and inlined no env object. |
| T7 | `npm run type-check` | PASS | exit 0. Ran on the final code and config. Later README and PLAN text edits do not affect it. |
| T7 | `npm test` | PASS | 9 files, 100 tests passed (same as the T6 baseline) |
| T7 | `npm run build` | PASS | tsc -b && vite build, built in 991ms. Used .env.local (relative /api/v1 base), as expected. |
| T7 | `test -f dist/_headers` | PASS | headers-ok; dist/_headers is the same as public/_headers |
| T7 | `WRANGLER_SEND_METRICS=false npm run deploy:check` | PASS | wrangler 4.156.1: 'Read 46 files from the assets directory ... No bindings found. --dry-run: exiting now.' exit 0. No login. Logs: tours-v2/lanes/vr/t7-gates-1.log and t7-gates-2.log |
| T7 | `WRANGLER_SEND_METRICS=false npx wrangler dev --local --ip 127.0.0.1 --port 8799 + curl -sI (extra check, not a gate)` | PASS | Local workerd, not the Cloudflare edge. 'Parsed 3 valid header rules.' /t/<uuid> gave 200 index.html. /assets/index-*.js gave immutable 1y. /sw.js and /manifest.webmanifest gave no-cache. /_headers and /api/v1/... gave index.html 200. Log: tours-v2/lanes/vr/t7-wrangler-dev.log. The process stopped. |
| T8 | `npm run type-check` | PASS | exit 0 at ce9f7c9 (before the T8 edits), at 3a62c7d and at the final HEAD a28e44d |
| T8 | `npm test` | PASS | 9 files, 100 tests at a28e44d: route 8, apiBase 6, api 4, tourModel 9, directTour 15, viewDirection 10, sceneTexture 18, store 22, logic 8 |
| T8 | `npm run build` | PASS | tsc -b && vite build, exit 0 at a28e44d (built in 360ms). dist/_headers exists (headers-ok) |
| T8 | `WRANGLER_SEND_METRICS=false npm run deploy:check` | PASS | wrangler 4.156.1 dry run, exit 0 at a28e44d: 'Read 46 files from the assets directory ... No bindings found. --dry-run: exiting now.' Nothing deployed |
| T8 | `npx wrangler preview --help / rollback --help / deployments list --help (pinned 4.156.1)` | PASS | All three commands that README Deploy names exist. Help output only; no login |
| T8 | `browser smoke (old-scratchpad/vr-t4-smoke/smoke.cjs copied to lanes/vr/t8-smoke, Vite dev on port 5199, unreachable proxy, no live API)` | PASS | Ran at ce9f7c9, after the T5-T7 changes. /t/<uuid>?mocktour enters the direct mock tour (0 tour GETs, 0 page errors); Esc goes to the terrace with URL '/'. /t/not-a-uuid shows the not-found copy and a rooftop link, with 0 GETs. /t/<uuid> with no mock sends 1 GET and shows the error copy (502). Dev server stopped |
| T8 | `git status --short` | PASS | Empty after the final commit. vite.config.ts is not modified: the owner committed it as 5a60059 (D32) |
| Fix | `npm run type-check (360-vr)` | PASS | exit 0 at dd8b74a |
| Fix | `npm test (360-vr)` | PASS | 9 files, 112 tests passed at dd8b74a (src/state/store.test.ts 30, tourModel 11, apiBase 8) |
| Fix | `npm run build (360-vr)` | PASS | exit 0, built in 456ms at dd8b74a. Log: tours-v2/lanes/vr/fixer-fullgates-head.log |
| Fix | `WRANGLER_SEND_METRICS=false npm run deploy:check (extra, dry run only)` | PASS | exit 0: 'Read 46 files from the assets directory ... No bindings found. --dry-run: exiting now.' Nothing was deployed. |
| Fix | `grep dist/assets/index-*.js for the API base (extra, VR-2 check)` | PASS | The bundle has VITE_API_BASE_URL:`/api/v1`,PROD:!0 and /^https?:\/\//i.test(t)?t:yF, where yF is PROD_API_BASE https://api.360ghar.com/api/v1 |

**NOT-RUN:**

- T1 (seed): TourView runtime path: the loadFirst(hiCandidates(...)) call with the real TextureLoader and gl.capabilities.maxTextureSize has no automated test. No browser smoke ran. Only the pure functions have tests (D14: node tests only).
- T1 (seed): Real 8192 px vr_url load and the fallback when R2 CORS fails: no R2, no headset, and live calls are prohibited.
- T1 (seed): npm run build: end-of-lane gate, owned by T8.
- T2 (seed): Browser smoke of the listing tour (enter, doormat, exit): no browser check ran. TourView, Doormat and App have only type-check cover. The listing path is unchanged by design, but no run confirmed it.
- T4 (seed): Real Quest 3 / Quest Browser entry on /t/:tourId: no device
- T4 (seed): /t/:tourId with a real published tour on a reachable backend: live API calls are prohibited; the smoke used ?mocktour and an unreachable proxy
- T5 (seed): Live POST /public/tours/{id}/events with yaw and pitch (the backend accepts the VR scene_view body): live API calls are prohibited, and the DEV ?mocktour tour has id: null, so the T4 smoke sends no events. The JSON body is checked against the backend ranges in viewDirection.test.ts. The TourView scene_view line has no automated test. Recorded in PLAN NOT-RUN.
- T6 (seed): Production build in a browser on a static host: a direct call to api.360ghar.com with CORS, and the guard message on the SPA fallback page. Reason: no deploy and no live API calls in this phase. A fetch stub covers the guard. Recorded in the PLAN NOT-RUN list.
- T7: npx wrangler login, npx wrangler deploy, npx wrangler rollback, npx wrangler preview: deploys and hosted writes are prohibited in this phase. The owner runs them.
- T7: Custom Domain vr.360ghar.com (DNS record and certificate): the host is a placeholder and needs the owner's Cloudflare account.
- T7: curl -sI https://vr.360ghar.com/t/<uuid> on the real host: nothing is deployed.
- T7: _headers rules and the SPA fallback on the Cloudflare edge: no deploy. Only the local workerd run (wrangler dev --local) checked them.
- T7: Backend CORS for https://vr.360ghar.com: backend repo, outside this lane. Owner prerequisite.
- T7: R2 media CORS for the VR host (vr_url 8192 px textures): R2 is not available here.
- T7: Workers Builds (CI) setup: Cloudflare dashboard, owner only.
- T7: Horizon Store PWA packaging (ovr-platform-util): needs a Meta developer account.
- T7: npm ci: not run. npm install -D --save-exact wrangler@4.156.1 ran again and did not change package-lock.json.
- T8: npx wrangler deploy to Cloudflare: deploys are prohibited in this phase; the owner runs it.
- T8: Custom domain vr.360ghar.com (DNS record, certificate, route): the hostname is a placeholder and needs the owner's Cloudflare account.
- T8: Backend CORS for https://vr.360ghar.com: this is in the backend repo, not this lane.
- T8: R2 media CORS for the VR host (vr_url textures): this is WS0 infrastructure, and R2 is not available here.
- T8: ?emulate Quest 3 emulator on /t/:tourId with a real published tour: no published tour on a reachable backend, and live API calls are prohibited.
- T8: TourView sharp-texture path with the real TextureLoader (T1): the vr_url load and the 6144 px fallback never ran in a browser. The mock tour has vr: null, and there is no test tour with vr_url and no R2. Only the unit tests cover it.
- T8: Browser smoke of a listing tour (T2): listings need the live API, which is prohibited. The smoke proxy is unreachable, so the rooftop has no listings.
- T8: Doormat on a direct tour in a browser: the doormat shows only when the camera looks down, and the smoke does not look down. The text is WebGL, so a check needs a screenshot review. tourListing has unit tests.
- T8: Live POST /public/tours/{id}/events with yaw and pitch (T5): live API calls are prohibited, and the mock tour has id: null, so it sends no events. The body is checked only by a unit test.
- T8: A production build on a static host (T6): no deploy and no live API calls, so there is no direct call with CORS and no browser check of the guard message. A fetch stub covers the guard.
- T8: Real Quest 3: 8192 px texture memory and frame rate, and Quest Browser entry from the tours web Enter VR button. No device.
- T8: Vision Pro Safari and Android XR Chrome: no device.
- T8: npm run api:sync && npm run api:types: deferred to phase end (D11).
- T8: Horizon Store PWA packaging (ovr-platform-util): needs a Meta developer account.
- T8: Workers Builds (CI) setup: Cloudflare dashboard, owner only.
- T8: _headers rules and the SPA fallback on the Cloudflare edge: no deploy. Only the T7 local wrangler dev --local run checked them.
- T8: npm ci (README Deploy): not run, because it deletes and reinstalls node_modules. T7's npm install did not change the lock file.
- T8: npx wrangler login, preview, rollback and deployments list: they need the owner's Cloudflare login. T8 ran only --help for the last three.
- T8: curl -sI https://vr.360ghar.com/t/<uuid> (README Deploy check): there is no deploy to check.
- Fix: Browser smoke of the VR-3 race on /t/<uuid> (a slow GET, then open an orb, exit, and see the direct tour open): it needs a real or delayed backend and a WebGL browser. The store tests cover the logic. The App, TourView and Landing wiring has no automated test (D14: node tests only).
- Fix: advisor review: the advisor tool was rate-limited in this run.
- Fix: All earlier lane NOT-RUN items stay as they are: wrangler deploy, the vr.360ghar.com custom domain, backend CORS, R2 CORS, Quest, Vision Pro and Android XR devices, api:sync and api:types (phase-end E3), the Horizon Store PWA, and Workers Builds CI.

### Lane: ghar-app (360-ghar-app)

- **Plan:** `360-ghar-app/docs/plans/2026-12-16-tours-v2-create-tour-link.md`
- **Commit range:** `20214db..468dcb0` (15 commits, 2026-12-16).
- Full-suite baseline at `0a2df3f`: 3794 passed, 0 failed in 243 suites (seed T1).
- **Commits after the recorded gates:** None.
- **Seed tasks** (done before the continuation run, from `p0_seed.json`): T1, T2, T3.
  - T1: `0bcc333` docs(plans): record the test baseline for the tours v2 app lane, `429e371` feat(tour): play tours.360ghar.com tours in the tour WebView
  - T2: `5a453c0` feat(config): add 360 Tours store URLs and the create tour link, `abb681a` docs(plans): record the T2 payload check count defect
  - T3: `04e04df` feat(property): add the owner create 360 tour card, `2044e5c` docs(plans): record the create tour card details found in T3, `20f0cb4` docs(plans): correct the Riverpod version and AppConfig notes in D14
- **Run tasks** (this run): T4, T5, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 (seed) | `flutter test --file-reporter "json:<old-scratchpad>/ghar-app-baseline.json" (full suite, unchanged tree at 0a2df3f)` | PASS | Exit 0, 'All tests passed!'. The JSON ends with a done event (success true). 243 suites = 243 test files. Counts: passed=3794 failed=0 skipped=0. No FAIL lines. |
| T1 (seed) | `git status --short -- test/visual/failures/ (after the baseline run)` | PASS | Printed nothing. The 8 tracked PNGs did not change. No untracked PNG was added. Nothing restored. |
| T1 (seed) | `flutter analyze (after the Part B change)` | PASS | No issues found! (ran in 3.2s) |
| T1 (seed) | `flutter test --file-reporter json:.../ghar-app-t1-gate.json test/core/utils/tour_url_test.dart test/core/widgets/common/tour_webview_test.dart test/core/routes test/features/tour test/features/discover test/features/property_details/presentation/widgets/property_media_hub_test.dart` | PASS | Exit 0, passed=241 failed=0 skipped=0. All 7 new tests ran and passed. Before the change (red run): tour_url_test.dart did not compile (toursHost missing), and the 2 new tours-host widget tests failed. |
| T1 (seed) | `git status --short -- test/visual/failures/ (after the gate run)` | PASS | Printed nothing. No tracked PNG rewritten and no untracked PNG. |
| T1 (seed) | `<fvm-3.44.6>/dart format <4 changed Dart files>` | PASS | Formatted 4 files (0 changed). |
| T2 (seed) | `<fvm-3.44.6>/flutter analyze` | PASS | Printed "No issues found! (ran in 3.1s)". |
| T2 (seed) | `<fvm-3.44.6>/flutter test test/core/config/app_config_test.dart test/core/utils/tours_app_link_test.dart` | PASS | "+26: All tests passed!" The run had no failures, and the baseline has none either. Before the code existed, both files failed to load (test-first). |
| T2 (seed) | `bash -n netlify-build.sh` | PASS | exit 0 |
| T2 (seed) | `Plan "T2 payload check" script, copied exactly` | FAIL | It printed five lines that end in "2 2", not "1 1", and exited 0 (all five blocks compile). On the unchanged tree it printed "0 0". This is a defect in the script: the required line "TOURS_APP_STORE_URL": env("TOURS_APP_STORE_URL") holds the quoted key twice. Recorded as plan D13. |
| T2 (seed) | `Payload key check: count of '"KEY":' (with colon) and an ast parse of each payload dict` | PASS | Both printed five lines that end in "1 1" (build.yml, release-ios.yml, maestro-e2e.yml x2, netlify-build.sh). The env() argument equals the key. |
| T2 (seed) | `grep -c secrets.TOURS_APP_STORE_URL / secrets.TOURS_PLAY_STORE_URL on the three workflows` | PASS | build.yml 1/1, release-ios.yml 1/1, maestro-e2e.yml 2/2. The diff only adds lines. The required list, the secrets-check job and the netlify :? lines did not change. |
| T2 (seed) | `actionlint .github/workflows/build.yml .github/workflows/release-ios.yml .github/workflows/maestro-e2e.yml 2>&1 \| grep -cE '^\.github/workflows/[^:]+:[0-9]+:[0-9]+: '` | PASS | Count 12, the same as the baseline. actionlint exits 1 before and after this task. The findings (without line numbers) are the same as before. |
| T2 (seed) | `git status --short -- test/visual/failures/` | PASS | Empty after the test runs: no tracked PNG was rewritten and no untracked PNG was added. |
| T2 (seed) | `dart format --set-exit-if-changed (the 4 changed Dart files, fvm 3.44.6 dart)` | PASS | 0 changed |
| T3 (seed) | `<fvm-3.44.6>/flutter analyze` | PASS | No issues found! (run on the final tree before the commit) |
| T3 (seed) | `<fvm-3.44.6>/flutter test test/core/controllers/signed_in_user_id_provider_test.dart test/core/data/models/property_model_owner_test.dart test/features/property_details/presentation/widgets/create_tour_card_test.dart test/core/translations test/core/controllers/auth_controller_test.dart --file-reporter json:<old-scratchpad>/ghar-app-t3-gate.json` | PASS | exit 0, passed=80 failed=0 skipped=0 in 6 suites. No FAIL lines. The baseline has no failures, so there are no pre-existing failures to report. |
| T3 (seed) | `git status --short -- test/visual/failures/` | PASS | No output after the gate run. No golden image was rewritten or added. |
| T3 (seed) | `<fvm-3.44.6>/dart format --output=none --set-exit-if-changed <the 7 changed Dart files>` | PASS | 0 files changed |
| T3 (seed) | `<fvm-3.44.6>/flutter test test/features/property_details test/core/data/models test/core/utils/tours_app_link_test.dart test/core/config/app_config_test.dart` | PASS | Extra check: 427 tests passed |
| T3 (seed) | `mutation check: remove the context.mounted guard in CreateTourCard._open, run the 'a card removed' tests, then restore the file` | PASS | Both tests failed with 'Looking up a deactivated widget's ancestor is unsafe'. The file was restored byte for byte (cmp). |
| T4 | `<fvm-3.44.6>/flutter analyze` | PASS | No issues found! (ran in 4.2s) |
| T4 | `<fvm-3.44.6>/dart format --output=none --set-exit-if-changed <7 changed Dart files>` | PASS | Formatted 7 files (0 changed), exit 0. |
| T4 | `flutter test --file-reporter json:.../tours-v2/lanes/ghar-app/ghar-app-t4-targeted.json test/features/property_details test/features/likes test/features/explore test/features/visits test/visual/property_details_golden_test.dart` | PASS | exit 0, 'All tests passed!'. passed=449 failed=0 skipped=0. Goldens give the same result as the baseline (all pass; no --update-goldens). Failures-folder check after the run: git status --short -- test/visual/failures/ printed nothing. |
| T4 | `flutter test --file-reporter json:.../tours-v2/lanes/ghar-app/ghar-app-t4.json (full suite)` | PASS | exit 0, 'All tests passed!', done event success true. Counts line: passed=3850 failed=0 skipped=0 in 247 suites (baseline 3794/0/0 in 243 suites; T2 and T3 added 4 test files). Pre-existing failures: none (the baseline has none). New failures: none. Failures-folder check after the run: printed nothing (no tracked PNG rewritten, no untracked PNG). |
| T4 | `Mutation check 1: make the Consumer slot always return SizedBox.shrink, run property_details_view_test.dart --plain-name 'create 360 tour card', restore` | PASS | The 4 owner tests failed and the 2 non-owner tests passed (+2 -4). The file was restored byte for byte (cmp); git diff --stat unchanged. |
| T4 | `Mutation check 2: remove the guest override from likes_two_pane_test.dart, run that file, restore` | PASS | The 1280x800 test failed with "You must initialize the supabase instance" (+1 -1). This confirms the override is needed. The file was restored byte for byte (cmp); git status clean. |
| T4 | `git status --short (after both commits)` | PASS | Empty. No lane change left and no file under test/visual/failures/. |
| T5 | `<fvm-3.44.6>/flutter analyze` | PASS | Ran on the final tree at beffdbc and before the commit: "No issues found!". |
| T5 | `<fvm-3.44.6>/flutter test --coverage --file-reporter "json:<tours-v2>/lanes/ghar-app/ghar-app-t5.json"` | PASS | Ran at 9d00bc7 on a clean tree. Exit 0, "All tests passed!". The JSON ends with a done event (success true). Plan summary script: passed=3850 failed=0 skipped=0 in 247 suites, no FAIL line. Baseline: 3794/0/0 in 243 suites. No pre-existing failures and no new failures. beffdbc changes docs only, and no test, tool or workflow reads those docs (grep checked). |
| T5 | `python3 sum(LH)/sum(LF) over coverage/lcov.info (rule in .github/workflows/lint.yaml)` | PASS | 18065 / 19456 = 92.85 % line coverage. CI gate 85 %. coverage/ is gitignored and not committed. |
| T5 | `python3 -c "import csv; r=list(csv.reader(open('docs/feature_tracker.csv', newline=''))); print(len(r), {len(x) for x in r}, r[-1][0], r[-1][6])"` | PASS | Printed "104 {10} PD-008 automated_verified". Also wc -l = 104, and the last line equals the plan line byte for byte. |
| T5 | `git status --short -- test/visual/failures/ (after the full run)` | PASS | Printed nothing. No tracked PNG was rewritten and no untracked PNG was added. Nothing restored. |
| T5 | `git status --short (after the commit)` | PASS | Printed nothing. No lane change is left. |
| Fix | `<fvm-3.44.6>/flutter analyze (from 360-ghar-app, HEAD 468dcb0)` | PASS | No issues found! (ran in 3.5s) |
| Fix | `<fvm-3.44.6>/flutter test --file-reporter json:<tours-v2>/lanes/ghar-app/ghar-app-fixer-full.json (full suite)` | PASS | Exit 0, 'All tests passed!'. JSON summary: passed=3856 failed=0 skipped=0 in 247 suites, with no FAIL line. This matches the F1-fix record in the plan (3856 passed, 247 suites). The baseline at 0a2df3f was 3794 passed and 0 failed in 243 suites. Log: .../tours-v2/lanes/ghar-app/ghar-app-fixer-full.log |
| Fix | `git status --short -- test/visual/failures/ (after the full run)` | PASS | Printed nothing. No tracked PNG was rewritten and no untracked PNG appeared. |
| Fix | `git status --short (360-ghar-app, end of task)` | PASS | Printed nothing. The lane is clean. |
| Fix | `git grep -n -i 'iframe shell\|same path as Kuula' -- docs AGENTS.md lib test docs/feature_tracker.csv` | PASS | No stale wording found. Every hit says that Kuula uses the iframe shell and that tours.360ghar.com loads top-level (usesIframeShell). The PD-008 row in the CSV is still identical to the plan line. |

**NOT-RUN:**

- T1 (seed): A real tours.360ghar.com tour plays in a native WKWebView or Android WebView (iframe shell, gyroscope, network). Reason: this lane runs no iOS or Android builds, and the widget tests use the fake WebView platform.
- T2 (seed): GitHub workflows (build.yml, release-ios.yml, maestro-e2e.yml) with the two new keys: not run (no push). Only static checks ran.
- T2 (seed): Netlify web build with the two new keys: not run (no deploy). Only bash -n and the payload checks ran.
- T2 (seed): Full flutter test suite: not part of the T2 gates (T4 and T5 run it).
- T3 (seed): Universal link into the 360 Tours app on a real device. Reason: the tours app is not in the stores, and there are no device builds in this lane.
- T3 (seed): Store buttons against real store pages. Reason: the store URLs stay empty until the 360 Tours app is released (WS7).
- T3 (seed): CreateTourCard in a web build (kIsWeb true). Reason: VM tests always have kIsWeb false. Only the T2 pure tests of storeLinksFor cover the web branch.
- T4: The universal link https://api.360ghar.com/tours/create/{id} opens the 360 Tours app on a real device. Reason: the tours app is not released, its bundle ID is not decided, the association files are not served, and this lane makes no device builds.
- T4: The full-suite coverage run (flutter test --coverage). Reason: it is a T5 gate, not a T4 gate.
- T5: The universal link opens the installed 360 Tours app on a real iPhone or Android phone. Reason: the tours app is not released, its bundle ID is not decided, the association files are not served, and this lane runs no device builds.
- T5: The backend fallback page at https://api.360ghar.com/tours/create/{id}. Reason: it is backend lane work and is not deployed.
- T5: A real tours.360ghar.com tour plays in a native WKWebView or Android WebView. Reason: this lane runs no iOS or Android builds; widget tests use the fake WebView platform.
- T5: Store buttons against real store pages. Reason: the store URLs stay empty until the 360 Tours app is released (WS7).
- T5: The GitHub Actions workflows and the Netlify build with TOURS_APP_STORE_URL and TOURS_PLAY_STORE_URL. Reason: no push and no deploy; only the T2 static checks ran.
- Fix: Pause that stops hotspot audio and video for a real tours.360ghar.com tour in a native WKWebView or Android WebView, on a hidden tab and in the background. Reason: this lane makes no iOS or Android builds. The fake WebView platform in the widget tests has no DOM, so the tests prove the load path and that the pause script goes to the top-level document. They do not prove that the media stops.
- Fix: Real tours.360ghar.com top-level playback in a native WebView (gyroscope, network). Reason: no device builds in this lane.

### Lane: web-ui (360ghar-web-ui)

- **Plan:** `360ghar-web-ui/docs/plans/2026-12-16-tours-v2-create-tour-link.md`
- **Commit range:** `f90475d..8eb5519` (13 commits, 2026-12-16).
- **Commits after the recorded gates:** `54b6d1d` (2026-12-21, `chore(api): sync the backend OpenAPI after tours v2 P0`). This log has no check result for it.
- **Seed tasks** (done before the continuation run, from `p0_seed.json`): T1, T2, T3, T4, T5.
  - T1: `70de1b5` feat(property): add the tour frame contract and headers module
  - T2: `d9945a5` feat(property): render tours.360ghar.com embeds with the tours frame contract
  - T3: `1946a38` feat(tours-app): add the Create 360 tour link and store env config
  - T4: `2bb2427` feat(tours-app): add the Create 360 tour call to action
  - T5: `e3550a2` feat(account): link owners to Create 360 tour
- **Run tasks** (this run): T6, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 (seed) | `pnpm lint` | PASS | exit 0, no problems |
| T1 (seed) | `pnpm typecheck` | PASS | astro check 0 errors (884 files) and tsc --noEmit exit 0 |
| T1 (seed) | `pnpm test` | PASS | 172 files, 1235 passed, 1 skipped. The 2 new files have 78 tests. |
| T2 (seed) | `pnpm lint (360ghar-web-ui)` | PASS | exit 0, no problems |
| T2 (seed) | `pnpm typecheck (360ghar-web-ui)` | PASS | exit 0; astro check 0 errors, 0 warnings (884 files); tsc clean |
| T2 (seed) | `pnpm test (360ghar-web-ui)` | PASS | 172 files, 1240 passed, 1 skipped. The 5 new scan tests failed before the code change and pass after it. |
| T2 (seed) | `pnpm exec playwright test tests/e2e/property.spec.ts` | NOT-RUN | Needs live listing 182 through API_ORIGIN (production in .env). The brief forbids live API calls. |
| T3 (seed) | `pnpm lint` | PASS | eslint exit 0, no problems printed. |
| T3 (seed) | `pnpm typecheck` | PASS | astro check: 886 files, 0 errors, 0 warnings, 5 hints (hints in files not touched, e.g. tests/e2e/chat-parity.spec.ts); tsc --noEmit exit 0. |
| T3 (seed) | `pnpm test` | PASS | 173 files passed; 1262 passed, 1 skipped. 22 new tests in src/features/tours-app/links.test.ts. |
| T4 (seed) | `pnpm lint` | PASS | eslint . exit 0, 0 problems |
| T4 (seed) | `pnpm typecheck` | PASS | astro check + tsc: 889 files, 0 errors, 0 warnings, 5 hints (all 5 hints were there before this task) |
| T4 (seed) | `pnpm test` | PASS | 174 files, 1279 passed, 1 skipped. clientImports.test.ts green. src/features/tours-app: 39 tests (22 T3 + 17 new) |
| T5 (seed) | `pnpm lint` | PASS | exit 0, 0 problems |
| T5 (seed) | `pnpm typecheck` | PASS | exit 0; astro check 889 files, 0 errors, 0 warnings, 5 hints; tsc --noEmit exit 0 |
| T5 (seed) | `pnpm test` | PASS | 174 files passed; 1279 passed, 1 skipped |
| T5 (seed) | `API_ORIGIN=http://127.0.0.1:9 PUBLIC_GOOGLE_MAPS_API_KEY= pnpm dev; curl .../dev-api/api/v1/properties?limit=1` | PASS | Printed 502, not 200. Server bound 127.0.0.1:4321. .env has PUBLIC_API_BASE=/dev-api. No PUBLIC_TOURS_* vars set. |
| T5 (seed) | `pnpm exec playwright test tests/e2e/account.spec.ts tests/e2e/post-property.spec.ts --project=desktop --project=phone -g "listings show status\|an empty account\|posts the payload"` | PASS | Red before the change: 6 failed, each at a new assertion. Green after the change: 6 passed. A temporary Maps route counter in 'posts the payload' counted 0 maps.googleapis.com requests. The counter was removed before the commit, and the committed file was not run again. |
| T5 (seed) | `pnpm exec playwright test ... -g "the overview shows\|edit mode: loads\|listings show status\|an empty account\|posts the payload"` | PASS | 10 passed (desktop and phone), including the 2 D20 guard assertions. Same safe env. Maps counter only in 'posts the payload' (0 requests). |
| T5 (seed) | `pnpm build` | NOT-RUN | Not a T5 gate. It is the T6 full lane gate. |
| T6 | `pnpm lint` | PASS | Exit 0, 0 problems. Ran on e3550a2, then again on the final tree after the docs edits. |
| T6 | `pnpm typecheck` | PASS | astro check: 889 files, 0 errors, 0 warnings, 5 hints. The hints are in AppDownload.tsx, cap.ts, share.ts and chat-parity.spec.ts, none of them lane files. tsc exit 0. Ran before and after the docs edits. |
| T6 | `pnpm test` | PASS | 174 files, 1279 passed, 1 skipped. Ran before and after the docs edits. The 4 lane test files hold 122 tests, and all pass. |
| T6 | `API_ORIGIN=http://127.0.0.1:9 pnpm build` | PASS | Exit 0. It ran once on e3550a2 with no dev server running, before the docs-only commits. The /virtual-tour page script bundle calls applyTourFrame. The CreateTour chunk inlines PUBLIC_TOURS_* as undefined, so no badges show. LIVE CALL: the build prerenders /faq, which sends GET /api/v1/faqs/public to https://api.360ghar.com. The .env value is inlined and the shell override does not change it. The call is read-only, with no writes. /faq has 14 questions (773 ms). |
| T6 | `API_ORIGIN=http://127.0.0.1:9 PUBLIC_GOOGLE_MAPS_API_KEY= pnpm dev; curl /dev-api/api/v1/properties?limit=1; pnpm exec playwright test tests/e2e/account.spec.ts tests/e2e/post-property.spec.ts --project=desktop --project=phone -g "the overview shows\|edit mode: loads\|listings show status\|an empty account\|posts the payload"` | PASS | The proxy check printed 502. 10 passed (desktop and phone) on the committed T5 spec files. The dev server was then stopped with astro dev stop, and port 4321 is free. |
| Fix | `pnpm lint (360ghar-web-ui, HEAD 8eb5519)` | PASS | eslint . exit 0, no problems |
| Fix | `pnpm typecheck` | PASS | exit 0. astro check: 889 files, 0 errors, 0 warnings, 5 hints (the same 5 hints as before the lane). tsc clean. |
| Fix | `pnpm test` | PASS | 174 test files passed. 1307 passed, 1 skipped. Same counts as the earlier fix run. |
| Fix | `pnpm build` | PASS | exit 0, no dev server running. git status --short was empty after the build. |
| Fix | `API_ORIGIN=http://127.0.0.1:9 PUBLIC_GOOGLE_MAPS_API_KEY= pnpm dev; curl http://localhost:4321/dev-api/api/v1/properties?limit=1` | PASS | The proxy check printed 502, so no live API was reachable. Afterwards the dev server was stopped with pnpm exec astro dev stop, and port 4321 was free. |
| Fix | `pnpm exec playwright test tests/e2e/account.spec.ts tests/e2e/post-property.spec.ts --project=desktop --project=phone -g "the overview shows\|an empty account\|listings show status\|tour rule of the property pages\|posts the payload\|edit mode"` | PASS | 14 passed (desktop and phone). This includes the two F2/F3 tests: 'account: listings use the tour rule of the property pages for Create 360 tour' and 'edit mode: a listing with a linked 360 tour gets no Create 360 tour link'. |
| Fix | `pnpm exec playwright test tests/e2e/property.spec.ts` | NOT-RUN | The pages load live listing 182 on the server through API_ORIGIN (production in .env). The brief forbids live API calls. |

**NOT-RUN:**

- T1 (seed): pnpm build: this is a T6 full-lane gate. The task gates do not include it.
- T2 (seed): tests/e2e/property.spec.ts (whole file: the new tours embed test and the two edited Kuula tests): the pages load listing 182 on the server through API_ORIGIN. API_ORIGIN is production in .env, no local backend serves that listing, and the brief forbids live calls. Lint, typecheck and the T1 applyTourFrame/TourFrame unit tests cover the logic.
- T3 (seed): Plan NOT-RUN item 7: real store URLs. The 360 Tours store pages do not exist yet (WS7). Unit tests cover set, unset and invalid values.
- T3 (seed): Plan NOT-RUN item 5: the universal link https://api.360ghar.com/tours/create/{id} opens the 360 Tours app. Needs the backend registry entry (backend lane), a deploy and a device.
- T3 (seed): pnpm build: not a T3 gate; T6 runs it. No file imports links.ts yet, so no build has bundled the two import.meta.env reads.
- T4 (seed): Real store URLs: the store pages do not exist yet (plan NOT-RUN item 7). Unit tests cover set and unset links.
- T4 (seed): Screenshots and any browser render of the CTA at 360/768/1440 px (plan NOT-RUN item 8). Nobody checked the badge focus ring or hover in a browser.
- T4 (seed): pnpm build: it is the end-of-lane gate (T6).
- T5 (seed): Plan item 5: the universal link https://api.360ghar.com/tours/create/{id} opens the 360 Tours app. Needs the backend registry entry, a deploy and a device.
- T5 (seed): Plan item 6: the backend fallback page at /tours/create/* when the app is not installed. Backend lane, needs the live host.
- T5 (seed): Plan item 7: real store URLs. The store pages do not exist yet (WS7). The badges did not render in the e2e run, because the env vars are unset.
- T5 (seed): Plan item 8: screenshots at 360, 768 and 1440 px checked by eye. This lane has no visual review step.
- T5 (seed): The committed spec files were not run again after the removal of the temporary Maps counter. Only the counter lines changed. Lint and typecheck passed after the removal.
- T6: tests/e2e/property.spec.ts (tours embed test and Kuula no-sandbox checks): pages load listing 182 server-side through API_ORIGIN (production in .env); live API calls in tests are forbidden. Unit tests of applyTourFrame/TourFrame and source scans cover the logic.
- T6: Deployed tours Worker lets 360ghar.com frame https://tours.360ghar.com/embed/{tourId}: needs the live host.
- T6: Published tour linked to a test property shows on 360ghar.com end to end: needs the backend fill rule (R28) and a deploy.
- T6: Gyroscope on a real phone and WebXR on a Quest inside the frame: needs devices.
- T6: Universal link https://api.360ghar.com/tours/create/{id} opens the 360 Tours app and association files cover it: needs the backend registry entry (R28; not in registry.py on 2026-12-16), a deploy and a device.
- T6: Backend fallback page at /tours/create/* when the app is not installed: backend lane, live host.
- T6: Real store URLs and a browser render of the store badges: store pages do not exist yet (WS7). Unit tests cover set, unset and invalid values.
- T6: Screenshots at 360, 768 and 1440 px checked by eye: no visual review step in this lane run.
- T6: pnpm build on the final tree d4b2303/bca8def: not rerun, because those commits change docs only and a rerun would call the production FAQ endpoint again.
- Fix: tests/e2e/property.spec.ts (the tours embed test and the Kuula checks that now expect OTHER_TOUR_SANDBOX): it needs live listing 182 through API_ORIGIN (production), and the brief forbids live calls. The unit tests for tourFrameAttrs, applyTourFrame and TourFrame cover the logic.
- Fix: A real Kuula tour (listing 75) under OTHER_TOUR_SANDBOX, including gyroscope and VR orientation lock on a phone: this needs the live host and devices.
- Fix: The plan's NOT-RUN items 1 to 8 are unchanged: tours Worker framing, end-to-end publish to the site, devices, the universal link, the backend fallback page, real store URLs, and screenshots.

### Lane: admin (360ghar-admin-dashboard)

- **Plan:** `360ghar-admin-dashboard/docs/plans/2026-12-16-tours-v2-admin.md`
- **Commit range:** `ec69c6c..54ff5df` (23 commits, 2026-12-16 to 2026-12-21).
- The range includes `1b84ffa` (`build(admin): remove config and chunk warnings`), an owner commit from a separate session.
- The fix-pass gates ran at `4b39daa`. `54ff5df` is the docs commit that records them.
- **Commits after the recorded gates:** None.
- **Run tasks** (this run): T1, T2, T3, T4, T5, T6, T7, then the review-fix pass.

| Task | Command | Result | Detail |
|---|---|---|---|
| T1 | `npm run api:sync && npm run api:types` | PASS | openapi/openapi.json is byte-identical to 360ghar-backend/docs/openapi.json (ce183a2, clean). schema.gen.ts has "/api/v1/admin/tours/jobs" (line 4765) and AdminAIJob (line 7234). |
| T1 | `npm run typecheck` | PASS | Before the fix: 2 errors (NOTIFICATION_TYPE_LABELS and TYPE_CATEGORY in src/hooks/useNotifications.ts). After: 0. |
| T1 | `npm run typecheck:tests` | PASS |  |
| T1 | `npm run lint` | PASS |  |
| T1 | `npm test` | PASS | 495 tests in 100 files (equal to baseline; no test changed). |
| T2 | `npm run typecheck` | PASS | Log: tours-v2/lanes/admin/t2_typecheck.log |
| T2 | `npm run typecheck:tests` | PASS | Log: tours-v2/lanes/admin/t2_typecheck_tests.log |
| T2 | `npm run lint` | PASS | 0 warnings. Log: tours-v2/lanes/admin/t2_lint.log |
| T2 | `npm test` | PASS | 586 tests in 104 files (baseline 495 in 100). Log: tours-v2/lanes/admin/t2_test.log. With the invalidation tags removed, both refetch tests failed, so they detect a missing tag. |
| T3 | `npm run typecheck` | PASS | HEAD 0db1794. Log: tours-v2/lanes/admin/t3_rerun_typecheck.log |
| T3 | `npm run typecheck:tests` | PASS | HEAD 0db1794. Log: tours-v2/lanes/admin/t3_rerun_typecheck_tests.log |
| T3 | `npm run lint` | PASS | HEAD 0db1794. Log: tours-v2/lanes/admin/t3_rerun_lint.log |
| T3 | `npm test` | PASS | HEAD 0db1794: 650 tests in 111 files pass (the plan's T3 count was 598 in 106). The 3 T3 test files in verbose mode: 20 of 20 pass. Logs: t3_rerun_test.log, t3_rerun_t3_files.log |
| T4 | `npm run typecheck` | PASS | Ran at HEAD 0db1794, not at 3654e18. Log: tours-v2/lanes/admin/t4_recheck_typecheck.log |
| T4 | `npm run typecheck:tests` | PASS | Ran at HEAD 0db1794. Log: tours-v2/lanes/admin/t4_recheck_typecheck_tests.log |
| T4 | `npm run lint` | PASS | Ran at HEAD 0db1794 (eslint --max-warnings=0). Log: tours-v2/lanes/admin/t4_recheck_lint.log |
| T4 | `npm test` | PASS | Ran at HEAD 0db1794 at load average 20: 650 tests in 111 files pass. TourCreditsPage.test.tsx and credits.test.ts alone: 19 tests in 2 files pass. Logs: tours-v2/lanes/admin/t4_recheck_test.log, t4_recheck_credits_tests.log |
| T5 | `npx vitest run TourModerationPage.test.tsx constants.test.ts validations.test.ts` | PASS | 59 tests in 3 files. Log: tours-v2/lanes/admin/t5r_targeted.log |
| T5 | `npm run typecheck` | PASS | HEAD 0db1794. Log: t5r_typecheck.log |
| T5 | `npm run typecheck:tests` | PASS | Log: t5r_typecheck_tests.log |
| T5 | `npm run lint` | PASS | 0 warnings (--max-warnings=0). Log: t5r_lint.log |
| T5 | `npm test` | PASS | 650 tests in 111 files. Log: t5r_test.log |
| T6 | `npm run typecheck` | PASS | exit 0 at 0db1794; log lanes/admin/t6v_typecheck.log |
| T6 | `npm run typecheck:tests` | PASS | exit 0; log t6v_typecheck_tests.log |
| T6 | `npm run lint` | PASS | 0 warnings (--max-warnings=0); log t6v_lint.log |
| T6 | `npm test` | PASS | 650 tests in 111 files; navConfig.test.ts 5, TourCreditsPage.test.tsx 16, CountUpUpdate.test.tsx 1 also pass in a verbose run; logs t6v_test.log, t6v_t6_files.log |
| T6 | `npx playwright test tests/browser/tours.spec.ts` | PASS | 7 passed (dark and light at 1280 and 390 px, link flow, motion-on, agent access denied); log t6v_tours_spec.log |
| T6 | `npm run test:browser` | PASS | 35 passed (28 baseline + 7). Only known console messages: 'script tag' React error and 2 'fetchUserProfile failed: 403' lines from portal.spec.ts; log t6v_test_browser.log |
| T7 | `npm run api:sync && npm run api:types` | PASS | HEAD 0db1794. Backend 360ghar-backend d7258b4; docs/openapi.json is unchanged since ce183a2. Log: tours-v2/lanes/admin/t7r_api_sync_types.log |
| T7 | `git diff --exit-code -- openapi/openapi.json src/lib/api/schema.gen.ts` | PASS | Clean (t7r_api_diff.log prints CLEAN). No regenerate commit was necessary. |
| T7 | `npm run typecheck` | PASS | t7r_typecheck.log |
| T7 | `npm run typecheck:tests` | PASS | t7r_typecheck_tests.log |
| T7 | `npm run lint` | PASS | eslint --max-warnings=0, 0 warnings. t7r_lint.log |
| T7 | `npm test` | PASS | 650 tests in 111 files pass (baseline 495 in 100). t7r_test.log |
| T7 | `npm run build` | PASS | t7r_build.log |
| T7 | `npx playwright test tests/browser/tours.spec.ts` | PASS | 7 pass. The log has only the known 'Encountered a script tag' React console error. t7r_tours_spec.log |
| T7 | `npm run test:browser` | PASS | 35 pass (baseline 28 + 7). The log has only the known script-tag error and 2 '[auth] fetchUserProfile failed: 403' lines from portal.spec.ts. t7r_test_browser.log; order and times in t7r_summary.log |
| Fix | `npm run api:sync && npm run api:types` | PASS | At HEAD 4b39daa. git diff --stat on openapi/openapi.json and src/lib/api/schema.gen.ts is clean. Backend 360ghar-backend HEAD is d7258b4, and its docs/openapi.json is unchanged since ce183a2. |
| Fix | `npm run typecheck` | PASS | At HEAD 4b39daa. |
| Fix | `npm run lint` | PASS | At HEAD 4b39daa, 0 warnings (--max-warnings=0). |
| Fix | `npm test` | PASS | At HEAD 4b39daa: 683 tests in 111 files. Before these fixes: 650 tests. |
| Fix | `npm run build` | PASS | At HEAD 4b39daa. |
| Fix | `npm run typecheck:tests (extra; pre-commit hook check, D12)` | PASS | At HEAD 4b39daa. |
| Fix | `npx playwright test tests/browser/tours.spec.ts (extra)` | PASS | At HEAD 4b39daa: 7 tests. The spec now also checks that the by-id form shows on the moderation page. |
| Fix | `npm run test:browser (extra)` | PASS | At HEAD 4b39daa: 35 tests. Only the known console messages were logged: the React script-tag error, the THREE.Clock warning and the portal.spec fetchUserProfile 403 lines. |

**NOT-RUN:**

- T1: npm run build: end-of-lane gate (T7)
- T1: npm run test:browser: end-of-lane gate (T7)
- T2: npm run build and the browser spec: these are end-of-lane gates (T6, T7).
- T2: Calls to a live backend: hosted calls are not allowed. The tests use a stubbed fetch.
- T3: Live check of the jobs page against a running backend admin API. Not run because the unit tests mock the RTK Query hooks and no backend runs for this lane.
- T3: Route and browser check of /tours/jobs. Not run because T6 owns it (tests/browser/tours.spec.ts).
- T4: npm run api:sync && npm run api:types: these are end-of-lane fullGates, not T4 gates. api:sync can change generated files.
- T4: npm run build: this is an end-of-lane fullGate, not a T4 gate.
- T4: Live check against a real backend with an admin account: no live backend in this task.
- T5: npm run build, npm run api:sync && npm run api:types, and the Playwright specs: these are end-of-lane gates (fullGates), not T5 gates. They were not run again in this task.
- T5: Moderation pages against a live backend with a real admin account: no local backend with admin data in this lane, and hosted calls are not allowed.
- T5: Preview of a flagged or rejected tour: the backend has no admin read path (gap G3).
- T6: Pages against a live backend with a real admin account: no local backend with admin data and Supabase auth in this lane; hosted calls are not allowed.
- T6: Review of the screenshots by a person: artifacts/screenshots/tours-*.png are written (git-ignored), but no person has looked at them.
- T7: Pages against a live backend with a real admin account: there is no local backend with admin data and Supabase auth, and hosted calls are not allowed. Request-shape tests and the mocked browser spec cover the pages.
- T7: Visual review of the dark and light theme screenshots by a person (artifacts/screenshots/tours-*.png, git-ignored).
- T7: Preview of a flagged or rejected tour: the backend has no admin read path (G3). The card shows a disabled control with the reason.
- T7: Real GPU seconds and GPU cost values: GPU jobs fail with not_implemented in P0. The tests use fixture numbers and null.
- T7: Full credit ledger history: there is no list endpoint (G1).
- T7: GitHub CI run: this build has no push.
- Fix: The pages and the new by-id moderation form against a live backend with a real admin account. Reason: this lane has no local backend with admin data and Supabase auth, and hosted calls are not allowed. Covered by mocked unit tests and the mocked Playwright spec.
- Fix: The 500 on GET /admin/tours/jobs?user_id=9876543210. Reason: this lane did not run a backend. The reviewer reproduced the DataError with a SQLAlchemy probe. This lane confirmed the cause from source: ai_jobs.user_id and tour_entitlements.user_id are INTEGER.
- Fix: Review of the screenshots in artifacts/screenshots/ by a person. I looked at the moderation screenshots at 1280 px and 390 px (dark): no overflow, and the form stacks on mobile. A person must still approve the design.
- Fix: GitHub CI. Reason: no push in this build.

### Tours v2 P0: orchestrator reruns (2026-12-18 to 2026-12-21)

The orchestrator ran these checks itself after the lanes finished. They are newer than the lane tables above. Where a lane table shows FAIL for `flutter build apk --debug`, this table supersedes it: `eb2f129` fixed TD-026.

| Repo | At commit | Command | Result | Detail |
|---|---|---|---|---|
| 360ghar-backend | `d7258b4` | `backend_gates.sh lint` | PASS | ruff: all checks passed |
| 360ghar-backend | `d7258b4` | `backend_gates.sh types` (fresh mypy cache) | FAIL (pre-existing) | 13 errors in 7 files: redis.py 5, jwt_verification.py 1, openapi.py 1, mcp/apps_sdk.py 2, mcp/auth_provider.py 2, tour_ai/panorama.py 1, tour_ai/stitch.py 1. Same list as the P0 baseline (S2 in the WS0 plan). P0 adds no mypy error. |
| 360ghar-backend | `d7258b4` | `backend_gates.sh drift` | PASS | models match the database (1 allowlisted difference, pre-existing) |
| 360ghar-backend | `d7258b4` | `backend_gates.sh tests` (full suite, `test_db_review`) | PASS | 5928 passed, 10 skipped (baseline at `21079e5`: 5395 passed, 2 skipped) |
| 360ghar-backend | `d7258b4` | `TOURS_S3_TEST_ENDPOINT=http://127.0.0.1:59000 … tests tests/integration/r2 -m integration` | PASS | 8 passed against local moto. These are 8 of the 10 skips in the full run. |
| 360ghar-backend | `d7258b4` | `workers/gpu`: `uv run --frozen python -m pytest` | PASS | 64 passed |
| 360ghar-backend | `d7258b4` | `generate_openapi.py` then `git diff --exit-code docs/openapi.json` | PASS | no diff |
| 360ghar-backend | `d7258b4` | `validate_docs_contracts.py` | PASS | |
| 360-tours `mobile/` | `eb2f129` | `flutter build apk --debug` | PASS | TD-026 fixed: `compileSdk = maxOf(flutter.compileSdkVersion, 37)`; targetSdk not changed |
| 360-tours `mobile/` | `eb2f129` | `flutter analyze`; `flutter test` | PASS | no issues; 798 passed, 3 skipped (PERF-only) |
| 360-tours `mobile/` | `eb2f129` | `pano_capture`: `flutter analyze`; `flutter test` | PASS | no issues; 8 passed |
| 360-tours `mobile/` | `eb2f129` | `check_docs_harness.sh`; `check_architecture.dart` | PASS | pre-existing soft-limit warnings only |
| 360-tours `mobile/` | `eb2f129` | `flutter build ios --simulator --debug`; `flutter build ios --debug --no-codesign` | PASS | |
| 360-tours `web/` | `99107d8` | `npm run api:sync && npm run api:types`, then `type-check`, `lint`, `test:run`, `build` | PASS | 821 tests. The sync added 10 AI job types; `JOB_TYPE_LABELS` in `AIJobStatus.tsx` now names them. |
| 360-vr | `f85604d` | `api:sync && api:types`, then `type-check`, `npm test`, `build` | PASS | 112 tests |
| 360ghar-web-ui | `54b6d1d` | `pnpm api:sync && pnpm api:types`, then `lint`, `typecheck`, `test`, `build` | PASS | 1307 passed, 1 skipped |
| 360-ghar-app | `468dcb0` | `flutter analyze`; `flutter test` (fvm 3.44.6) | PASS | no issues; 3856 passed |
| 360ghar-admin-dashboard | `54ff5df` | `typecheck`, `lint`, `test`, `build` | PASS | 683 tests in 111 files; OpenAPI copy equals the backend copy |

Open item found in P0 and moved to P1 (backend): `GET /admin/tours/jobs?user_id=9876543210` returns 500 (DataError: `ai_jobs.user_id` and `tour_entitlements.user_id` are INTEGER). The admin form now limits the input; the backend must answer 422.

### Customer attribution

The web landing-label and referrer tests passed. The mobile deep-link and campaign suites passed 50 cases, covering account changes, repeated sessions and warm links. Static analysis passed on changed mobile files using the local Flutter toolchain. Live release-mode submission and signed-in device sessions still need validation against a migrated environment.

## Tours v2 P1 — orchestrator reruns, 2026-12-23

This is a draft checkpoint. Complete the remaining gates before release.
The [handoff](TOURS_V2_HANDOFF.md) records the next steps and device checks.

| Scope | Observed result |
| --- | --- |
| Backend | 53 tests passed after the main merge. The plan revision check then passed 13 API and 25 OpenAPI tests. Docs validation passed. The full 6,373-test run started at the earlier merge commit. Do not count it as verification of the later guard. |
| Contract | All four JSON and TypeScript copies match the regenerated API. The optional plan query parameter adds no mobile model. |
| Tours web | At `a3c2ddb`, type check, lint, build and 33 focused tests passed. Chromium passed 46 checks after integration and 18 after review. A full run started before the upload fix reported 941 passes and one failure. It sent a second key on reselect. The corrected suite retained the first key. The fresh full run passed all 944 tests in 96 files. |
| Tours mobile | Analysis passed after the merge. The earlier full suite passed 1,176 with three opt-in skips. After the review changes, 137 contract, embed and guided save tests passed. Docs and architecture passed with 11 soft size warnings. |
| VR | Type check, 145 tests and build passed with the updated contract. |
| Admin | Lint, type checks and build passed. Four property dialog tests timed out at five seconds. All 215 selected tests passed on retry. The integrated CI suite passed before the last generated schema update. |
| Website | Lint and type check passed. The API origin override changed a mocked URL. With the default origin, 1,353 tests passed and one skipped. A canceled prerender request passed on a fresh build. |
| Main app | Analysis and 450 targeted tests passed. One local account deletion case left a pending timer under load. It passed five isolated reruns and CI. Keep the full local run separate from CI. |

NOT-RUN by engineering in this Linux environment: APK and Kotlin checks
require authorized Android SDK components. Both iOS builds require Xcode.
The owner supplies devices, real properties and service access. No live
media or AI providers were used. Production preview failed before reading
the ledger. No migrations ran.

### Public tour viewer on narrow screens

The Chromium public viewer test checks that the tour heading remains visible and the scene label and thumbnail strip sit outside the panorama at 320, 360 and 374 CSS pixels. It verifies top-left branding and opens the information hotspot using a mocked two-scene tour. The landscape case checks that the viewer fits at 640 × 320.

## Tours v2 Phases 2 to 5 — orchestrator reruns, 2026-12-23

This checkpoint covers six draft branches. Each row records its own run. Counts overlap and must not be added. The production checks and device tests below are separate.

| Area | Evidence observed locally |
| --- | --- |
| Backend contracts | The OpenAPI generator and docs contract check passed. All four client copies match byte for byte. The 353 paths keep every previous path. A first contract run found streaming responses declared as generic responses. All four response-model and 13 publication tests then passed. The optional plan retry headers did not add paths. |
| Backend execution | Ruff passed. A fresh mypy cache caught a nullable clock result. The corrected run passed. The 224-test selection includes provider fakes, pricing, models and signed retry dispatch. A separate 42-test run includes 28 GPU queue checks, 10 local Moto checks and four co-view checks. The 41-test rerun also covers substitution of an equal-length source object, stale evidence and the route baseline. |
| GPU package | 106 passed after correcting a local HTTP proxy bypass entry that contained a bracketed IPv6 address. These are CPU and fixture tests. The fake Modal API verifies request binding and paid retry reservations separately. |
| Web | Type checking, lint, build and all 981 tests passed in the integration run. The merge of the narrow viewer and the later plan retry changes also received focused checks. Browser checks covered the 320 px layout, a guest joining a host, and actual Spark decoding before the download finished. Browser sockets were simulated. Redis protocol checks ran separately on loopback. |
| Capture | Local analysis, 1,199 tests with three opt-in skips, 11 plugin tests, the docs harness and architecture checks passed. The architecture check reported 11 soft warnings. Follow-up checks cover owner changes and resuming a private world import. |
| VR | Type checking, 161 tests, the production build and a Wrangler dry run passed. A synthetic 32,768-point SOG showed a 4,096-point preview after 70,844 bytes. The combined file used 334,574 bytes instead of 263,769 bytes. No headset frame rate was measured. |
| Admin | Both type checks, lint, build and 727 tests passed. The default commit hook also passed all 727. Tests cover the cached read that supplied a grant, approval revisions, revoked access and private media errors. |
| Website | Lint, types, 1,357 tests with one skip and the Astro build passed. The local prerender server needed a proxy bypass on localhost. A Chromium fixture mounted the listing gallery at 375 px and 1,280 px and checked delayed loading, sandboxing and absent media. |
| Main app | Analysis and all 258 API contract tests passed after synchronizing the MCP catalog, operation list, requests and progress text. The gallery tests use a fake image cache. |

### Scope of verification

The local Docker migration check matched the models with the existing allowlist. A read-only HTTPS comparison of the approved project migration ledger found 82 recorded versions and two pending SQL files out of 84. Both `20261217000200_tour_request_keys.sql` and `20261218000000_tour_publication.sql` need a new preview before merge. No migration ran on the hosted project.

The synthetic five-room Blender fixture produced preview panoramas, depth maps and a Draco GLB. The video preparation checks covered 58 phone frames and five 360 images expanded to 30 views. The synthetic export test used 8,192 points. These do not measure reconstruction accuracy on a real flat. The 111 seed floor plans and reviewed reference labels are absent. No score is available. The checked-out backend also lacks private seed JSON for five seed-shape cases.

NOT-RUN on this Linux host or without separate authorization are iOS builds, device work, headset performance, 8K GPU rendering, paid training and the 60-minute and USD 3 cost check. Native Android builds require the licensed SDK. No live provider, hosted object-store, domain, signing, store or release operation is part of this evidence. The Android allowlist is empty. Inspection of released evidence does not replace Google consent or trusted device verification.

### Follow-up checks on the integrated drafts

- A local PostgreSQL test published two tours, selected the first, then unpublished both in sequence. The property endpoint and public media were checked after each operation. Chromium rendered the six property responses through the website gallery at 375 and 1,280 px. The listing showed the selected tour, its fallback and finally no tour. The test used in-memory storage and a controlled moderation result.
- All 41 construction and queue cases passed together after the Atlas fixture supplied the newly required delivery host. The checks include a room directly ahead, the return door, an ARKit coordinate conversion and two video scenes with different headings. A fresh backend type check, lint, OpenAPI, documentation contract and 106 worker tests passed after registering the host service. A local Blender build without OpenImageDenoise rendered a 1,024 px probe after the compatibility fix.
- Chromium read all five 16-bit depth maps from the corrected Blender preview. Each room measured 1.500 m to the ceiling and 1.488 m to the finished floor. The corridor measured 0.930 m to either partition. The four rays through its doors cleared the openings. Open sky had no measurement. This verifies the fixture and does not establish real-property accuracy.
- Web passed 997 tests. Ten browser checks included the guest view, building entry, current alternatives, the embed SDK and scene overrides. The separate hostname Worker passed three tests and a Wrangler dry run. The installed Workers runtime rejected the original redirect setting. With manual redirects, Miniflare passed the authorized and denied paths using a local upstream and the same style hash as the API. Production hostname setup is still a separate step.
- The updated capture app passed 1,216 tests with three performance skips. The plugin passed 11 tests. The correction to feature-prefixed translations is included. The checkout already uses Flutter 3.50.4. Native camera, LiDAR and ARCore checks still require devices.
- Admin Chromium passed 39 of 40 cases in a full local run. The credit test matched both a ledger filter and a text field. The corrected case passed on rerun, including the media inspection, disabled approval control and release revision. The latest main app draft passed the hosted iOS configuration check after GitHub initially cancelled it for runner capacity. This is separate from signing and device evidence.

### Orchestrator reruns for tracked walks and publication

- The capture app passed analysis and 1,218 tests. Three opt-in performance tests were skipped. The app now checks motion before a paid upload. A user can export just the local video when the walk is too limited. The hardware camera, share sheet and a full-length recording still need device tests.
- The worker passed 113 tests. All 18 related backend tests passed. FFmpeg preserved the actual frame times at 15 fps and did not fill gaps with duplicate frames. The worker uses those times to match recorded phone poses to images.
- On CPU, default COLMAP registered only 2 of 58 frames from the noisy synthetic apartment clip. The worker rejected inadequate coverage. A second clip followed the same path with more visible texture. With a timed phone track, the worker verified all 58 frames against image matches, triangulated 2,580 landmarks and selected 10 keyframes. Pose data supplied the scale. The privacy filter also blurred some empty surfaces. These checks stopped before CUDA training.
- The hosted admin workflow passed after the browser test corrections. The main app iOS configuration rerun passed. No production migration or deployment ran.

### Orchestrator reruns after integration review

- The main app passed a clean run of 3,684 tests with one skip under Flutter 3.44.6. The capture app passed 1,221 tests with three opt-in skips. An independent rerun of all 19 recovery, motion and world input tests also passed. A retry after the local wait limit now polls the same server receipt. A completed or failed build takes priority over a local timeout.
- In Chromium the web, admin and VR model loaders each drew all three test assets on a 480 × 320 canvas. These were the five-room Draco GLB, an independent 8,192-point SPZ and an independent 32,768-point SOG. The check measured the visible canvas. Reading the renderer's active buffer directly was unreliable during asynchronous sorting. The test used software WebGL. It did not enter a headset session.
- With north at 37° and initial heading at 25°, the minimap turned to 137° after a 112° change of view. North stayed fixed. The real depth map gave an estimated height of 2.99 m.
- The Atlas and construction checks passed all 46 tests. Independent SPZ checks accepted complete version 3 and 4 samples and rejected every truncated prefix of the small samples. The backend accepted the same 8,192-point file that the three viewers displayed. No external service was contacted. The paid account still needs to confirm the 500,000-splat target and transient output cleanup.
- The worker passed 113 tests with NumPy present. In the smaller worker environment, 111 passed and two timing checks skipped because NumPy was missing. Ruff, a new mypy cache targeting Python 3.12, the documentation and OpenAPI checks and byte comparisons of all four generated copies passed.
- The worker rendered one synthetic 5 m by 4 m living room at 8,192 × 4,096, with 24 Cycles samples on CPU. The render took 1 h 5 min 46 s. The test produced a 4,096 × 2,048 web image, a Draco GLB and the bounded 2,048 × 1,024 depth map. In Chromium the web reader measured 1.500 m up, 1.488 m down, 1.930 m forward and 2.430 m left. The window returned no surface. This does not establish GPU performance or cost.
- The stable Tours web run passed 1,009 tests in 109 files. Type checks, lint and the production build passed. Chromium passed 14 editor and navigation tests. An independent rerun of the eight changed test files passed 49 cases. These cover sharing restrictions, link withdrawal, unlisted tours and plan estimates without walls.
- The local contract, worker and top-level backend rerun passed 692 cases and skipped two. Five seed-shape tests still failed with FileNotFoundError because the ignored seed JSON files are absent. These files are separate from the 111 labelled property folders needed for evaluation.

## Walkthrough review · 23 December 2026

- The previous orbit-only model view did not establish first-person navigation. The Three.js floor renderer passed 13 focused unit and component checks. A software-rendered Chromium harness passed 28 checks across desktop and phone-sized surfaces. It exercised collision at a closed door, opening it, crossing with keyboard and touch, live map position, room choice, move cancellation, furniture rotation, placement and deletion. A separate Spark probe used a real 32,768-point synthetic SOG. It checked keyboard movement, touch, drag and return to orbit.
- The public release check used an isolated local PostgreSQL database, an in-process FastAPI application, synthetic identities and test storage. The exercised control video has 58 timed views. One calibrated run produced 3,292 triangulated points and ten selected cameras. The release check passed 34 HTTP assertions including stale save, stale confirmation, stale moderation, withdrawal and republication. These tests injected synthetic media and a simulated GPU completion. They did not train a scene on a GPU.
- One floor estimate followed cabinetry 0.76 m inside the known wall. A denser control run fitted the wall axes within 0.08 m. This spread is a reason to review every proposed layout. Neither result measures accuracy in a real property. A person must confirm RoomPlan imports as well.
- Playwright ran against the production web build with mocked account and API responses. Eight editor cases and five walkthrough cases passed after separating the room selector from the map buttons and allowing time for software rendering. The walkthrough cases covered edit and confirmation, public and embedded controls, stale writes, consent to withdraw a live layout, a local layout file and the contour-only fallback. The CLI accepted the 13-item example and rejected a sofa outside the room.
- Flutter passed 1,244 app tests and skipped three optional performance tests. The plugin passed 11 tests. Analysis, documentation and architecture checks passed. The architecture check reported 11 existing file length warnings. Timed FFmpeg tests used a synthetic H.264 clip with gaps and frame reordering. The valid sidecar matched and the shifted sidecar failed.
- NOT-RUN on physical iPhone Pro, Android or Quest. Native recording, tracking drift, iOS WebView performance, store signing, hosted media delivery, GPU cost and latency remain unverified. Claude Code was unavailable. The local exchange and validator were tested independently. No live deployment or customer data was used.

### Walkthrough review · orchestrator reruns

- The final web rerun passed type checks, lint, the production build and all 1,054 tests in 113 files. V8 reported 60.48% lines, 77.03% branches and 58.32% functions. A Chromium production build passed all 24 public-viewer and eight editor cases. Under competing software renderers, the long walkthrough case timed out at different points. Serializing the rendering checks and reducing the test browser's pixel density yielded six passes in 2.2 minutes with the original per-test timeouts. Separate wrong-account, reconnect and OAuth cancellation checks passed. Password recovery and registration now preserve the signed-out editor handoff.
- The sanitized second release from the isolated API test opened in the view and embed routes at desktop and 375-pixel widths. Local images stood in for live downloads. Phone controls cleared the scene strip and panorama bar. Using the production collision functions, all five doors stopped a closed traversal, opened, allowed crossing and closed again from both sides. The ten directions passed on the original demonstration, published projection and local furniture edit. Some positions require stepping clear of the swing.
- After adding Files import for untracked QuickTime, the capture app passed 1,249 tests with three optional performance skips. Its plugin passed 11 tests. Analysis, architecture and docs passed. Separate HEVC and H.264 QuickTime inputs with a 90° display matrix decoded upright. The API test used local fake storage for single and multipart uploads. A sample produced an empty first COLMAP component and a second with 16 registered frames and 1,165 points. The corrected worker selected the usable component. Neither successful registration nor a simulated worker completion establishes accurate measurements.
- The backend passed Ruff, fresh-cache mypy, documentation and contract checks, 123 worker tests and 90 selected service, queue and API cases. Regenerating OpenAPI left no tracked drift. Four client copies matched byte for byte. The supplementary run still encountered five missing ignored seed files. All ten R2 integration cases passed after the local emulator was restarted. No hosted storage was used.
- The VR viewer passed type checks, 161 tests, a production build and a deploy dry run. Admin passed both type checks, lint, 728 tests and a build. The listing website passed 1,364 tests with one skip, type checks, lint and build. The independent listing and gallery rerun passed 122 cases. The main app passed analysis and 395 focused tests including links, guest access, WebView return and contract checks. The separate full run and hosted jobs are tracked in the review handoff.

## Three.js interiors · 23 December 2026 · orchestrator reruns

- The updated web viewer passed type checking, lint, a production build and 1,068 tests in 118 files. V8 reported 62.80% line coverage, 77.91% branch coverage and 59.61% function coverage. The local coverage run allowed 30 seconds for each test and hook, with up to two workers. Three new controller tests initially failed in jsdom because the global abort signal came from Node. The test now uses a DOM signal. All 27 focused walkthrough cases passed, including all three controller regressions.
- A valid chair placement at the standing position used to trap the camera. A second update during a door swing let a moving door cross a chair. After the correction, both cases retained a free standing position and clear door geometry. An unrelated edit preserved the viewer's position and heading.
- On a synthetic floor, the geometry checks covered 1,344 combinations of item size and headroom. All 80 centre-panel picks found the expected hinges. A placement check detected an intersection between a cabinet and curtains. The curtains and rail now leave the draw list when obstructed and return after the cabinet moves. Repeated placement changes also check rugs against partitions and concave room edges.
- The 18 local CC0 maps total 1,681,816 bytes. A Chromium software WebGL check decoded all 18 without any network request. A separate lifecycle check applied 320 placement changes across eight edit cycles between two draws. The initial and restored renderer counts agreed at 81 geometries and 25 textures. This measures retained objects. It does not establish device memory or frame rate.
- The first production browser rerun passed seven walkthrough cases in 2.9 minutes. A separate check of the corrected engine used the shared viewer at desktop and phone widths. Chromium touch events opened a door, crossed the threshold, turned, selected Room 4 on the map, rotated the bed to 195° and saved the layout. A separate lighting study added four illustrative windows for rendering. The original and study exports were byte-identical after the same edit. Both preserved five original doors, zero windows and 13 furniture records.
- The plan is labelled as an artist’s impression. The illustrative light, surfaces, hardware and staging do not establish the appearance of a real property. No physical phone, real property footage, GPU training, hosted media or Claude Code session was used for these checks.
- The seven browser cases passed again on the rebuilt site in 4.5 minutes, including the camera and door corrections. A separate short landscape test reproduced a door control covering the lower part of the map in a 667 × 216 viewer. The regression failed before the style change and passed after it. A separate touch run selected both lower rooms on a 667 × 320 surface. The room controls and map stayed clear in all seven tested phone sizes. With floating-point render targets disabled, the software renderer opened and closed the door without a graphics error. With WebGL disabled, the viewer showed the 2D label and allowed a chair rotation.

### Building view, unit copies and material review — orchestrator reruns

- The combined web run passed 123 tests in 16 files. It covered the owner, public and embedded routes, the plan editor, tracing, copy recovery and placement. Production build, type checks, formatting and lint passed. The Vite bundle size warning remains.
- An independent geometry check reflected an asymmetric room, two doors, a diagonal window and three rotated items. All four emitted plans passed the backend schema and geometry checks. Three retry and boundary tests failed before the corrections. The 18 unit-copy tests passed after them.
- An isolated production browser test with synthetic responses exercised project selection, zoning and local tracing on desktop and touch. The uploaded request contained the pin, floors and outline. It omitted the drawing. The form requires a fresh review after failure or cancellation. No live project data or Overpass request was used.
- The building regression tests cover floor selection, direction, pin range, concave outlines, height and portrait framing. The first portrait view cropped the tower. The revised camera sizes its view from both axes. The storey lines and shadows are schematic.
- A ray test measured an air gap of up to 41.74 mm above the duvet. After the correction the top hem stayed 6.0–6.7 mm above the fabric. The two furniture tests passed. This is a procedural room. Physical materials, floor alignment, scale, tracking quality and headset performance need a consented site and target devices.
- The revised building camera passed all six placement tests. My production browser replay loaded the worker's synthetic building GLB on the public and embed routes at desktop and 375-pixel widths. All four runs opened the stand-in exterior, returned to the highlighted unit, opened the door and returned to the panorama. The setup blocked external fonts and used local media. This does not test a real drone scan or native WebView.
- After the locality update on main I checked all 356 OpenAPI paths against the merged backend specification. All four JSON copies and generated TypeScript files matched. The three compact and full listing requests kept their distinct tour projections. On the integrated backend 34 listing and cache cases passed. Two video cases reproduced stale bearings after a position change. The 44-case rerun passed, including checks for manual markers and plan doorways.
- All eight production browser walkthrough cases passed in two minutes with one worker. A previous run during concurrent software rendering timed out on the third case. The new run used the same test limits. The full web suite also found a path parameter missing from the API route scan. After switching to a template URL the 94 route and building cases passed. Web type checks, lint, production build and 1,112 tests in 121 files passed with the synced contract. The local coverage run used two workers and 30-second test and hook limits.

### 2026-12-23 — Illustrated tours and review follow-up

- The web review run passed 68 focused tests, type checks, lint and the
  production build with four guide pages prerendered. Chromium passed the
  21 browser cases and setup against the local production build. The
  login setup used an empty state. It did not log in to a real account.
  A separate replay used anonymous listing responses with real public
  drawings and local illustrations at 1440, 390 and 320 pixels. It opened
  the model, overhead view, walkthrough, living room and all three story
  chapters. Each view fit the viewport width.
- A valid explicit view opens even for a signed-in visitor. The root URL
  without a view still redirects that visitor to the dashboard. The tour
  return link keeps a known view name through room changes.
- The page now offers Model, Inside and Open House. Check each mode via
  `?view=` and local preference. The two featured properties are Godrej
  Air (114, 10 modeled spaces) and M3M Escala (96, 14). The illustrations
  use existing listing drawings and estimated furnishings. Confirm the
  original plan link and anonymous listing checks. Real iPhone recording,
  pose and photograph comparison remains NOT-RUN.
- The web review fixes cover private floor plan uploads, authenticated
  media and offline behavior, a 32 MiB private clip preview limit,
  marker-drag click suppression, provenance, analytics and preserving
  request keys when retrying chargeable work.
- The floor plan editor stayed mounted through three account changes in
  Vitest. A late upload result left the new upload active, and a delayed
  delete confirmation could no longer restore the previous account's draft.
  All 66 focused tests passed with mocked transfers.
- Both Flutter analyzers passed. The capture plugin passed 12 tests.
  The mobile docs harness and architecture check passed with 12 soft
  file-length warnings. A standalone Kotlin/JUnit test passed for
  exclusive output ownership and rollback after preview failure.
  `flutter build apk --debug --no-pub` could not start because the
  Android SDK is missing. The Linux host cannot build iOS or exercise
  camera hardware. No production upload or paid processing was run.

### Owner release checks

The publicTour and TourViewPage tests passed (14 cases), including a legacy published record with no playable media release.
