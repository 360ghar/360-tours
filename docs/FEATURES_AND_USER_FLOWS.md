# 360-tours — Features & User Flows

> **Tours v2 P0 (2026-12-16 to 2026-12-21):** web capture is retired:
> `/tours/capture` is now a hand-off page to the phone app. The public viewer
> has an "Enter VR" link. The mobile app has guided capture on iPhone (Precise
> or Quick), "Create 360 tour" links, a language setting (English, Hindi) and
> account deletion. The check results are in `docs/VERIFICATION_LOG.md`
> ("Tours v2 P0: …"). No device run was done in P0. Statements below about
> camera, ARKit, deep-link or headset behaviour come from code reading and
> unit tests only (device NOT-RUN).

> **Working-tree status (2026-08-01):** the 90-file refactor (tour editor
> persistence rework, auth hardening, mobile reliability) landed after this
> doc's last full sync. A re-verification pass is recorded in
> `docs/VERIFICATION_LOG.md` ("Status update — 2026-08-01"); several `Known gap`
> lines below are stale and marked there as FIXED. Re-verify against the code
> before acting on any gap line listed in that status table.

Canonical, code-derived inventory of every feature and user flow in the monorepo, written as user stories with expected behavior and acceptance criteria. This is the contract for verification and quality work: expected behavior comes from reading the code, and `docs/VERIFICATION_LOG.md` records which stories have been verified and what errors were found.

- **Web App — 360 Viewer** (`web/`): the React SPA — landing/auth, dashboard, tour creation (upload/AI, plus a "Capture with the app" hand-off page), tour editor (scenes, hotspots, settings, branding, floor plans), public viewing (with an "Enter VR" link to the 360-vr app), embed/share, analytics, media library.
- **Mobile App — 360 Tours** (`mobile/`): the Flutter client — guided capture (iPhone: Precise or Quick guided capture with an on-device preview stitch; Android and other phones: the legacy 16-shot capture), on-device stitching, persistent upload queue, publish/share, in-app viewer, rooms/hotspots, LiDAR, floor plans (read + AI-generated schematic), analytics, "Create 360 tour" deep links, English/Hindi, account deletion.

Each section documents its route/screen inventory, then every feature as a user story with a numbered flow, expected behavior, and acceptance criteria derived from the code. A `**Known gap:**` line flags places where behavior differs from intent (with file:line evidence) — those feed the verification-and-fix pass.
# Web App — 360 Viewer: Features & User Flows

**360 Viewer** is the web app of the 360Ghar monorepo: a React 19 + TypeScript SPA (Vite 8) for creating, editing, publishing, and viewing 360° virtual property tours, backed by the shared FastAPI backend (`/api/v1`) with Supabase auth. Rendering uses `@photo-sphere-viewer` (markers/gyroscope/stereo plugins); server state is TanStack Query, client state is Zustand. Any signed-in 360Ghar user can create tours, while public viewers (buyers/tenants) consume published tours via `/view/:id`, and `/embed/:id` — the same routes the Flutter mobile app loads in its WebView (byte-parity contract with `mobile/`).

**How to read this doc:** the route inventory maps every registered route to its page file; each feature below is written as a user story with a concrete numbered flow, expected behavior, and testable acceptance criteria, all derived from the code. A `**Known gap:**` line at the end of a feature flags places where the code behaves differently from intent (each carries file:line evidence); those are inputs for a later verification-and-fix pass, not fixes made here. API endpoints are named as `<METHOD /path>`; all paths are relative to the API base (`/api/v1`).

## Page / Route Inventory

| Route | Page file | Purpose (one line) | Visibility |
|---|---|---|---|
| `/` | `src/pages/HomePage.tsx` | Three landing views, illustrated tours, sample, creation options and pricing. Signed-in visitors go to `/dashboard`. | public |
| `/showcase/:propertyId` | `src/pages/ShowcasePage.tsx` | Illustrated panoramas, a 3D walkthrough and the source drawing for a current matching listing | public |
| `/login` | `src/pages/auth/LoginPage.tsx` | Sign in via phone/email (password or OTP) or Google | public |
| `/register` | `src/pages/auth/RegisterPage.tsx` | Create account (identifier + name + OTP + set password) | public |
| `/forgot-password` | `src/pages/auth/ForgotPasswordPage.tsx` | Reset password via OTP (phone/email) | public |
| `/auth/callback` | `src/pages/auth/AuthCallbackPage.tsx` | Google OAuth code exchange, then redirect; no chrome | public |
| `/dashboard` | `src/pages/dashboard/DashboardPage.tsx` | Overview: stats cards, storage bar, weekly views chart, recent tours | protected |
| `/tours` | `src/pages/tours/ToursPage.tsx` | Tour list: search, status filter, grid/list, cursor pagination, row actions | protected |
| `/tours/create` | `src/pages/tours/TourCreatePage.tsx` | Choose capture, panorama upload, AI, video, plan or building. Capture passes on a valid `?property_id=`. Drafts can link to the property. | protected |
| `/tours/capture` | `src/pages/tours/GuidedCapturePage.tsx` | "Capture with the app": QR code and link that open the 360 Tours phone app (no browser camera); reads `?property_id=` | protected |
| `/tours/capture/:sessionId` | — (loader in `src/lib/router.tsx:276-277`) | Legacy link of the removed web capture; redirects to `/tours/capture` | redirect |
| `/tours/:id/edit` | `src/pages/tours/TourEditPage.tsx` | Tour editor: scenes, hotspots, settings, branding, floor plans, AI, publish | protected |
| `/tours/:id` | `src/pages/tours/TourViewPage.tsx` | Tour detail: viewer preview, stats, scenes grid, share entry point | protected |
| `/tours/:id/analytics` | `src/pages/tours/TourAnalyticsPage.tsx` | Per-tour analytics: date range, charts, heatmap, CSV/JSON export | protected |
| `/media` | `src/pages/media/MediaLibraryPage.tsx` | Media library: browse/search/filter/delete/preview uploaded files | protected |
| `/analytics` | `src/pages/analytics/AnalyticsPage.tsx` | Cross-tour analytics: overview stats, tour selector, comparison table | protected |
| `/profile` | `src/pages/settings/ProfilePage.tsx` | Profile: photo upload, name/phone, account status | protected |
| `/settings` | `src/pages/settings/SettingsPage.tsx` | Settings: theme, notifications, change password, account deletion note | protected |
| `/view/:id` | `src/pages/PublicTourPage.tsx` | Public tour viewer (separate title and thumbnail rows on narrow screens, the shareable URL; SEO meta + analytics; "Enter VR" link on WebXR headsets) | public |
| `/embed/:id` | `src/pages/EmbedTourPage.tsx` | Chromeless embeddable viewer with parent-window `postMessage` protocol | public |
| `/local/:propertyId` | `src/pages/LocalTourPage.tsx` | Dev-only harness rendering `seed_properties/<id>/tour.json` from a local copy of the seed folder (`?calibrate=1` for position readout) | dev-only |
| `*` | `src/pages/NotFoundPage.tsx` | 404 fallback with Go Home / Go Back | public |

## Public guides and previews

The static web route inventory lives in web/src/content/library.ts and web/src/content/bestPages.ts.

The /guides directory links product, industry, publishing and integration pages. On /360-photo-viewer visitors can preview a JPEG, PNG or WebP locally and use rotation controls. Replacing the photo or leaving the page revokes its object URL. The editor separately accepts panorama originals up to 200 MiB. The Worker allows indexing of published public tours with a scene or playable world. Metadata outages preserve viewer access with noindex. Roll back through Worker versions while keeping the route active.

## Features & User Stories

### 1. Landing & Marketing

#### Landing page and featured homes

The visitor can compare the layout of a home with its original drawing
and decide how to start a tour of their own.

1. Open `/`. `RootRedirect` waits for the session check. A signed-in
   visitor goes to `/dashboard`. An anonymous visitor sees the home page.
2. Choose Model, Inside or Open House. A link with `?view=model`,
   `?view=inside` or `?view=open-house` opens that view for any visitor,
   including a signed-in user. The return link from a tour keeps that
   choice when browser storage is disabled.
   The browser remembers a valid choice locally. Without a choice or
   storage access, the default is Model. Explicit links work without storage.
3. Under **Explore a home**, open an available illustrated tour. When
   neither featured listing can be confirmed, **Open living room demo**
   loads a sample in a dialog on request.
4. Review the creation steps and the five inputs. These are phone
   capture, panoramas, a walkthrough video, a plan and a map or building.
   The steps show the plan, model and phone view of the same apartment.
   Each step links to its example. **Create a tour** opens registration or,
   for a signed-in user, the editor for a new tour.
5. Use the header theme control to switch between system, light and
   dark. Reload the page. The browser retains the choice. In system
   mode the theme follows a change in the device setting.
6. On small screens, open the navigation menu with Enter or Space.
   Use Tab to reach its links. Escape closes the menu and returns focus
   to the button. A section link closes the menu and scrolls to the
   section. Verify the desktop links and the same sections at phone width.
7. Drag the model or use the arrow keys. Select **Top view**, then **3D
   model**. With reduced motion enabled, select each Open House chapter
   by button. With WebGL unavailable, verify the still view and check
   that no rotation controls remain active.

`HomePage.tsx` composes `HeroSection`, `FeaturedTours`, `HowItWorks`,
`FeaturesGrid` and `PricingSection`. Metadata and structured data
describe the site and application.

#### Illustrated property walkthroughs

- `/showcase/114` uses the Godrej Air listing drawing in Sector 85,
  Gurugram. It has 10 modeled spaces.
- `/showcase/96` uses the M3M Escala drawing in Sector 67, Gurugram.
  It has 14 modeled spaces.
- Choose **Living room** or **Bedroom** for the illustrated panoramas.
  In **Walk in 3D**, drag to look, use WASD, arrow keys or touch to
  move, and open doors. Choose **Floor plan** to compare the original
  listing drawing and open it at full size. The listing link returns
  to 360Ghar.
- The illustrated views identify the layout and furnishings as estimates.
  The showcase is read-only. Furniture changes belong in the authenticated
  plan editor. The listing owner’s managed tour remains separate.
- `src/lib/showcase.ts` checks the anonymous listing without credentials,
  redirects or stored HTTP responses. It requires an available listing
  and matching ID, city, locality, title, bedrooms, area, plan and cover.
  A managed tour ID, panorama cover or external tour URL takes precedence
  over the illustration. The detail page rechecks on focus and every
  minute while active.
  An unknown ID, changed source, failed check or withdrawn listing hides
  the tour. Verify both direct links and the landing gallery.

#### Feature: 404 page
- **Pages/Components:** `pages/NotFoundPage.tsx`
- **User flow:** 1. User hits any unregistered path. 2. Router `*` catch-all renders NotFoundPage. 3. "Go Home" navigates to `/`; "Go Back" uses `history.back()` when history exists, else `/`.
- **User story:** "As a visitor, I want a clear fallback when I mistype a URL, so that I can get back to the app."
- **Expected behavior:** Always renders for unknown routes (eagerly loaded, no spinner); both buttons behave as described.
- **Acceptance criteria:**
  - Given an unknown URL, when loaded, then a 404 page with "Go Home" and "Go Back" buttons appears.
  - Given history length > 1, when "Go Back" is clicked, then the previous page loads; otherwise `/` loads.

### 2. Authentication & Account

#### Feature: Sign in (identifier → password or OTP)
- **Pages/Components:** `pages/auth/LoginPage.tsx`, `components/features/GoogleSignInButton.tsx`, `stores/authStore.ts`, `api/auth.ts`, `lib/supabaseAuth.ts`, `lib/lastAuthMethod.ts`, `utils/validation.ts`, `lib/authErrors.ts`
- **User flow:**
  1. User opens `/login` (optionally with `?next=` or router state `from` from `ProtectedRoute`); the identifier step shows Google sign-in, a phone/email channel toggle, and the identifier input. The last-used method is pre-selected from `localStorage` (`360ghar:lastAuthMethod`).
  2. User submits identifier → `POST /auth/identifier-status` (`checkIdentifierStatusSafe`; on network/5xx the flow stops with "identifier status unavailable" instead of falling through).
  3. If the backend says `next_step=password` (or verified+has_password) → password step. `POST`-equivalent Supabase `signInWithPassword` via `authStore.loginWithPassword`, then `GET /users/me` hydrates the user, last-method is recorded (`POST /auth/last-method`, best-effort), and the user is navigated to the safe return path (blocklist guards `/login`, `/register`, `/auth/callback`, `//`).
  4. Otherwise (unverified existing user, or unknown identifier treated as signup) → OTP step: Supabase `requestEmailOtp`/`requestOtp` (`shouldCreateUser: !exists`), user enters the 6-digit code (`useWebOtp` autofill on Android Chrome), `authStore.verifyLoginOtp` establishes the session.
  5. If the account has no password (passwordless/unknown identifier), a mandatory, non-skippable "set password" step runs against the OTP session (`setPasswordAndComplete` → `supabaseAuth.updatePassword`), then `GET /users/me` hydrates the user and the page navigates to the return path. Until the password is saved the person does not count as signed in: Back or any other way out of the page ends that session in this browser only, and a reload or a closed tab ends it at the next page load (`360viewer_password_pending` mark in `localStorage`).
  6. User exits by navigating away; session persists via Supabase (`360ghar:auth-tokens` storage key).
- **User story:** "As a 360Ghar user, I want to sign in with phone/email via password or OTP, so that I can access my tours securely from any device."
- **Expected behavior:**
  - Errors render inline (`role="alert"`) with mapped Supabase messages; OTP resend shows a 30s cooldown.
  - A failed identifier-status call never creates an account or sends an OTP.
  - Resend on a sign-up OTP checks the identifier status again: if an account now exists, the user goes to that account's step (password or OTP) and no sign-up code is sent.
  - Google-callback failures (`/login?error=auth`) render as a banner. The text of the parameter is never shown.
  - Return path is validated (`isSafeReturnPath`) and defaults to `/dashboard`.
- **Acceptance criteria:**
  - Given a verified account with a password, when the correct password is entered, then the user reaches the return path and the header shows their name.
  - Given an unknown identifier, when "Continue" is clicked, then an OTP is sent and login completes only after a set-password step.
  - Given an invalid OTP, when verified, then an inline error appears and the step is not advanced.
  - Given the set-password step, when the user goes back, leaves, reloads or closes the page, then nobody is signed in.
  - Given a 5xx on identifier-status, when continuing, then the user sees the "unavailable" message and no OTP is sent.

#### Feature: Create account (register)
- **Pages/Components:** `pages/auth/RegisterPage.tsx`, `stores/authStore.ts`, `api/auth.ts`
- **User flow:**
  1. User opens `/register`, picks phone or email channel, enters full name + identifier and accepts Terms/Privacy (client checkbox with error state; no server fetch).
  2. "Send verification code" → Supabase `requestEmailOtp`/`requestOtp` with `shouldCreateUser: true` and `data: { full_name }`.
  3. OTP step: user enters code (autofill supported); `verifyEmailOtp`/`verifyOtp` establishes the session.
  4. Set-password step: password + confirmation validated (zod schema, min length), `supabaseAuth.updatePassword` runs on the OTP session, `fetchCurrentUser()` hydrates, then navigation to `/dashboard` (`replace`). Leaving, reloading or closing the page before that ends the session, as on `/login`.
  5. User exits to the app; new account is active immediately.
- **User story:** "As a new 360Ghar user, I want to register with my phone or email, so that I can start creating tours."
- **Expected behavior:**
  - Full name is required; terms checkbox is required; both surface inline errors.
  - Resend OTP has a 30s cooldown and only starts after a confirmed send.
  - Any error keeps the user on the current step.
- **Acceptance criteria:**
  - Given an unverified identifier and valid inputs, when the OTP is verified, then the user sets a password and lands on `/dashboard`.
  - Given the set-password step, when the page is left, reloaded or closed, then nobody is signed in.
  - Given mismatched passwords, when submitting step 3, then an inline error blocks submission.
  - Given an unchecked terms box, when submitting step 1, then an inline terms error appears.
- **Expected behavior (existing account):** the first send and every resend check the identifier status. An existing account gets "An account already exists…" with a sign-in link and no OTP; an unreachable status service sends no OTP.

#### Feature: Password reset (forgot password)
- **Pages/Components:** `pages/auth/ForgotPasswordPage.tsx`, `api/auth.ts`
- **User flow:**
  1. User opens `/forgot-password` (optionally pre-filled from LoginPage route state), picks channel, enters identifier.
  2. `POST /auth/identifier-status` decides existence (network failure → "unavailable" error, no OTP). If the identifier does not exist, an error is shown and the flow stops.
  3. Existing identifier → Supabase `requestOtp`/`requestEmailOtp` (`shouldCreateUser: false`), then the verify step checks the OTP (`verifyOtp`/`verifyEmailOtp`) → reset step.
  4. Reset step: new password + confirmation validated, `supabaseAuth.updatePassword` applied → success screen with "Back to sign in". Leaving, reloading or closing the page before the password is saved ends the session of the code, as on `/login`.
- **User story:** "As a user who forgot their password, I want to reset it with an OTP, so that I can regain access to my account."
- **Expected behavior:** OTP resend with cooldown; errors keep the user on the current step; success screen is a dead-end with a link to `/login`.
- **Acceptance criteria:**
  - Given a valid existing identifier, when OTP is verified, then the user can set a new password and sees the success screen.
  - Given a wrong OTP, when verified, then an inline error appears and the user stays on the verify step.
  - Given the reset step, when the page is left, reloaded or closed, then nobody is signed in.
  - Given an identifier with no account, when OTP is requested, then the flow shows the same neutral notice and the same verify step as an existing identifier, and no OTP is dispatched (enumeration-uniform: the words *and* the screen match).

#### Feature: Google OAuth sign-in & callback
- **Pages/Components:** `pages/auth/LoginPage.tsx`, `pages/auth/RegisterPage.tsx`, `pages/auth/AuthCallbackPage.tsx`, `components/features/GoogleSignInButton.tsx`, `lib/supabaseAuth.ts`
- **User flow:**
  1. User clicks "Continue with Google" on `/login` or `/register`; the return path is stashed in `sessionStorage` (`stashOAuthNext`) and the browser redirects to Google (`signInWithGoogle`).
  2. Google redirects back to `/auth/callback?code=…`; `AuthCallbackPage` (no chrome) calls `authStore.loginWithGoogleCode`: `exchangeCodeForSession`, then `GET /users/me`, then the user goes into the store.
  3. The user gets `setLastAuthMethod('google', …)` + `POST /auth/last-method`, then navigate to the stashed return path (default `/dashboard`). Errors navigate to `/login?error=auth`, with the mapped message in router state. Only an auth error (401/403, rejected code) signs out; a 5xx or network error keeps the session, and a reload restores it.
- **User story:** "As a 360Ghar user, I want to sign in with my Google account, so that I skip password entry and land where I was going."
- **Expected behavior:**
  - `?error=auth` renders a friendly message on the login page.
  - The return path survives the OAuth round trip via sessionStorage.
  - Double-invocation of the callback effect is guarded by a `handledRef` (StrictMode safety).
- **Acceptance criteria:**
  - Given any Google account, when the callback completes, then the user lands on the stashed path with a session.
  - Given a callback without a `code`, when loaded, then the user is redirected to `/login?error=auth`.
- **Known gap:** The return path is consumed at AuthCallbackPage.tsx:38 (`consumeOAuthNext`) inside an effect that depends on a `handledRef` guard to survive React StrictMode double-mounting; the next-path handling is fragile in dev (the stash can be consumed while the effect re-runs).

#### Feature: Session lifecycle & route protection
- **Pages/Components:** `components/features/ProtectedRoute.tsx`, `stores/authStore.ts`, `api/client.ts`, `lib/router.tsx`, `App.tsx`
- **User flow:**
  1. On boot, `AuthInitializer` runs `checkAuth()` (restores Supabase session, subscribes to `onAuthStateChange`, hydrates `GET /users/me`) but the router mounts immediately — public routes must not wait on the session. Only auth-dependent routes gate: `ProtectedRoute` and `RootRedirect` render a `PageLoader` while `isLoading`.
  2. Every protected route is wrapped in `ProtectedRoute`: loading → profile-hydration wait → a retry panel when the session is kept but `GET /users/me` failed (5xx/network) → redirect to `/login` (with `from` state) when unauthenticated → optional role check (`requiredRole`; non-matching non-admin users go to `/dashboard`).
  3. Axios attaches `Authorization: Bearer` to every request. On 401 the interceptor refreshes the token once and retries; if that fails (or the token retry budget is exhausted) it signs out and fires `onAuthExpired`. A 403 `USER_INACTIVE` (deactivated account) does the same without a refresh; any other 403 keeps the session. `App.tsx` answers `onAuthExpired` by clearing the auth store, so `ProtectedRoute` redirects to `/login` (step 2). A public page (`/view/:id`, `/embed/:id`, landing) stays open, and a sign-in page stays on its own error. 429s honor `Retry-After` (max 3) and 5xx/network retry with exponential backoff (max 3); both branches replay **idempotent methods only** and hold **separate** retry budgets.
  4. User clicks Logout in the header menu → `authStore.logout()` → redirect to `/login`.
- **User story:** "As a user, I want my session to be restored, refreshed, and expired cleanly, so that I never see broken data and am never stuck on a dead page."
- **Expected behavior:** 5xx/network failures do **not** sign the user out (only 401/403/SESSION_EXPIRED); retries are capped; expired sessions on a protected page redirect with a return path in router state.
- **Acceptance criteria:**
  - Given an unauthenticated visitor on `/tours`, when the page loads, then they are redirected to `/login` and after signing in return to `/tours`.
  - Given an expired access token on a protected API call, when the request is retried, then one refresh attempt happens before sign-out.
  - Given a 500 on a dashboard call, when the request completes, then the user stays signed in and sees an error state.
  - Given a stored session and an unreachable `GET /users/me`, when a protected page loads, then it offers Retry and keeps the address; Retry opens the page once the server answers.
  - Given a stored session and an unreachable `GET /users/me`, when `/view/:id` or `/embed/:id` loads, then the tour still renders (the router is not gated on the auth bootstrap).
  - Given a stored session that the server refuses (401 with no refresh, or 403 `USER_INACTIVE`), when `/view/:id` or `/embed/:id` loads, then the session ends and the tour stays open.
  - Given a deactivated account, when the Google callback completes, then `/login` shows why the sign-in failed.
  - Given valid credentials and a 5xx from `completeSession`, when login is attempted, then the Supabase session survives and only a transient error is shown.

### 3. Dashboard & Tour Management

#### Feature: Dashboard overview
- **Pages/Components:** `pages/dashboard/DashboardPage.tsx`
- **User flow:**
  1. User lands on `/dashboard` after login.
  2. Page fetches `GET /dashboard/stats` (total/published tours, total views, storage used/limit), `GET /tours?limit=5` (recent tours), and `GET /dashboard/realtime` (recent daily views) in parallel; skeletons show while loading.
  3. User reads the welcome header, four stat cards, storage progress bar, "Views in the Last Hour" line chart, and the recent-tours list (thumbnail, views, relative updated time, status badge).
  4. "Create Tour" → `/tours/create`; a recent tour row → `/tours/:id`; "View all" → `/tours`. Error states offer "Try again" (refetch) per widget.
  5. User exits to any nav item; nothing persists locally.
- **User story:** "As a tour creator, I want a snapshot of my tours and views at a glance, so that I know what needs attention."
- **Expected behavior:** Stats failures render a scoped error card with retry, not a blank page; storage % is capped at 100; each widget refetches independently.
- **Acceptance criteria:**
  - Given a user with tours, when `/dashboard` loads, then four stat cards, storage progress, a views chart, and up to 5 recent tours render.
  - Given a stats error, when the page loads, then an error card with "Try again" appears and retry refetches.
  - Given a click on "Create Tour", then the user navigates to `/tours/create`.

#### Feature: Tour list (browse, search, filter, paginate)
- **Pages/Components:** `pages/tours/ToursPage.tsx`
- **User flow:**
  1. User opens `/tours`; `GET /tours` runs with `limit=12`, cursor, debounced search (300ms), and status filter.
  2. User searches by title/description (query key resets to page 1) and filters by status (`TOUR_STATUS_OPTIONS`).
  3. User toggles grid/list view and pages with Previous/Next (a cursor-history stack enables going back); the page shows "Showing N of M tours".
  4. Each card/row shows thumbnail, status badge (published/archived/draft), views, scene count, updated time; the card menu and list actions expose Edit, Duplicate, View Live (published only), Archive/Unarchive, Delete.
  5. Empty states branch: no tours at all vs. no matches (with "Clear filters").
- **User story:** "As a creator with many tours, I want to search, filter, and page through them, so that I can quickly find the one to work on."
- **Expected behavior:** Search/filter changes reset pagination; mutations (delete/duplicate/archive) invalidate the tours query and show toasts; destructive deletes require confirmation via the app `confirm()` dialog.
- **Acceptance criteria:**
  - Given a search term, when typed, then results filter after 300ms and pagination resets.
  - Given an archived tour, when "Unarchive" is clicked, then its status becomes `draft` and the list refreshes.
  - Given a delete confirmation accepted, when Delete is clicked, then `DELETE /tours/:id` runs and the list refreshes; on rejection nothing changes.

#### Reading a complete list

When a creator loads all rooms or reviews pending jobs, a missing page can hide part of the tour. The same rule applies to complete lists of tours, worlds, properties and floor plans.

1. `api/pagination.ts` follows each opaque cursor at most once and keeps the original filters. Only an explicit `has_more: false` completes the list.
2. A missing or malformed flag, missing or repeated continuation, or exhaustion of the page cap (at most 200) raises `ListTruncatedError`. The error carries the rows already read. A failed request propagates its original error.
3. A valid walk returns all rows in order. An incomplete walk must never resolve as a complete list. The interactive Previous and Next controls keep their own history.

#### Feature: Tour actions (duplicate, archive, delete, view live)
- **Pages/Components:** `pages/tours/ToursPage.tsx`, `stores/confirm.ts`
- **User flow:** 1. User opens the row/card menu. 2. Duplicate → `POST /tours/:id/duplicate`, list refreshes, toast on error only. 3. Archive/Unarchive → `PATCH /tours/:id {status: archived|draft}`, list refreshes. 4. Delete → confirm dialog → `DELETE /tours/:id`. 5. View Live → opens `/view/:id` in a new tab (published only).
- **User story:** "As a creator, I want to duplicate, archive, or delete tours, so that I can manage my portfolio without losing work accidentally."
- **Expected behavior:** All mutations invalidate `[tours]` query keys; failures surface error toasts.
- **Acceptance criteria:**
  - Given a published tour, when View Live is clicked, then `/view/:id` opens in a new tab.
  - Given a delete confirmation, when Delete is accepted, then the tour is removed; when cancelled, nothing changes.

#### Feature: Tour detail & preview
- **Pages/Components:** `pages/tours/TourViewPage.tsx`, `components/features/PanoramaViewer.tsx`, `components/features/ShareModal.tsx`
- **User flow:**
  1. User opens `/tours/:id`; `GET /tours/:id` and `GET /tours/:id/scenes` load in parallel.
  2. Header shows title/status/description with Analytics, Share (disabled until published, with tooltip), and Edit Tour buttons.
  3. A live `PanoramaViewer` preview renders the first scene (with hotspots) with the room picker under it; stat cards show views/likes/shares/scenes; a scenes grid and details (created/updated/published, visibility, auto-rotate, VR mode) render below, with the build, clone and staging tools between the stats and the scenes. Rooms without a picture are counted in a line under the grid.
  4. Share opens the ShareModal; Analytics → `/tours/:id/analytics`; Edit Tour → `/tours/:id/edit`.
- **User story:** "As a creator, I want a full read-only view of a tour with a working preview, so that I can check it before editing or sharing."
- **Expected behavior:** Missing tour shows "Tour not found" with a back link; the preview uses the first scene; stats fall back to `tour.view_count` etc.
- **Acceptance criteria:**
  - Given a published tour, when the page loads, then a working 360 preview and four stat cards render.
  - Given a draft tour, when Share is clicked, then the button is disabled with a "Publish the tour to share it" tooltip.

### 4. Tour Creation (Upload & Capture Hand-off)

#### Feature: Create-tour wizard

Creators can make a draft and upload panoramas before entering the editor. See `pages/tours/TourCreatePage.tsx`, `components/features/PanoUploadList.tsx`, `hooks/usePanoUploadQueue.ts` and `lib/panoIntake.ts`.

1. Open `/tours/create`. Choose Capture with the app, Upload 360 photos (Build with AI or Upload only), Video, Floor plan or Map/building. Capture forwards a valid property ID to `/tours/capture`.
2. For Upload only, submit the title and optional description to create a private draft. A valid property ID triggers `PUT /tours/:id/property`. If linking fails, the creator keeps the draft and can retry linking from settings. Edit Info saves changes with `PATCH /tours/:id` before returning to uploads.
3. Select photos, confirm their source and give processing consent. The queue checks JPEG, PNG, WebP, HEIC and HEIF panoramas up to 200 MiB per file. Raw Insta360 files require export first. The queue uploads originals and attaches them to the tour using `createScenesFromUploads`.
4. A rejected file shows its reason. A failed transfer can be retried when marked retryable. Reading, queued or active work blocks Continue to Editor, even with a ready world.
5. Once the queue is idle, a successful attachment or a ready world enables Continue to Editor. Rejected or failed photos alone must leave the creator on the upload step. A mixed batch with at least one successful attachment can proceed.

#### Feature: Capture with the app (hand-off to the phone)
- **Pages/Components:** `pages/tours/GuidedCapturePage.tsx`, `utils/appLinks.ts`, `utils/qrCode.ts`, `lib/router.tsx:187` (protected route), `lib/router.tsx:276-277` (legacy redirect)
- **User flow:**
  1. User picks "Capture with the app" on `/tours/create`, or opens `/tours/capture` (optionally with `?property_id=<n>`).
  2. The page reads `property_id` with `parsePropertyId` (a positive safe integer with no leading zero; anything else gives no property) and builds the app link `https://api.360ghar.com/tours/create/<id>`, or `…/tours/create/new` without a property (GuidedCapturePage.tsx:31-33, appLinks.ts:9-11, 19, 36).
  3. It shows a QR code (240 px) of the link, the steps, the line "The app opens with property #<id> selected." when an id is present, the link as text, and an "Open in the 360 Tours app" button (GuidedCapturePage.tsx:40, 121, 135).
  4. "Download on the App Store" and "Get it on Google Play" show only when `VITE_TOURS_APP_STORE_URL` / `VITE_TOURS_PLAY_STORE_URL` are https URLs (`readToursStoreLinks`, appLinks.ts:42-49, 64; GuidedCapturePage.tsx:147, 154).
  5. Back keeps the `property_id`. Old `/tours/capture/:sessionId` links redirect to `/tours/capture`.
- **User story:** "As a creator at my desk, I want to send the capture to my phone in one scan, so that the phone app captures the room for the right property."
- **Expected behavior:** The page uses no camera, no API call and no storage. The web no longer creates capture sessions. A QR failure shows "The QR code could not be made. Open the link below on your phone instead." (GuidedCapturePage.tsx:96).
- **Acceptance criteria:**
  - Given `/tours/capture?property_id=42`, when the page loads, then the QR code and the link point to `https://api.360ghar.com/tours/create/42` and the page names property #42.
  - Given no or an invalid `property_id`, when the page loads, then the link ends in `/tours/create/new`.
  - Given unset or non-https store variables, when the page loads, then no store button shows.
  - Given `/tours/capture/<anything>`, when opened, then the user lands on `/tours/capture`.
- **Known gap:** `VITE_TOURS_APP_STORE_URL` and `VITE_TOURS_PLAY_STORE_URL` are not set on the hosted app, and the store pages do not exist yet, so no store button shows.
- **Known gap:** the app link needs the backend "Create 360 tour" entry (fallback page and the tours-app association files on `api.360ghar.com`). That backend change is in code but not deployed, the Android signing SHA-256 is not known, and the 360 Tours app is not released. A QR scan on a real phone is NOT-RUN.

### 5. AI Tour Generation

#### Feature: AI tour wizard (generate a full tour)

Creators can use AI to connect rooms in a private draft. See `components/features/ai/AITourWizard.tsx`, `lib/sceneState.ts` and `api/ai.ts`.

1. Choose Build with AI, select photos, confirm processing consent, enter optional details and select generation options. The wizard creates a private draft and attempts to link any supplied property. It uses the same panorama queue as Upload only.
2. Check open jobs and the uploaded rooms together. A scene with an image is ready. For a scene without one, an active panorama job takes precedence over a previous processing error. The editor refreshes scenes when a tracked job disappears.
3. Retry failures or explicitly build with the ready rooms. If none is ready, a ready world can open the editor directly. Otherwise the wizard asks the creator to check the photos.
4. Submit `POST /ai/tours/:id/assemble` with an idempotency key. An interrupted response leaves an account-specific receipt for a retry with the same key. Confirming Stop requests cancellation and keeps the draft. A missing job ID can require the creator to identify the job before cancellation.
5. Review opens only after the completed result matches the draft and contains scenes. A failed or cancelled job displays an error. A lost status response leaves the receipt available for another check.
6. When a spatial summary is present, Room Connections shows the link and room counts and any warnings. Without an assembly report, Sketch plan creates an optional floor plan that can be adjusted later in the editor.

#### Feature: AI job status monitoring
- **Pages/Components:** `components/features/ai/AIJobStatus.tsx`, `hooks/useAIJobWebSocket.ts`, `api/ai.ts` (getJobStatus, cancelJob)
- **User flow:** 1. A job id is passed in. 2. Component fetches `GET /ai/jobs/:id`, subscribes to the WebSocket, and falls back to 2s polling when the socket is unavailable (grace period 5s while connecting). 3. Progress bar, status badge, job-type label, estimated/actual duration, error message, and (optionally) a Cancel button render. 4. Terminal states (`completed`/`failed`/`canceled`) invoke `onComplete`/`onError` exactly once.
- **User story:** "As a user running AI jobs, I want live progress with cancellation, so that I know when results are ready and can stop mistakes."
- **Expected behavior:** WebSocket icon indicates realtime vs polling; terminal callbacks fire once per job id. The socket handles only `job_update` frames (useAIJobWebSocket.ts:52); the backend now sends one about 1 s after the job row changes. The tours v2 job types have labels, for example `pano_derive` "Panorama Processing" and `inpaint` "Image Repair" (AIJobStatus.tsx:22-31; added in `99107d8`, after the recorded P0 gates).
- **Acceptance criteria:**
  - Given a processing job, when the socket is connected, then progress updates without polling.
  - Given a Cancel click, when the job is cancellable, then `POST /ai/jobs/:id/cancel` runs and `onCancel` fires.
- **Known gap (tours v2 P0 backend):** AI jobs now run only in the separate worker service (`python -m app.worker`). Without a running worker, a new job stays `pending` and this component shows no progress. The worker service is not deployed (see `360ghar-backend/docs/tours-v2.md`).

#### Feature: AI scene analysis
- **Pages/Components:** `components/features/ai/SceneAnalysis.tsx`, `components/features/ai/AiRetryError.tsx`, `api/ai.ts` (analyzeScenes)
- **User flow:**
  1. User opens "AI Scene Analysis" from the editor More menu; the dialog shows scene count and "Start Analysis".
  2. `POST /ai/tours/:id/analyze` → job; `AIJobStatus` monitors it.
  3. Results list per scene: room type with confidence (icon + label), suggested title, quality score, quality issues, detected features (badges). All scenes pre-selected; Apply Titles/Apply Descriptions checkboxes control what is applied; Select/Deselect all.
  4. "Apply to N Scenes" → `handleApplySceneAnalysis` in TourEditPage issues `PATCH /scenes/:id` per selected scene (title/description), invalidates scenes, and toasts success/failure.
- **User story:** "As a creator, I want AI to label my rooms and flag quality issues, so that my tours are organized and presentable."
- **Expected behavior:** Re-analyze reruns the job; "no results returned" state offers re-analyze; apply is disabled with zero selection or both toggles off.
- **Acceptance criteria:**
  - Given scenes, when analysis completes, then each scene shows a room type, confidence, and quality score.
  - Given selected scenes with Apply Titles on, when Apply is clicked, then each scene title is updated via `PATCH /scenes/:id`.

#### Feature: AI descriptions
- **Pages/Components:** `components/features/ai/DescriptionGenerator.tsx`, `api/ai.ts` (generateDescriptions)
- **User flow:**
  1. User opens "AI Descriptions"; chooses tone (professional/casual/luxury/friendly), length (short/medium/long), optional target audience.
  2. "Generate Descriptions for N Scenes" → `POST /ai/tours/:id/descriptions` → job status.
  3. Results render per scene with inline edit (Edit3), copy-to-clipboard, reset-to-generated, and per-scene "Modified" badges; "Regenerate All" reruns.
  4. "Apply Descriptions" → `PATCH /scenes/:id` per edited description (TourEditPage `handleApplyDescriptions`).
- **User story:** "As a creator, I want tailored scene descriptions, so that my tours read professionally without writing copy."
- **Expected behavior:** Edits before apply are preserved; apply is disabled when nothing was generated.
- **Acceptance criteria:**
  - Given a tone and length, when generation completes, then descriptions appear and can be edited per scene.
  - Given an edited description, when Apply is clicked, then the scene's description is persisted.

#### Feature: AI hotspot suggestions
- **Pages/Components:** `components/features/ai/HotspotSuggestions.tsx`, `api/ai.ts` (suggestHotspots)
- **User flow:**
  1. User opens "AI Hotspots" (editor More menu, disabled without a selected scene); the scene preview shows suggestion markers overlaid at approximate yaw/pitch positions.
  2. "Analyze Scene" → `POST /ai/scenes/:id/hotspots` → job status.
  3. Suggestion cards list type (navigation/info), suggested title, target scene (navigation), reasoning, confidence %; markers on the preview are clickable to toggle selection; all pre-selected.
  4. "Add N Hotspots" → TourEditPage `handleApplyHotspotSuggestions` creates each via `POST /scenes/:sceneId/hotspots` (navigation → `content.kind: navigation` + target; info → `content.kind: info` with reasoning text; icons arrow-right/info).
- **User story:** "As a creator, I want AI to propose where hotspots should go, so that I can add navigation and info markers in one click."
- **Expected behavior:** Re-analyze available; apply disabled with zero selection; scenes invalidated after apply.
- **Acceptance criteria:**
  - Given a scene with suggestions, when a navigation suggestion is applied, then a hotspot linking to the suggested target scene is created.
  - Given a deselected suggestion, when Apply is clicked, then that suggestion is skipped.

### 6. Tour Editing (Scenes, Hotspots, Settings, Branding, Floor Plans)

#### Feature: Editor shell, save & publish guard
- **Pages/Components:** `pages/tours/TourEditPage.tsx`, `stores/tourEditorStore.ts`, `lib/router.tsx` (useBlocker)
- **User flow:**
  1. User opens `/tours/:id/edit`; `GET /tours/:id` + `GET /tours/:id/scenes` load; the store is seeded once (`setCurrentTour`) when it doesn't already hold the tour.
  2. Toolbar has two rows. The first always shows title, status badge, "Unsaved changes" badge, scene count, Save (⌘S/Ctrl+S), Publish or Share, and a More menu; the second holds the tools: Upload, Hotspots, Preview, Walkthrough, Positions, Settings and Unpublish. On a phone the title has a line of its own and the buttons follow the status, one line lower when they do not fit. The More menu holds the rest (branding, floor plans, AI tools, duplicate, analytics, delete).
  3. Editing any draftable field (`updateTourDraft`) sets `hasUnsavedChanges`; navigation away triggers a blocker dialog ("Leave without saving?"), and closing/refreshing triggers `beforeunload`.
  4. Save → `PATCH /tours/:id` (title/description/status/visibility/settings) → toast + `markAsSaved`.
  5. Publish → `POST /tours/:id/publish` (disabled with reason when unsaved changes exist or zero scenes); Unpublish → `POST /tours/:id/unpublish`. Duplicate → `POST /tours/:id/duplicate` then navigates to the copy's editor; Delete → confirm dialog → `DELETE /tours/:id` → `/tours`.
  6. Preview → opens `/view/:id` in a new tab. Escape deselects scene / exits placement; `h` toggles placement mode.
- **User story:** "As a creator, I want a safe editor that guards my unsaved work and publishes deliberately, so that I never lose edits or go live by accident."
- **Expected behavior:** Save is disabled without unsaved changes. The store no longer ships an undo/redo stack or draft scene/hotspot mutators (removed as dead code in the fix pass — see the FIXED note below).
- **Acceptance criteria:**
  - Given unsaved changes, when the user navigates away, then a blocker dialog appears with Stay/Leave.
  - Given zero scenes, when Publish is clicked, then it is disabled with "Add at least one scene before publishing."
  - Given a successful Save, when the toast appears, then the Unsaved Changes badge disappears.
- **Known gap:** Scene/hotspot edits persist through feature components (ScenePanel/HotspotPanel/modals) that invalidate TanStack queries, but the editor store's `currentTour` is only (re)seeded when it doesn't already hold the tour (TourEditPage.tsx:539-549). After any scene/hotspot mutation the store copy — which drives the UI — is stale until a full reload, e.g. a deleted scene still renders in the scene panel. **FIXED:** TourEditPage now watches the `[SCENES, tourId]` query and merges refetched data into the store via a new `mergeScenes` action (`stores/tourEditorStore.ts`), so every mutation that invalidates the scenes query (hotspot create/update/delete, scene add/delete/reorder, drag, AI applies) is reflected in the viewer markers, ScenePanel, HotspotPanel, and the scene-delete recovery effect without a full reload. The deprecated draft mutators and the undo/redo engine were removed from the store as dead code.

#### Feature: Scene management (panel, upload, reorder, delete)
- **Pages/Components:** `components/features/ScenePanel.tsx`, `components/features/BulkUploader.tsx`, `lib/sceneUpload.ts`
- **User flow:**
  1. The left ScenePanel lists scenes by `order_index` with thumbnails and hotspot counts; selecting a scene loads it in the viewer.
  2. The add button opens `BulkUploader`, which uses the same `PanoUploadList` checks, consent, progress and retries as the create-tour wizard.
  3. Drag-and-drop reorders (dnd-kit): optimistic `setQueryData` then `POST /tours/:id/scenes/reorder`; failure refetches to restore order.
  4. Delete: confirm dialog → `DELETE /scenes/:id`; if the current scene was deleted, the selection moves to the first remaining scene.
  5. Closing the uploader while it is busy requires confirmation.
- **User story:** "As a creator, I want to add, reorder, and remove scenes, so that the tour reflects the real walkthrough order."
- **Expected behavior:** Panel collapses to a rail; uploads never block other edits; invalid files get inline reasons.
- **Acceptance criteria:**
  - Given multiple files, when uploaded via the panel, then each becomes a scene and the list refreshes.
  - Given a drag reorder, when dropped, then order persists via reorder endpoint and the panel shows the new order.
  - Given a scene deletion of the selected scene, when confirmed, then selection moves to the next scene.

#### Feature: Hotspot management (create, edit, position, delete)
- **Pages/Components:** `components/features/HotspotPanel.tsx`, `components/features/HotspotEditorModal.tsx`, `components/features/HotspotIconPicker.tsx`, `components/features/hotspotIcons.ts`
- **User flow:**
  1. The right HotspotPanel lists the selected scene's hotspots (icon chip, type badge, title, description); clicking selects (highlights in the viewer), edit/delete buttons appear on hover.
  2. Add (panel "+" or "Add Hotspot" overlay): in the editor, the "Add Hotspot" button arms placement mode (`h`), the user clicks the panorama, `onPositionClick` (degrees) opens the editor modal pre-positioned. Alternatively the modal opens without a position (yaw/pitch 0,0) and the user types coordinates.
  3. The modal has six types: navigation (target scene required; disabled without a second scene), info (title/description), audio (http(s) URL), video (YouTube/Vimeo/direct URL), link (http/https/mailto/tel + new-tab switch), custom (HTML). Validation is per-type; yaw/pitch clamped to ±180/±90.
  4. Appearance tab: icon name, color, size with live preview; Position tab: numeric yaw/pitch.
  5. Save: create → `POST /scenes/:sceneId/hotspots`; edit → `PATCH /hotspots/:id`; both invalidate scenes and toast. Delete → confirm → `DELETE /hotspots/:id`.
  6. Drag-to-reposition in the viewer (editor mode): `onHotspotDrag` → `PUT /hotspots/:id/position` → toast.
- **User story:** "As a creator, I want to place and configure interactive hotspots, so that viewers can navigate and explore details."
- **Expected behavior:** Marker selection syncs between panel and viewer; validation errors block save with inline messages; manual position entry is clamped.
- **Acceptance criteria:**
  - Given placement mode armed, when the user clicks the panorama, then the editor opens at that yaw/pitch.
  - Given a navigation hotspot without a target scene, when saving, then an inline validation error blocks the save.
  - Given a link hotspot with a non-allowlisted protocol, when saving, then the save is blocked.
  - Given a drag, when released, then the position persists via `PUT /hotspots/:id/position`.

#### Feature: Panorama viewer (rendering, VR, markers)
- **Pages/Components:** `components/features/PanoramaViewer.tsx`, `utils/coordinates.ts`
- **User flow:**
  1. The viewer renders the active scene's panorama; markers are applied only after `isViewerReady` (PSV drops pre-ready markers); scene changes run through a serialized queue with a "cannot be loaded" retry state.
  2. Auto-rotate (hand-rolled rAF) respects `tourSettings.auto_rotate`/`auto_rotate_speed` and `prefers-reduced-motion`.
  3. When `enable_vr` (and gyroscope) are enabled, Gyroscope/Stereo plugins load; VR buttons enable stereo (Cardboard) / gyroscope with persisted intent (`360g:vr:gyroscope` / `360g:vr:stereo`); iOS gesture-gated gyroscope prompts.
  4. Editor mode: no navbar, `click-handler` reports yaw/pitch degrees to parents (hotspot placement/calibration), markers become draggable.
  5. Hotspot titles/colors/sizes are sanitized (`escapeHtml`, `safeColor`, `safeSize`) before interpolation.
- **User story:** "As a viewer and editor, I want smooth 360 rendering with VR controls, so that tours feel immersive and markers are accurate."
- **Expected behavior:** Reduced motion disables auto-rotate; VR prefs persist; marker injection is XSS-hardened.
- **Acceptance criteria:**
  - Given `enable_vr` on, when the viewer loads, then gyroscope/stereo controls are available where supported.
  - Given an invalid hotspot color string, when markers render, then the fallback color is used.
  - Given a scene change mid-load, when the previous panorama is still loading, then the latest requested scene wins without an abort error.

#### Feature: Tour settings (general, viewer, embed)
- **Pages/Components:** `components/features/TourSettingsPanel.tsx`, `utils/embedCode.ts`
- **User flow:**
  1. User opens Settings (toolbar). General tab: title, description, visibility (private/unlisted/public), starting scene (`initial_scene_id`).
  - General tab also has "Linked property": the owner's listings from `GET /properties/me` plus "Unlinked". Save sends `property_id` (null unlinks) through `PATCH /tours/{id}`. The linked listing title shows on the tour card (`ToursPage`, grid and list) and under the title in the owner viewer header (`TourViewPage`).
  2. Viewer tab: auto-rotate (+ speed slider 0.1–5), show navigation bar, enable fullscreen, VR mode, gyroscope (+ auto-start gyroscope).
  3. Embed tab: read-only share link (copy), embed options (width/height), iframe embed code, and responsive 16:9 embed code.
  4. "Save Changes" → `handleSettingsSave` → `updateTourDraft(updates)` + `PATCH /tours/:id` → toast + panel closes (Save shows a saving state while in flight). Cancel just closes, discarding in-progress edits.
- **User story:** "As a creator, I want to tune how a tour behaves for viewers and grab embed code, so that the tour matches my site and audience."
- **Expected behavior:** Title is required to save; embed options map to `/embed/:id?scene=&autoplay=&navbar=&fullscreen=&vr=&rotate=&branding=&minimal=&autohide=` URL params.
- **Acceptance criteria:**
  - Given visibility set to Unlisted, when saved, then `PATCH /tours/:id` persists `visibility: unlisted`.
  - Given auto-rotate enabled with speed 2, when saved, then the public viewer auto-rotates at that speed.
  - Given a copy-embed click, when the clipboard succeeds, then the iframe snippet is copied and the button shows "Copied!".
- **Known gap:** The panel's local state is only re-synced from the tour prop when `tour` changes (sync effect deps `[tour]`, TourSettingsPanel.tsx:97-103); Cancel does **not** discard edits, so reopening the panel after an unsaved edit shows the stale edits instead of the persisted values. **FIXED:** the sync effect now resets the form whenever the dialog opens (deps are the persisted field values plus `open`, not the `tour` object reference), so Cancel truly discards in-progress edits and reopening shows the persisted values.

#### Feature: Tour branding
- **Pages/Components:** `components/features/BrandingPanel.tsx`
- **User flow:**
  1. User opens Branding (More menu). Options: logo upload (PNG/JPG/WebP ≤2MB → `POST /upload` folder `branding`), primary/secondary/accent colors (6 preset themes or custom), font (10 options), watermark position + visibility, custom viewer colors.
  2. A desktop/mobile preview shows the result. "Save" → TourEditPage `handleBrandingSave` merges into tour settings and `PATCH /tours/:id` via `saveTourSettings` → toast.
- **User story:** "As an agency, I want to brand tours with my logo, colors, and fonts, so that my clients see my identity."
- **Expected behavior:** Uploaded logo URL persists only on successful upload (failed preview blobs never saved); settings reset on open.
- **Acceptance criteria:**
  - Given a logo upload, when it succeeds, then the logo URL is saved with the branding settings.
  - Given a theme preset, when saved, then the public viewer uses the theme's primary color.
  - Given an oversized logo, when uploaded, then an inline error appears and nothing persists.

#### Feature: Floor plans
- **Pages/Components:** `components/features/FloorPlanEditor.tsx`, `components/features/FloorPlanOverlay.tsx`, `lib/floorPlanSync.ts`
- **User flow:**
  1. Open Floor Plans in the More menu to add, delete or reorder floors. The editor checks each floor plan image before requesting a private upload ticket from `POST /tours/:id/uploads`.
  2. **Generate from tour** (`POST /tours/:id/floor-plans/generate`): the server draws a schematic PNG from the tour's analyzed rooms and doorway links, uploads it and creates/replaces the `Estimated layout (AI)` row; the editor confirms first when the dialog holds unsaved edits, then refetches the floor-plans query and toasts. The button renders only when the caller passes `onGenerate`.
  3. Marker mode: pick a scene from the list, then click the floor-plan image to place/update its marker (percentage x/y).
  4. Save → TourEditPage `handleFloorPlansSave` → `syncFloorPlans` writes rows through the floor-plan routes (`POST`/`PATCH`/`PUT markers`/`DELETE /tours/:id/floor-plans...`) and refetches `GET /tours/:id/floor-plans`.
  5. Public viewers see `FloorPlanOverlay` (bottom-left): expand/collapse, floor up/down (multi-floor), clickable markers navigate to scenes (marker for the current scene is highlighted with a ping).
- **User story:** "As a creator, I want visitors to navigate a tour from a floor plan, so that they can jump straight to rooms."
- **Expected behavior:** The editor reads and writes the `floor_plans` table only (`tour.settings` carries no floor plans); the overlay is hidden when no plans exist; a generated plan is a schematic estimate, never presented as measured.
- **Acceptance criteria:**
  - Given a floor plan with markers, when a viewer clicks a marker, then the tour navigates to that scene.
  - Given multiple floors, when the overlay arrows are used, then the displayed floor changes and the counter updates.
  - Given a marker placement, when saved, then the marker coordinates persist on the floor-plan row.
  - Every account switch cancels pending uploads, revokes local previews and clears unsaved floor plans and marker placement, even if the editor stays open.
  - Given a tour with ≥2 analyzed scenes, when "Generate from tour" is clicked, then a plan appears in the editor and can be edited like an uploaded one.
  - Given unsaved floor-plan edits, when "Generate from tour" is clicked, then a confirmation appears first and Cancel sends no request.
  - Given fewer than two scenes, when generation is attempted, then the server's reason ("A floor plan needs at least two scenes…") is shown as an error toast and nothing is created.

#### Feature: Publish flow, preview, and live state
- **Pages/Components:** `pages/tours/TourEditPage.tsx`, `pages/tours/TourViewPage.tsx`
- **User flow:** 1. Creator finishes edits → Save → Publish (`POST /tours/:id/publish`). 2. Toolbar badge flips to `published` and the Publish button gives way to Share; Unpublish is in the tool row. 3. Preview opens `/view/:id` in a new tab; the Tours list shows "View Live" for published tours. 4. Unpublish returns status to `draft`.
- **User story:** "As a creator, I want a deliberate publish/unpublish toggle, so that only finished tours are publicly reachable."
- **Expected behavior:** Publishing is blocked by unsaved changes or zero scenes; share buttons on TourViewPage unlock only when published.
- **Acceptance criteria:**
  - Given a draft with scenes and no unsaved changes, when Publish is clicked, then the tour status becomes `published` and the badge updates.
  - Given a published tour, when Unpublish is clicked, then status becomes `draft` and the public page is no longer reachable.

#### Feature: AI apply flows (from editor)
- **Pages/Components:** `pages/tours/TourEditPage.tsx` (handleApplySceneAnalysis, handleApplyDescriptions, handleApplyHotspotSuggestions, handleRoomsConnected), `components/features/ai/ConnectRoomsDialog.tsx`
- **User flow:** 1. User runs an AI tool in the More menu. 2. Apply calls in TourEditPage persist results directly: scene analysis/descriptions via per-scene `PATCH /scenes/:id`; hotspot suggestions via per-suggestion `POST /scenes/:sceneId/hotspots`. 3. Success/failure toasts; scenes query invalidated.
- **Connect rooms:** "Connect Rooms with AI" (More menu, disabled with fewer than two scenes) opens a dialog that runs `POST /ai/tours/:id/connect-spatial` under `AIJobStatus`. The job re-runs doorway linking on the existing tour — it replaces its own previous links and keeps hand-placed hotspots — and answers with `spatial_summary`, rendered as a link/room count plus one line per warning. A finished run invalidates the scenes, hotspots and tour queries; Re-run is offered in place.
- **User story:** "As a creator, I want one-click application of AI results, so that accepted suggestions are saved immediately."
- **Expected behavior:** Apply is client-side fan-out to scene/hotspot endpoints — the `aiApi.applySceneAnalysis` / `applyHotspotSuggestions` endpoints are never called. Connect-rooms writes only server-side (no client fan-out) and reports linking quality instead of silently succeeding.
- **Acceptance criteria:**
  - Given an accepted analysis update, when Apply is clicked, then `PATCH /scenes/:id` is issued for each selected scene.
  - Given a partial failure, when applying multiple updates, then an error toast appears and successful updates still persist.
  - Given a tour with ≥2 scenes, when Connect Rooms is run, then a job starts, the finished job's warnings are listed, and the editor refetches scenes and hotspots.
  - Given a failed connect job, then the error message is shown and no scene/hotspot query is invalidated.

### 7. Media Library

#### Feature: Media library (browse, filter, delete, preview)
- **Pages/Components:** `pages/media/MediaLibraryPage.tsx`, `api/upload.ts`
- **User flow:**
  1. User opens `/media`; `GET /upload/media` lists files (24/page, cursor pagination) with search and type filter (all/images/videos).
  2. Grid/list toggle; multi-select checkboxes with a bulk action bar (Select all / Clear / Delete with confirmation → per-file `DELETE /upload/media/:id`, partial failures reported).
  3. Preview modal shows image or plays video; "Open in new tab" links to the raw file; per-file delete with confirm.
  4. Files appear here automatically from any `POST /upload` (scenes, branding, floor plans, captures).
- **User story:** "As a creator, I want to see and manage every uploaded file, so that I can clean up storage."
- **Expected behavior:** Search/filter reset pagination and selection; bulk delete always refreshes and clears selection; file size/type/dimensions/visibility shown.
- **Acceptance criteria:**
  - Given uploaded files, when `/media` loads, then thumbnails with name/size/type render.
  - Given selected files, when bulk Delete is confirmed, then they are deleted and the list refreshes.
  - Given a video file, when previewed, then an inline video player with controls plays it.
- **Known gap:** `components/features/VideoUploader.tsx` (a full video upload dialog with thumbnails and retry) is exported from the features barrel but **not wired into any page** — video files can only reach the library through other flows.

### 8. Public Tour Viewing

#### Feature: Public tour viewer
- **Pages/Components:** `pages/PublicTourPage.tsx`, `components/features/PanoramaViewer.tsx`, `components/features/FloorPlanOverlay.tsx`, `components/features/HotspotContentModal.tsx`, `components/features/ShareModal.tsx`, `components/common/MetaTags.tsx`
- **User flow:**
  1. Visitor opens `/view/:id` (from share links/QR/mobile app). `GET /public/tours/:id?track=false` returns the tour with scenes and settings; floor plans come from `settings.floor_plans` (fallback `GET /public/tours/:id/floor-plans`).
  2. Initial scene resolves: `?scene=` param → `settings.initial_scene_id` → first scene; per-scope viewer state keeps public/embed sessions isolated and clears on unmount.
  3. Visitor pans/zooms; navigation hotspots switch scenes; two-finger swipe (touch) or Shift+←/→ / N / P keys navigate; F fullscreen, M mute, I info, S share, `?` shortcuts (all guarded against input fields).
  4. Top bar shows logo (branding), title, and info/share/like/mute/keyboard/fullscreen buttons; a bottom thumbnail strip (when `show_navbar` and >1 scene) with a scene counter; scene-title badge; watermark ("Powered by 360 Viewer") unless branding hides it.
  5. Non-navigation hotspot clicks open `HotspotContentModal` (info/audio/video/link/custom — custom HTML sanitized + CSP sandboxed iframe); link hotspots open directly in a new tab when a URL exists.
  6. URL params override settings: `autoplay`, `navbar`, `fullscreen`, `vr`, `rotate` (autoplay=false forces auto-rotate off).
  7. Visitor leaves; session analytics are flushed (see below).
- **User story:** "As a buyer, I want to explore a property tour on any device without an account, so that I can judge the space before visiting."
- **Expected behavior:** Loading spinner → "Tour Not Found" (no tour) or "No rooms available" (zero scenes); SEO meta + JSON-LD structured data; keyboard shortcuts never fire while typing.
- **Acceptance criteria:**
  - Given a published tour URL with `?scene=<id>`, when loaded, then that scene is the first rendered.
  - Given a navigation hotspot click, when clicked, then the viewer transitions to the target scene.
  - Given `?navbar=false`, when loaded, then the thumbnail strip is hidden.
  - Given a custom-HTML hotspot, when opened, then content renders inside a sandboxed iframe with CSP.
- **Known gap:** Any fetch failure (network, 5xx, non-404 errors) falls into the same `if (!tour)` branch as a genuine 404, showing "Tour Not Found" — errors and not-found are conflated (PublicTourPage.tsx:382-387).
- **Known gap (tours v2 P0 backend):** an admin can now flag or reject a tour. A flagged or rejected tour gives 404 on every public route and share link, so this page shows "Tour Not Found" (`360ghar-backend/app/services/tour/moderation.py`). The owner's web pages do not show the moderation status or the admin note.

#### Feature: Enter VR (open the tour in the 360-vr app)
- **Pages/Components:** `pages/PublicTourPage.tsx`, `hooks/useImmersiveVrSupport.ts`, `utils/webxr.ts`
- **User flow:**
  1. A visitor opens `/view/:id` in a browser that supports WebXR `immersive-vr` (for example a headset browser).
  2. `useImmersiveVrSupport` starts at false, asks `navigator.xr.isSessionSupported('immersive-vr')`, and asks again on each XR `devicechange` event; only the latest answer sets the value (PublicTourPage.tsx:72; webxr.ts:29, 47).
  3. The page builds `${VITE_VR_BASE_URL}/t/<tourId>` from the fetched tour id. A base URL with `?` or `#`, or an empty value, gives no link (webxr.ts:74, 90-91; PublicTourPage.tsx:302).
  4. When support is true, the URL exists and the tour setting `enable_vr` is not false, the top bar shows an "Enter VR" link (glasses icon) before Share (PublicTourPage.tsx:303, 406-418).
  5. A click opens the 360-vr app in a new tab and sends the analytics event `vr_enter` with `mode: headset`.
- **User story:** "As a buyer with a VR headset, I want to open the tour in a headset-first viewer, so that I can look around the rooms at full size."
- **Expected behavior:** No support, no base URL, or `enable_vr` false hides the link. By code reading, the `vr=false` (or `vr=0`) URL parameter also hides it, because it sets `enable_vr` to false (`utils/tourSettings.ts:63`, `utils/url.ts:26-32`). The embed, editor and owner views do not show the link.
- **Acceptance criteria:**
  - Given WebXR support, a set `VITE_VR_BASE_URL` and a tour with `enable_vr` not false, when the page loads, then "Enter VR" shows before Share and links to `<base>/t/<tourId>` in a new tab.
  - Given no `navigator.xr`, or `isSessionSupported` false, when the page loads, then no link shows.
  - Given a click on the link, when it opens, then a `vr_enter` event with `mode: headset` is posted.
- **Known gap:** `VITE_VR_BASE_URL` is not set on the hosted app and the 360-vr app (`vr.360ghar.com` is a placeholder host) is not deployed, so the link does not show in production. A real headset (Quest, Vision Pro, Android XR) is NOT-RUN.

#### Feature: Tour likes
- **Pages/Components:** `pages/PublicTourPage.tsx`, `api/tours.ts` (likePublicTour/unlikePublicTour)
- **User flow:** 1. Visitor clicks the heart → optimistic toggle → `POST /public/tours/:id/like` or `DELETE /public/tours/:id/like` (with `x-session-id` header). 2. On failure the state reverts; rapid double-clicks are guarded by `isLiking`.
- **User story:** "As a visitor, I want to like a tour, so that the owner knows it was valuable."
- **Expected behavior:** The heart fills red when liked; like state persists server-side per session.
- **Acceptance criteria:**
  - Given a click on the heart, when the request succeeds, then the heart stays filled.
  - Given a failed like request, when the request rejects, then the heart reverts to unliked.
- **Known gap:** Like state is never hydrated — `isLiked` starts `false` on every load and there is no API to fetch the visitor's existing like, so a previously liked tour always renders unliked (PublicTourPage.tsx:60).

#### Feature: Public analytics tracking
- **Pages/Components:** `hooks/usePublicTourTracking.ts`, `api/tours.ts` (trackEvent)
- **User flow:** 1. On tour load, `tour_view` (once per mount) and `session_start` fire with a sessionStorage-backed session id. 2. Each scene change fires `scene_view`; hotspot clicks `hotspot_click`; fullscreen enter/exit, VR enter/exit (the "Enter VR" link sends `vr_enter` with `mode: headset`), and share-platform clicks fire ad-hoc events (`POST /public/tours/:id/events`). 3. On unmount, `session_duration` is sent via `fetch(..., {keepalive})` (fallback `sendBeacon`). Failures are silent.
- **User story:** "As an owner, I want engagement data from public viewers, so that analytics pages reflect real usage."
- **Expected behavior:** Tracking never blocks rendering; one session id per browser tab/session.
- **Acceptance criteria:**
  - Given a published tour load, when the tour becomes ready, then `tour_view` and `session_start` events are posted.
  - Given a scene change, when it happens, then a `scene_view` event for the new scene is posted.
  - Given page close, when the session ends, then `session_duration` is sent with keepalive.

### 9. Embed & Share

#### Feature: Share modal (link, QR, social, embed)
- **Pages/Components:** `components/features/ShareModal.tsx`, `utils/embedCode.ts`, `utils/qrCode.ts`
- **User flow:**
  1. User opens Share (TourViewPage when published, PublicTourPage top bar, the editor's Share button, or Settings embed tab).
  2. Link tab: share URL = backend `/share/tours/:id?redirect=<origin>/view/:id>`; copy button (2s "copied" state); social buttons open Facebook/Twitter/LinkedIn/WhatsApp/Email share URLs in a popup (`noopener`).
  3. QR tab: QR code auto-generates on open (200px), downloadable as PNG or SVG (512px).
  4. Embed tab: width/height options regenerate the iframe snippet with all URL params; copy button.
  5. From PublicTourPage, platform shares are tracked (`tour_share` event with platform).
- **User story:** "As a creator, I want to share a tour by link, QR code, or embed, so that it reaches buyers wherever they are."
- **Expected behavior:** Share URL is the same everywhere (single source via `generateShareUrl`); copy failures surface an error toast.
- **Acceptance criteria:**
  - Given a copy-link click, when the clipboard succeeds, then a success toast appears and the button shows a check.
  - Given the QR tab, when the modal opens, then a QR for the share URL renders and both download formats work.
  - Given embed options changed, when the code is copied, then the iframe includes the corresponding query params.
- **Known gap:** Custom-domain support (`components/features/CustomDomainSetup.tsx` + `api/customDomains.ts`) is fully implemented but wired to no page — there is no UI to add/verify/delete a custom domain, so share links always use the app origin.

#### Feature: Embed viewer (iframe + postMessage protocol)
- **Pages/Components:** `pages/EmbedTourPage.tsx`, `types/embedMessages.ts`, `public/embed.js` (SDK mirror)
- **User flow:**
  1. A website embeds `/embed/:id` via the generated iframe (sandbox `allow-scripts allow-same-origin allow-popups allow-forms`).
  2. Once the viewer code has arrived the embed posts `ready` to the parent (title, scene count, initial scene), so a failed download sends no `ready`; scene changes post `sceneChange`; hotspot clicks post `hotspotClick`; fullscreen changes post `fullscreenChange`; load errors post `error`.
  3. The parent can post commands `goToScene`, `nextScene`, `previousScene`, `toggleFullscreen`; inbound messages are origin-checked (`event.source === parent/window`).
  4. URL options: `scene`, `autoplay`, `navbar`, `branding`, `minimal` (arrows-only chrome), `autohide` (controls fade after 3s), `fullscreen`, `vr`, `rotate`. `editmode=1` turns the embed into an editor surface that posts `panoramaClick` (yaw/pitch degrees) to the parent.
  5. The embed also runs the same public analytics tracking.
- **User story:** "As a developer or the mobile app, I want to embed a tour in an iframe and control it programmatically, so that it integrates with my site or app."
- **Expected behavior:** Watermark respects `branding` param; minimal mode hides logo/navbar/floor plans; cross-origin messaging falls back to `*` only when the parent origin is inaccessible.
- **Acceptance criteria:**
  - Given an embedded iframe, when the tour loads, then the parent receives `ready` with tour metadata.
  - Given a `goToScene` command for an existing scene, when received, then the embed navigates to that scene.
  - Given `?minimal=true&autohide=true`, when loaded, then chrome is limited to arrows/counter and controls fade out after inactivity.
  - Given a tour fetch error, when it occurs, then the parent receives an `error` message and an error screen renders.

### 10. Local Tour Harness

#### Feature: Local tour harness (dev-only)
- **Pages/Components:** `pages/LocalTourPage.tsx`
- **User flow:**
  1. A developer copies a seed property folder into the gitignored `web/seed_properties/` (`cp -R ../../360ghar-backend/seed_data/hardcoded/properties/<id> seed_properties/`, no trailing slash on the source; never a symlink, so that no tool writes into the backend seed data; `web/CLAUDE.md:199`, `web/.gitignore:28`) and runs the dev server (the Vite plugin serves `seed_properties/<id>/tour.json` — not in production builds).
  2. `/local/:propertyId` fetches the JSON, builds Scene/Hotspot objects (image paths resolved under `/seed_properties/<propertyId>/`), and renders them in the production `PanoramaViewer` with room steppers, a thumbnail rail, and keyboard shortcuts (←/→, F, ?).
  3. `?calibrate=1` adds an editor flag that logs yaw/pitch (1-decimal degrees) of panorama clicks and shows them in a badge — used to verify hotspot placement math without uploading.
- **User story:** "As a developer, I want to preview a spatial tour locally, so that I can verify doorway hotspot coordinates before upload."
- **Expected behavior:** Missing `tour.json` renders an error with a pointer to the generator tool (`backend/tools/build_spatial_tour.py`).
- **Known gap:** the error text names `backend/tools/build_spatial_tour.py` (LocalTourPage.tsx:228), but the tool is at `360ghar-backend/tools/build_spatial_tour.py`. A browser run of the harness with a copied seed folder is NOT-RUN in P0.
- **Acceptance criteria:**
  - Given a property folder with `tour.json`, when `/local/:propertyId` loads, then scenes render with working hotspots.
  - Given `?calibrate=1`, when the panorama is clicked, then the badge shows the clicked yaw/pitch in degrees.

### 11. Analytics

#### Feature: Per-tour analytics
- **Pages/Components:** `pages/tours/TourAnalyticsPage.tsx`, `utils/analytics.ts`
- **User flow:**
  1. User opens `/tours/:id/analytics`; default range = last 30 days. `GET /tours/:id/analytics?start_date&end_date`, `GET /tours/:id` and `GET /tours/:id/scenes` load; `GET /tours/:id/heatmap?scene_id&start_date&end_date` loads when a scene is chosen.
  2. Stat cards: total views, unique visitors, avg session, total shares; views-over-time area chart; device-breakdown pie; top-countries bar; scene-performance bar (top 10); hotspot-engagement bar; interaction heatmap scatter (yaw/pitch/intensity, all-scenes or per-scene selector); detailed metrics table.
  3. Date range picker with presets refetches analytics + heatmap; Export → CSV or JSON (`downloadAnalyticsCSV/JSON`), with a success toast.
  4. Error/empty states: analytics error card with retry; "No analytics in this range" empty state; per-chart "No data" placeholders.
- **User story:** "As a creator, I want per-tour engagement metrics over time, so that I can measure what works."
- **Expected behavior:** Scene/hotspot charts map IDs to titles from the scenes query; heatmap respects the selected scene and date range.
- **Acceptance criteria:**
  - Given a date range change, when applied, then analytics and heatmap refetch for that range.
  - Given analytics data, when Export CSV is clicked, then a CSV file downloads and a success toast appears.
  - Given a scene selected in the heatmap dropdown, when data loads, then the scatter only reflects that scene.

#### Feature: Cross-tour analytics overview
- **Pages/Components:** `pages/analytics/AnalyticsPage.tsx`
- **User flow:**
  1. User opens `/analytics`; `GET /tours?status=published&limit=50` and `GET /dashboard/stats` load; the first published tour is auto-selected.
  2. Overview cards: published tours, total views, total scenes, total tours. The tour selector (dropdown with view counts) drives `GET /tours/:id/analytics` for the detail section (metric cards, daily-views line, device pie, scene views, country bars).
  3. The comparison table lists all published tours (views/likes/shares/scenes, row-select, Details link → per-tour analytics); Export CSV for the selected tour.
- **User story:** "As an agency owner, I want one screen comparing all published tours, so that I can spot winners and laggards."
- **Expected behavior:** Overview error doesn't block per-tour analytics; no published tours → empty state linking to Tours.
- **Acceptance criteria:**
  - Given published tours, when `/analytics` loads, then the first tour's analytics render and the comparison table lists all tours.
  - Given a row click, when selected, then that tour's detail section and export target update.

### 12. Profile & Settings

#### Feature: Profile management
- **Pages/Components:** `pages/settings/ProfilePage.tsx`, `api/users.ts`
- **User flow:**
  1. User opens `/profile`; profile photo card shows the current avatar; "Change Photo" validates (PNG, JPG or WebP, ≤2MB) and uploads via `POST /users/me/profile-image` → `setUser(updatedUser)`.
  2. Personal info form: full name (≤100 chars), phone; email is read-only ("contact support to change"). Save (enabled only when dirty) → `PUT /users/me` → form resets to the saved values + toast.
  3. Account info card: account status (active/inactive) and role badge.
- **User story:** "As a user, I want to keep my name, phone, and photo current, so that collaborators and tours show the right identity."
- **Expected behavior:** After save, the store user and cached `[user]` queries refresh; uploads show a spinner overlay on the avatar.
- **Acceptance criteria:**
  - Given a valid image ≤2MB, when uploaded, then the avatar updates and a success toast appears.
  - Given an oversized image, when selected, then an error toast appears and nothing changes.
  - Given a dirty form, when Save is clicked, then `PUT /users/me` runs and the form resets to the new values.

#### Feature: Settings (appearance, notifications, security)
- **Pages/Components:** `pages/settings/SettingsPage.tsx`, `api/auth.ts` (changePassword), `stores/uiStore.ts`
- **User flow:**
  1. User opens `/settings`. Appearance: theme light/dark/system via `useUIStore` (persisted).
  2. Notifications: two switches (email notifications, marketing emails) that optimistically `PUT /users/me {notification_settings}` and revert on error.
  3. Security: change password form (current + new ≥8 chars + confirm) → `authApi.changePassword` (re-authenticates via Supabase with current password, then updates) → reset + toast.
  4. Delete Account card is informational only ("contact support").
- **User story:** "As a user, I want to control theme, notifications, and my password, so that the app fits my preferences and stays secure."
- **Expected behavior:** Notification toggles save immediately without a submit button; wrong current password surfaces the mapped error.
- **Acceptance criteria:**
  - Given a theme click, when chosen, then the theme applies app-wide and persists.
  - Given a notification toggle, when changed, then `PUT /users/me` runs and a "saving" status appears.
  - Given mismatched new passwords, when submitting, then an error toast blocks the update.
  - Given the correct current password, when submitted, then a success toast appears and the form clears.

#### Feature: App shell (header, sidebar, navigation)
- **Pages/Components:** `components/layout/DashboardLayout.tsx`, `components/layout/Header.tsx`, `components/layout/Sidebar.tsx`
- **User flow:**
  1. Every protected page renders inside DashboardLayout: skip-to-content link, Sidebar (Dashboard/Tours/Media/Analytics/Settings, active highlight, collapse rail, mobile drawer with Escape/overlay close), Header (mobile menu, sidebar toggle, search box, New Tour button except on Dashboard, Tours and Create Tour (they have their own), theme toggle, notifications, user menu with Profile/Settings/Logout).
  2. Logout clears auth and navigates to `/login`.
- **User story:** "As a user, I want consistent chrome and quick navigation, so that I can move between areas efficiently."
- **Expected behavior:** Sidebar nav highlights the active route; mobile drawer locks body scroll.
- **Acceptance criteria:**
  - Given the header user menu, when Logout is clicked, then the session ends and `/login` loads.
  - Given a collapsed sidebar, when the toggle is clicked, then the rail expands and labels reappear.
  - Given the New Tour button, when clicked, then `/tours/create` loads.
- **Known gap:** The header search input is decorative (no handler, Header.tsx:62-72), and the Notifications (Header) plus "Help & Support" / "Feedback" (Sidebar bottom items) buttons are hard-disabled placeholders — none perform actions.

---

# Mobile App — 360 Tours: Features & User Flows

The mobile app is a Flutter client for **360 Tours**: a real-estate photographer captures a room as a guided 360° panorama on their phone (on iPhone: guided capture in Precise or Quick mode with an on-device preview stitch; on Android and other phones: the legacy 16-shot capture), the app stitches the frames on-device, uploads the originals to private storage through the 360ghar backend (`api.360ghar.com`), and publishes a shareable public link with QR code and embed snippet. A capture can grow into a multi-room walkable tour (rooms + navigation hotspots) and carries view analytics. Auth is Supabase; tours/scenes/uploads go through a typed `BackendApi`; all asset/room data is stored locally in JSON collections (`LocalStore`) with an upload queue that persists each pipeline step so uploads survive crashes and offline periods.

How to read this doc: Section 2 is the route/screen inventory. Sections 3–13 document every feature as user stories with expected behavior derived from the code (file paths + line refs). "Known gap" lines flag behavior that is missing, silently skipped, or dead — they describe the current state only, nothing is fixed here. Section 13 is the cross-app contract with the web viewer. This doc is the contract for a later verification-and-fix pass: every expected behavior is concrete and testable.

## Screen / Route Inventory

| Route | Screen file | Purpose |
|---|---|---|
| `/splash` | `core/router.dart` (`_SplashScreen`) | Parking screen while the auth session restores |
| `/signin` | `features/auth/presentation/sign_in_screen.dart` | Email/password + Apple (iOS) + Google sign-in / sign-up |
| `/` | `features/assets/presentation/asset_list_screen.dart` | Local asset library (grid of scans, status badges) |
| `/capture` | `features/capture/presentation/capture_entry_screen.dart` → `guided_capture_screen.dart` or `capture_screen.dart` | 360° capture, fullscreen dialog. The entry screen opens guided capture (iPhone) or the legacy screen. `?assetId=` turns it into "add a room" for an existing asset; `?propertyId=<n>` preselects a property for a new tour (`core/router.dart:96-110`) |
| `/lidar` | `features/lidar/presentation/lidar_scan_screen.dart` | Apple RoomPlan LiDAR room scan (Pro iPhones) |
| `/capture-lab` | `features/capture/presentation/capture_lab_screen.dart` | Dev tool (debug builds or `CAPTURE_LAB=true`): records a capture log v1 session for the stitch replay harness |
| `/settings` | `features/settings/presentation/settings_screen.dart` | Language, processing preference, capture hardware (LiDAR, Insta360), Account (Delete account, signed in only); Capture lab tile in debug / `CAPTURE_LAB` builds |
| `/settings/delete-account` | `features/settings/presentation/account_deletion_screen.dart` | Delete the shared 360ghar account and the captures on this phone (`core/router.dart:112-121`) |
| `/asset/:id` | `features/assets/presentation/asset_detail_screen.dart` | Asset detail: status, actions hub, delete |
| `/asset/:id/view` | `features/viewer/presentation/viewer_screen.dart` | In-app WebView viewer (embed page) |
| `/asset/:id/share` | `features/share/presentation/share_screen.dart` | Public link, native share sheet, QR code, embed code |
| `/asset/:id/rooms` | `features/tours/presentation/room_list_screen.dart` | Room list of a multi-room tour (+ add room, delete room) |
| `/asset/:id/scenes/:sceneId/hotspots` | `features/tours/presentation/hotspot_editor_screen.dart` | Hotspot placement via web embed in edit mode |
| `/asset/:id/floorplan` | `features/tours/presentation/floor_plan_screen.dart` | Floor plan images served by the backend |
| `/asset/:id/analytics` | `features/analytics/presentation/analytics_screen.dart` | Views / time spent / hotspot clicks |

## Features & User Stories

### 1. Authentication & Session

#### Feature: Sign in / sign up (email, Google, Apple) with session restore

- **Screens/Components:** `features/auth/presentation/sign_in_screen.dart`, `features/auth/data/supabase_auth_repository.dart`, `core/router.dart` (`AuthNotifier` + redirect), `core/api/api_client.dart` (JWT attach + 401 refresh), `features/assets/presentation/asset_list_screen.dart` (sign-out)
- **User flow:**
  1. App starts → `/splash` spinner while the first auth-stream event settles (`router.dart` `restoring` flag; a transient null during token refresh must not bounce a signed-in user out).
  2. No session → redirected to `/signin`; signed-in users land on `/` (asset list). Splash/signin never flash for restoring sessions.
  3. User signs in with email+password, or toggles "Create account" (email sign-up requires confirmation — error text tells the user to check their inbox), or taps Continue with Google (iOS also gets Continue with Apple).
  4. Google/Apple native sign-in hands an id token to Supabase (`signInWithIdToken`); Google client IDs are fetched at runtime from `GET /auth/config` (`supabase_auth_repository.dart`, `backend_api.dart` `getAuthConfig`), never baked in.
  5. On success the router redirect takes over (`/`). On failure a friendly message is shown: "Wrong email or password.", "Check your inbox to confirm your email.", or a generic connection message; user-cancelled provider flows show nothing.
  6. Sign-out is triggered from the asset list (confirmation dialog); Supabase session is dropped and the router redirects to `/signin`.
  7. Every API call attaches `Authorization: Bearer <accessToken>`; on a 401 the client single-flights one `refreshSession()` and replays the request once (`api_client.dart:41-58`).
- **User story:** "As a photographer, I want to sign in with the account I already use, so that my scans are stored under my identity and survive app restarts."
- **Expected behavior:**
  - Missing `SUPABASE_URL`/`SUPABASE_ANON_KEY` at launch shows a hard failure screen with setup instructions instead of failing at first sign-in (`main.dart` `_MissingEnvApp`).
  - Route guard: unauthenticated access to any non-`/signin` route redirects to `/signin`; authenticated users on `/signin`/`/splash` redirect to `/`.
  - Auth stream errors (dropped connection mid-refresh) do not sign the user out (`router.dart` `onError` keeps last known user).
  - Provider buttons disable while busy; the submit button shows a spinner.
- **Acceptance criteria:**
  1. Fresh install with valid env starts at `/signin`; a user with a persisted session starts at `/` without flashing `/signin`.
  2. Email sign-in with wrong credentials shows "Wrong email or password." and stays on `/signin`.
  3. Email sign-up for a confirmed account reaches the asset list; unconfirmed accounts get the inbox-check message.
  4. Google sign-in succeeds when `/auth/config` returns a valid iOS client id; when it doesn't (iOS), an explanatory error is shown.
  5. Sign-out shows a confirm dialog, signs out, and lands on `/signin`.
- **Expired session during an upload:** when the refresh fails, the queue parks the job on `waiting-auth` and goes on after the next sign-in (`core/upload/upload_step_rules.dart`, `_drain`). After 8 parks the job is `failed`.

### 2. Asset Library (List & Detail)

#### Feature: Local asset list with live status

- **Screens/Components:** `features/assets/presentation/asset_list_screen.dart`, `features/assets/presentation/asset_providers.dart` (`assetTickProvider` stream), `features/assets/data/local_asset_repository.dart` (`LocalStore` `assets` collection)
- **User flow:**
  1. Signed-in user lands on `/`: a 2-column grid of the user's own scans (filtered by `ownerId`), newest first, live-updating from the `LocalStore` watch stream.
  2. Each card shows a thumbnail (or placeholder icon), name, relative creation date, and a status badge when not `ready`: "Capturing", "Stitching…", "Uploading…" (pendingCloudStitch), "Failed".
  3. Pull-to-refresh re-reads local state; a load error shows "Could not load your scans." with Retry.
  4. Empty state explains the flow: "Stand in the middle of a room, tap Scan, and follow the dots until every angle is captured."
  5. App bar: Settings (→ `/settings`), Sign out (→ confirm dialog). FAB "Scan a room" → `/capture`.
  6. Tap a card → `/asset/:id`.
- **User story:** "As a photographer, I want to see all my scans with their processing state, so that I know which ones are ready to share."
- **Expected behavior:**
  - Only the signed-in owner's assets appear; cards update in place when status/thumbnail change (queue writes re-emit the stream).
  - Badges have white text on a dark fill (`AppColors.ink`), or on `AppColors.dangerStrong` for "Failed"; ready=no badge.
  - Deleted assets disappear from the list without a restart.
- **Acceptance criteria:**
  1. Two scans for the same user render in newest-first order with correct badges.
  2. A status change (stitching → ready) updates the card without user interaction.
  3. Tapping a card navigates to the matching `/asset/:id`.
  4. Sign-out from the app bar signs out after confirmation.
- **Known gap:** the empty-state text is a fixed English string (`asset_list_screen.dart`). It is not in Hindi.

#### Feature: Asset detail hub (actions + delete + retry)

- **Screens/Components:** `features/assets/presentation/asset_detail_screen.dart`, `features/assets/presentation/asset_providers.dart` (`assetProvider`)
- **User flow:**
  1. Open `/asset/:id`: hero panorama preview (local file or placeholder), name, and the state of the scan. A standard capture shows a status line ("Preparing panorama…", "Virtual tour ready", "Upload could not be completed. Your panorama is saved on this device."). A guided capture shows `CloudRefineCard`, a gallery upload shows `IntakeProgressCard`, and a 3D world shows `WorldStatus`.
  2. Action list (`widgets/asset_detail_actions.dart`): **View 360°** (the filled button) and **Share link** stand side by side for a published tour (`ScanAsset.canViewTour`); **Rooms**, **Floor plan** and **Analytics** need `remoteTourId`, and for a gallery upload also a published tour. An action that cannot run is not drawn. While the tour is not published, one line says "You can view and share this tour once it is published."
  3. When the status of a standard capture is `failed`, a banner shows the last error and "Retry upload": it sets an unpublished asset back to `stitching`, enqueues the upload again (`repo.enqueueUpload`) and shows "Retrying upload…", or "Could not retry the upload." when that throws.
  4. Delete → confirmation dialog ("Delete this scan?") → `deleteAsset` waits for a running upload step and deletes the remote tour first, then the local records, upload jobs, rooms and files, also the guided-capture session folders of the asset and its guided rooms (only direct children of `<docs>/captures`); it navigates back to `/`. When the server does not confirm, the asset stays with `deletePending`, the text "Deletion is not confirmed. The link can still work." and a retry (`data/pending_delete.dart`).
- **User story:** "As a photographer, I want one screen that tells me the state of a scan and lets me view, share, extend, or delete it."
- **Expected behavior:**
  - An action appears only when its precondition is met; no row is drawn disabled.
  - Retry continues the upload from the step where it stopped. It never stitches again.
  - Delete removes the remote tour, then `assets` + `rooms` + `upload_queue` entries and the local panorama, thumbnail and frames.
- **Acceptance criteria:**
  1. A `failed` asset shows Retry upload; tapping it flips status to `stitching` and enqueues a job.
  2. The rooms, floor plan and analytics rows are absent while `remoteTourId == null`; view and share are absent, with one hint line, until the tour is published.
  3. Delete confirmation cancels on Cancel and, on confirm, removes the card from the list and returns to `/`.
- **Known gap:** a stitch failure is a dead end: `StitchPipeline.stitchAndUpload` marks the asset `failed` with no panorama, and "Retry upload" only starts the upload, which then fails with "The panorama file is missing or changed. Please re-capture." No screen calls `retryStitch` (TD-025).

### 3. Guided 360° Capture

#### Feature: Capture entry (guided capture or legacy screen)

- **Screens/Components:** `core/router.dart:96-110`, `features/capture/presentation/capture_entry_screen.dart`, `widgets/mode_picker_sheet.dart`, `data/capture_mode_store.dart`, `core/env.dart:82-83`
- **User flow:**
  1. `/capture` opens `CaptureEntryScreen` as a fullscreen dialog with `assetId` and `propertyId` (a non-integer `propertyId` gives no property).
  2. The entry screen opens the legacy screen (next features) when the kill switch `GUIDED_CAPTURE` is `false` (default `true`), when the capture capability is unknown or fails (Android, simulators), or when no capture mode can run on this phone (capture_entry_screen.dart:38-51).
  3. Otherwise it first looks for an interrupted guided capture (see "Resume an interrupted guided capture"), then picks the mode: a stored mode that can run opens guided capture with a "Change" chip; with no stored mode, or a stored mode that cannot run, the "Choose a capture mode" sheet asks (capture_entry_screen.dart:105-110, 176-205).
- **User story:** "As a photographer, I want the app to use the best capture this phone supports, and to ask me which mode I want, so that I control the trade-off between speed and quality."
- **Expected behavior:** The app never picks a mode for the user: only a tap on the sheet saves it (key `capture_mode_last`). "Change" before the first photo ends the session and asks again. A mode that cannot run on the phone is disabled on the sheet with its reason.
- **Acceptance criteria:**
  1. With `GUIDED_CAPTURE=false`, `/capture` opens the legacy screen.
  2. On a first run with a runnable mode, the sheet shows and nothing is saved until the user taps a mode.
  3. With a stored runnable mode, guided capture opens in that mode with the "Change" chip.
- **Known gap:** `GUIDED_CAPTURE` is on by default, but no device has run the guided flow (device NOT-RUN). The M5 device gate, which chooses a recommended mode, is open.

#### Feature: Guided capture (iPhone, Precise or Quick)

- **Screens/Components:** `guided_capture_screen.dart`, `guided_capture_controller.dart`, `guided_capture_core.dart`, `guided_capture_state.dart`, `guided_save.dart`, `widgets/guided_preview.dart`, `widgets/world_target_overlay.dart`, `widgets/coverage_sphere.dart`, `widgets/pivot_ring.dart`, `widgets/guided_results_sheet.dart`, `widgets/capture_review_sheet.dart`, `domain/stitching/preview_stitcher.dart`, plugin `packages/pano_capture`
- **User flow:**
  1. The user picks "Precise" ("Main lens with ARKit tracking. More photos, and a check that the phone stays in one spot.") or "Quick" ("Ultra-wide lens with the motion sensors. Fewer photos, so it is faster.").
  2. "Starting the camera…" → a live camera preview with dots fixed on the room, a coverage sphere and, in Precise mode, a pivot ring ("Keep the phone in the same spot"). Before the first photo the app locks exposure, white balance and focus; where iOS allows, it snaps the exposure for 50 Hz light ("Exposure locked. The 50 Hz flicker guard is not applied" when it cannot).
  3. The phone takes each photo automatically when it is on the dot and still; a haptic fires on each new photo (guided_capture_screen.dart:148). The floor photo is last: "Step back for the floor photo".
  4. "Checking your photos…": a background isolate stitches the preview photos into a 4096×2048 panorama and a thumbnail (preview_stitcher.dart:47-48) and checks the overlaps.
  5. "Check the result" shows "{percent}% of the room is covered" and the counts of weak and skipped photos. When coverage, isolated or skipped photos are flagged, "Re-shoot N photos" is the main action and "Use anyway" is the other choice. When only the seam check (residual) flags photos, the text says they "may not line up", "Continue" is the main action and "Re-shoot" is optional (guided_results_sheet.dart:8-30, 58, 160-179).
  6. The name sheet (`CaptureReviewSheet`, with the preview photos and the preselected property for a new tour) saves the capture. A new tour returns to `/`; a room returns to `/asset/<id>/rooms`.
- **User story:** "As a photographer with an iPhone, I want the app to take the photos for me and check the result before I leave the room, so that I do not come back for a re-shoot."
- **Expected behavior:**
  - The saved asset uses the session id as its id, status `stitching`, `panoramaPath` = the preview stitch, and `captureLogDir` = the session folder. `enqueueUpload` (tour) or `enqueueRoom` (room) starts its capture session; the guided session record is cleared last (`guided_save.dart`).
  - The preview stitch stays on the phone. The queue sends the full-size photos and their measurements, and the server stitches them (see "Guided capture session" in section 5).
  - A save retry keeps the saved tour or room with its upload state (`remoteTourId`, `remoteSceneId`, `status`), so an upload that ended is not sent again and the remote ids stay. The retry merges into the stored record in one locked step (`LocalStore.update`), so an upload step that writes the record during the save is also kept (guided_save.dart:106-140).
  - The guided capture screen is portrait only: it locks the orientation while it is shown and removes the lock at exit, so the dots stay on the camera image (guided_capture_screen.dart:77-104). On an iPad with multitasking, iOS does not apply the lock (TD-034).
  - When the app goes to the background during a camera phase, the capture is suspended ("Capture paused"); on return the user lines up again (guided_capture_core.dart:28-30, 111).
  - Errors: no camera or motion permission → "Camera and motion access are needed. Allow them in Settings." with Open Settings and Retry (back from Settings, Retry starts again; when access is refused during a shot, Retry resumes the photos taken so far); a failed check or save → Retry; a camera that cannot start during a resume → Retry or Discard (guided_capture_screen.dart:189-235).
  - All texts are in English and Hindi.
- **Acceptance criteria (unit and widget tests; device NOT-RUN):**
  1. A full capture reaches "Check the result" with the coverage percent.
  2. A skipped or coverage-weak photo makes "Re-shoot" the main action; a re-shoot in the same session replaces only those photos.
  3. Save creates one asset (or room) with `captureLogDir` set and queues its upload.
- **Known gap:** the seam check can miss a photo that is about 4° off and can flag a good photo in a high-contrast room; for this reason it is advice only (TD-024, guided_results_sheet.dart:8-13).
- **Known gap:** device behaviour is NOT-RUN: live preview, dot alignment, ARKit pivot limits in real hands, auto-shutter feel, the 50 Hz snap result and the preview stitch time on a phone (VM times: Precise about 2.0 s, Quick about 2.5 s). The Hindi text has no native-speaker review.

#### Feature: Resume an interrupted guided capture

- **Screens/Components:** `capture_entry_screen.dart:105-155`, `guided_resume.dart`, `guided_run_resume.dart`, `capture_session_persistence.dart`
- **User flow:**
  1. The user opens `/capture` after a guided capture stopped before save (app killed or crashed).
  2. A dialog "Resume previous capture?" offers "Discard" and "Resume". A tap outside does not close it.
  3. "Resume" opens guided capture in the stored mode only. "Line up again": the user stands where they stood, points the phone at the shown photo, holds still and taps "Continue" (Continue needs a still phone).
  4. "Discard" deletes the session folder and starts a new capture.
- **User story:** "As a photographer, I want to continue a capture after the app stops, so that I do not shoot the room again."
- **Expected behavior:** The offer shows when `/capture` opens, not at app launch. A stored mode that cannot run, or a failed resume, shows a message and offers a new capture. The session file is replaced in one step on each write, so a kill during a write leaves the old file. A kill right after the first photo is written still gives the offer.
- **Acceptance criteria (unit and widget tests; device NOT-RUN):**
  1. A stored guided session gives the resume dialog on the next `/capture`.
  2. Discard removes the session folder; Resume opens the stored mode at the line-up step.
- **Known gap:** re-anchor accuracy after a real process kill on a phone is NOT-RUN.

#### Feature: Legacy 16-shot guided capture with auto-shutter

- **Screens/Components:** `features/capture/presentation/capture_screen.dart`, `features/capture/presentation/capture_controller.dart`, `features/capture/presentation/widgets/target_overlay.dart`, `features/capture/domain/capture_targets.dart`, `features/capture/domain/orientation_engine.dart`, `core/permissions/permission_rationale.dart`, `widgets/capture_error_text.dart`
- **Scope:** Android, iPhones where no guided mode runs, and builds with `GUIDED_CAPTURE=false` (see "Capture entry").
- **User flow:**
  1. `/capture` opens as a fullscreen dialog; camera permission requested (Android shows a "Camera access" rationale dialog before the system prompt; `capture_screen.dart:68`, `permission_rationale.dart:41`); denied → "Camera access is required to scan a room." with "Open Settings".
  2. Back camera initializes at 1080p (`ResolutionPreset.high`), session dir created under `Documents/captures/<timestamp>`, orientation engine (accelerometer + magnetometer, low-pass filtered, yaw zeroed at start) starts streaming at ~30 Hz.
  3. Overlay shows the current target dot (16 targets: 8 horizon @ 45°, 4 up @ +45°, 4 down @ -45°), a center reticle, ghost dots for upcoming targets, and an edge arrow when the target is off-screen. Text instructions: "Turn left/right", "Tilt up/down", "Hold the phone upright" (roll > 15°), "Hold…".
  4. When the phone is aimed within 5° of the target and stable (±2° over the recent window), a 400 ms dwell ring fills and the frame auto-captures; manual shutter and "Skip" are always available. A haptic fires on every saved frame.
  5. After the 16th target (or skipping the last with ≥4 frames) the review sheet appears: frame strip, name field ("Living room"), "Save scan". For a new tour (not a room) the sheet also shows an optional "Linked property" picker (`widgets/property_picker.dart`, `GET /properties/me`; hidden when the user owns no listing). The pick is stored on `ScanAsset.propertyId` and sent as `property_id` on `POST /tours`. With `/capture?propertyId=<n>` (for example from a "Create 360 tour" link) the picker preselects that property. Save is disabled only while the first list load runs with a preselect; an id that is not in the user's list, or a load error, leaves the tour unlinked with the note "This property is not in your list. The tour stays unlinked." (capture_review_sheet.dart:14-16, 57-125, 235). The guided capture uses the same sheet. With <4 frames it stays aiming with "Need N more shots — turn toward an uncovered area".
  6. "Save scan" (existing asset context: "Add room") creates a `ScanAsset`/`Room` locally with `status: stitching`, then kicks off stitching + upload in the background (`unawaited`) and returns to `/` (or to `/asset/:id/rooms` for a room).
  7. App backgrounding pauses the camera + orientation stream; resume re-initializes them.
- **User story:** "As a photographer, I want to be guided through a complete room capture in under a minute, so that I never miss a coverage angle."
- **Expected behavior:**
  - Exposure locks after the first frame to keep seams consistent (best-effort).
  - Shutter pose is read *before* `takePicture()` so the recorded yaw/pitch matches the frame (`capture_controller.dart` `captureFrame`).
  - Frames and orientations are saved in parallel lists (`framePaths`, `frameOrientations`) and persisted as part of the asset/room record.
  - Camera errors show a plain, localized text (English or Hindi; never the platform message) with Retry (`widgets/capture_error_text.dart`).
- **Acceptance criteria:**
  1. Capturing all 16 targets with ≥4 frames reaches the review sheet with 16 thumbnails.
  2. Skipping every target still allows finishing with ≥4 frames; with <4 the app demands more shots.
  3. Manual shutter captures at any time and increments the frame count.
  4. Save creates a local asset named from the field ("Untitled room" fallback) with status `stitching` and returns to `/`.
  5. Backgrounding during capture does not crash; resuming restores the camera preview.

#### Feature: Add a room to an existing tour (capture-in-asset mode)

- **Screens/Components:** `capture_screen.dart` (`intoAssetId`), `capture_controller.dart` (`saveScan`), `domain/stitch_pipeline.dart` (`stitchRoomAndUpload`), `tours/presentation/room_list_screen.dart` (entry)
- **User flow:**
  1. From `/asset/:id/rooms` tap "Add room" → `/capture?assetId=<id>`.
  2. Capture proceeds identically; the review sheet says "Name this room"; Save creates a `Room` (uuid, `remoteSceneId` null) in the `rooms` collection, stitches in the background, then `enqueueRoom` uploads it with the same private steps as the main panorama, from `pUpload` on. The app returns to the room list.
- **User story:** "As a photographer, I want to add extra rooms to an existing tour, so that one property becomes a walkable multi-room tour."
- **Expected behavior:**
  - The room job waits until the asset has a tour and the main scene exists (`_startPanorama`, `_captureStep`). The client sends no `order_index`: the server appends the scene.
  - A new tour is published only after the pictures of its added rooms passed the privacy check too (`_roomPrivacyPending`).
- **Acceptance criteria:**
  1. Saving a room adds a tile to `/asset/:id/rooms` and eventually shows "Uploaded".
  2. The room's panorama uploads to the same tour as the main asset.
- **Failure surfacing:** a room can fail at two points and both are visible. A stitch failure, before any queue job exists, records `status: 'failed'` and `lastError` on the `Room` (`stitchRoomAndUpload`); an upload failure does the same from the queue (`_failPanorama`, `_failCapture`). The room tile reads the room and its job, so no room stays on "Uploading…", and delete is always available.

#### Feature: Capture lab (dev tool, tours v2 WS1 M1.0)

- **Screens/Components:** `capture_lab_screen.dart`, `capture_lab_controller.dart`, `data/pano_frame_mapping.dart`, `data/capture_log_writer.dart`, `domain/capture_log.dart`, `domain/pose_conversion.dart`, plugin `packages/pano_capture`; entry tile in Settings.
- **User flow:**
  1. Settings → "Capture lab" (shown only in debug builds or with `--dart-define=CAPTURE_LAB=true`) → `/capture-lab`.
  2. Pick mode A (ARKit + main lens, iOS 16+) or B (ultra-wide + gyro); a mode this phone cannot run is disabled with the reason. Optional "Tripod reference capture" toggle.
  3. Start → the plan comes from the real lens intrinsics (portrait hold) plus a nadir shot. The screen shows the target, the current yaw/pitch and the difference, and the tracking state. Lock fixes exposure, white balance and focus. Capture takes one still; Skip moves to the next target.
  4. Finish & share → `session.json` (capture log v1) and the frames are zipped and the share sheet opens (AirDrop to a Mac). Discard stops without saving.
- **User story:** "As the 360Ghar team, I want pose-tagged captures from real iPhones, so that we can measure stitch quality per capture mode before building the production capture UX."
- **Expected behavior:** No camera preview (numeric guidance only). After Lock, the screen shows the lock result: "50 Hz snap" or "no 50 Hz snap", the exposure time in ms, the ISO and a note (capture_lab_screen.dart:148-149). Frame times count from the first pose of the session. `exposure` is null unless duration and ISO are both positive. A failed shot shows the error and keeps the session.
- **Acceptance criteria:**
  1. The zip replays with `360ghar-backend/scripts/replay_capture.py` (end-to-end check in `docs/VERIFICATION_LOG.md`).
  2. `session.json` has one frame per shot, with the target index of the plan.
- **Known gap:** not yet run on a physical iPhone (M5 device gate).

### 4. Stitching & Processing

#### Feature: On-device stitch

- **Scope:** captures from the legacy 16-shot screen. A guided capture makes its own preview stitch (see "Guided capture").
- **Screens/Components:** `capture/domain/stitch_pipeline.dart`, `capture/domain/stitching/stitcher_service.dart`, `settings/domain/processing_preference.dart`, `core/models/models.dart` (`AssetStatus`)
- **User flow:**
  1. After Save, `StitcherService.stitch` runs in the background. Rung 1 always runs: a pure-Dart blend in an isolate places each frame by its yaw, pitch and roll on a 2048×1024 canvas.
  2. Rung 2 is an OpenCV stitch (frames downscaled to 1600 px, 90 s timeout). It replaces the blend only when the blend does not cover the sphere and OpenCV is as complete and sharper (`openCvWins`). Settings → Processing → "Quick blend" skips it; the stored key of this choice is still `cloudFirst`.
  3. The panorama, a 640 px thumbnail and the capture metrics (coverage, seam, exposure, sharpness) are stored on the asset. Then the upload starts.
- **User story:** "As a photographer, I want stitching to always produce a panorama, so that a capture is never wasted on a device that is too slow."
- **Expected behavior:**
  - The panorama is equirectangular 2:1 (the web viewer's expected format).
  - The raw frames of a legacy capture never leave the phone, and the server never stitches them again: only the stitched panorama is uploaded.
  - A blend result saves the status `pendingCloudStitch`, an OpenCV result `stitching`. Both mean "stitched, upload not finished"; the first name is from an older pipeline.
- **Acceptance criteria:**
  1. With "Refine on this phone", a capture produces a panorama also when OpenCV fails or times out.
  2. With "Quick blend", no OpenCV attempt happens.
  3. Stitch output is 2:1; a thumbnail file exists next to the panorama.
  4. When the stitch itself throws (for example a frame file is missing), the asset or the room is marked `failed`. When only the upload could not be queued, the panorama and the status stay and the next app start queues it.

### 5. Upload Queue & Background Reliability

#### Spatial processing after publication

When spatial AI is enabled, the queue can request room connections after publishing. See `mobile/app/lib/core/upload/upload_spatial.dart`, `upload_queue.dart` and `mobile/app/test/spatial_ai_queue_test.dart`.

1. Send `POST /ai/tours/{tour_id}/connect-spatial` without a body or query parameters. Keep the local scene and capture measurements on the asset.
2. Save the job ID and the next poll or retry deadline. Reopening the app or asking the queue to run again before that deadline must restore at most one alarm for the job and make no early request. Disposing the queue or changing accounts cancels pending alarms.
3. A transport failure consumes a separate retry allowance. The queue tolerates 60 pending responses and fails on the next one. Completion records the quality score when supplied. A spatial failure leaves the published tour intact.

#### Feature: Persistent, resumable upload queue

- **Screens/Components:** `core/upload/upload_queue.dart` and its parts (`upload_pipelines.dart`, `upload_transfer.dart`, `upload_capture_session.dart`, `upload_follow.dart`, `upload_private.dart`), `upload_step_rules.dart`, `upload_sweep.dart`, `core/storage/local_store.dart` (`upload_queue` collection), `core/api/backend_api_v2.dart`, `core/api/r2_transfer.dart`, `main.dart` (startup pump)
- **User flow (standard capture):**
  1. Saving a scan or a room stores a job (`id = assetId`, kind `asset`, or `id = room-<roomId>`, kind `room`). The first pass turns it into a private job (`_startPanorama`), which runs `createTour → pUpload → pCreate → csFollow → csVerify`; a room starts at `pUpload`.
  2. `createTour` (`POST /tours` with an `Idempotency-Key`) makes an unlisted draft. `pUpload` asks for a private ticket (`POST /tours/{id}/uploads`, kind `pano_original`), sends the file to storage in one PUT or in parts, and confirms it (`POST /tours/{id}/uploads/complete`).
  3. `pCreate` (`POST /tours/{id}/scenes/from-uploads`) creates the scene and starts the server job that blurs faces and number plates and makes the web picture. `csFollow` polls `GET /ai/jobs/{id}` until it ends.
  4. `csVerify` reads the tour again, checks that the scene shows the processed picture, publishes a new tour (`POST /tours/{id}/publish`) and stores the scene id, the picture URL and the share code. The asset becomes `ready`.
- **User flow (guided capture session):**
  1. The job runs `csCreate → csFrames → csComplete → csFollow → csVerify → csPublish`. `csCreate` opens a session (`POST /capture-sessions`) from the log on the phone; `csFrames` sends each full-size photo with a private ticket (kind `capture_frame`) and registers it with its pose; `csComplete` starts the stitch on the server, which costs credits (`pano_stitch_v3`, 5 credits; `360ghar-backend/app/services/tour_credits/costs.py`).
  2. `csFollow` waits for the stitch and then for the privacy step. `csVerify` and `csPublish` work as above.
  3. A failure keeps the preview on the phone. `CloudRefineCard` offers "Use current panorama" and, when it can help, a retry: a failed stitch asks for consent because a new stitch costs credits; a failed privacy step is free (`csRetryImage`).
- **Rules for both:**
  1. `enqueue` keeps one job per asset; a `failed` job goes on at its resume step with `attempts = 0`. One drain runs at a time, and each step is saved before the next.
  2. A 4xx other than 401, 408 and 429 fails the job at once. Anything else waits and tries again (10 s … 5 min, `Retry-After` honoured), up to 8 attempts. A 401 from the API, or a deactivated account, parks the job on `waiting-auth` and spends no attempt; after 8 parks it fails. A 401 or 403 from storage signs a new ticket. The stored error is a fixed text or a machine code, never server text.
  3. The queue runs again when the network returns, at app start and after each sign-in. At start and after sign-in `sweepStuckUploads` first enqueues again, or fails, the assets and rooms that a process kill left without a job. The queue runs only the jobs of the signed-in account.
  4. An asset detail screen shows the last error with "Retry upload", or the state of the guided session with the count of photos sent.
- **User story:** "As a photographer, I want uploads to survive a crash or a dead zone, so that a finished capture is not lost to a flaky connection."
- **Expected behavior:**
  - The app never sends an unprocessed picture to public storage. A tour is published only after the processed picture is checked.
  - A signed URL is never stored. After a restart the job asks the server whether the file arrived before it uploads again.
  - A job from an older version (steps `presign`, `putCloudinary`, `confirm`, `createScene`, `publish`, `uploadFrames`, `requestStitch`) goes through `_startPanorama` too: it keeps the tour and scene ids, drops the old signature, and goes on with the private steps. `resumeStep` still knows the old names for this reason.
  - A guided preview that an older version saved without a session stays private on the phone (`_holdPreview`).
  - A job with a scene id never creates a second scene, and a job with a tour id never creates a second tour.
  - A changed or replaced scene stops the job (`SCENE_IMAGE_REPLACED`), so the app never publishes a picture that it did not make.
  - Deleting an asset drops its queue jobs before its files (`local_asset_repository.dart`).
- **Acceptance criteria (tests: `private_panorama_test.dart`, `capture_session_queue_test.dart`, `upload_queue_test.dart`, `upload_step_rules_test.dart`, `upload_sweep_test.dart`):**
  1. A job killed after `createTour` goes on at `pUpload` with the same `tourId` after restart.
  2. A failed asset job is retryable from the detail screen and its attempts reset.
  3. Enqueueing the same asset twice produces one active job.
  4. Deleting an asset removes its job and its rooms' jobs.
- **Known gap:** the detail screen shows "Preparing panorama…" for the whole upload of a standard capture: its texts per upload step (`_uploadingLine`) and its progress bar still wait for the old step names, and only a gallery upload gets the status `uploading`.

### 6. Tour Management (Rooms & Hotspots)

#### Feature: Room list (multi-room tour)

- **Screens/Components:** `features/tours/presentation/room_list_screen.dart`, `features/assets/data/local_asset_repository.dart` (`rooms` collection)
- **User flow:**
  1. `/asset/:id/rooms` lists the main capture (surfaced as "<name> (main)") plus all saved rooms, newest last; each tile shows a panorama thumbnail and its upload state — "Uploaded", "Uploading…", "Paused — sign in to resume" (queue job held on `waiting-auth`) or "Upload failed" — plus a Retry/Sign-in control for the two stalled states and a delete button on every non-main room.
  2. "Add room" → `/capture?assetId=…`. Tap an uploaded room (the main room too) → hotspot editor at `/asset/:id/scenes/:sceneId/hotspots` (the backend scene id). Empty state (no rooms) explains walkable tours and offers "Add room".
  3. Delete room → confirm dialog → `deleteRoom` calls `DELETE /scenes/:id` first (a failed delete shows the reason and the room stays; 404 counts as gone), then removes the local record + panorama file. The server removes hotspots that pointed at the scene.
- **User story:** "As a photographer, I want to manage the rooms of a property, so that a tour covers every room."
- **Expected behavior:**
  - The main capture is scene 0 and is never deletable from this screen.
  - Rooms without `remoteSceneId` are not tappable (hotspot editing requires an uploaded scene).
  - A room can always be deleted, whatever its upload state — a room the user cannot clear is worse than one deleted by mistake.
- **Acceptance criteria:**
  1. A freshly saved room appears as "Uploading…" and flips to "Uploaded" once its scene is created.
  2. Deleting a room removes it from the backend first, then from the list.
  3. A room whose upload terminally fails (8 attempts, or 8 auth holds with a dead session) reads "Upload failed" with Retry — never "Uploading…" forever.
  4. Re-enqueuing a room that already has a `remoteSceneId` is a no-op: it never creates a second scene.

#### Feature: Hotspot placement (web embed in edit mode)

- **Screens/Components:** `features/tours/presentation/hotspot_editor_screen.dart`, `core/api/backend_api.dart` (`createHotspot`, `updateHotspot`, `getHotspots`, `deleteHotspot`), `core/env.dart` (`viewerBase`)
- **User flow:**
  1. Tap a room in the list → `/asset/:id/scenes/:sceneId/hotspots`: a WebView loads `${viewerBase}/embed/<tourId>?editmode=1&minimal=1` with a JavaScript bridge injected (`FlutterBridge`).
  2. The user taps a doorway in the panorama; the embed posts `panoramaClick {yaw, pitch, sceneId}` (degrees), which the bridge relays.
  3. A bottom sheet lists candidate destinations (every uploaded room plus the main scene, minus the scene the hotspot sits in); if none exist, a snackbar says "Add another room first: a hotspot needs somewhere to go."
  4. On selection, angles are clamped (±180° yaw, ±90° pitch) and `POST /scenes/<sceneId>/hotspots` creates a navigation hotspot (`type: navigation`, `target_scene_id`). The main scene is an ordinary destination with its stored backend id (`ScanAsset.remoteSceneId`).
  5. Success → "Hotspot to 'X' placed" snackbar + WebView reload so the marker appears immediately; failure → error snackbar.
- **User story:** "As a photographer, I want to link rooms by tapping doorways, so that visitors can walk the property in the browser."
- **Expected behavior:**
  - Webview load failures show a retryable error surface.
  - Hotspots are created only against real backend scene ids.
- **Acceptance criteria:**
  1. Tapping the panorama with ≥1 other uploaded scene creates a hotspot and the embed reloads showing it.
  2. With zero other scenes, no API call happens and the explanatory snackbar shows.
  3. A network error on create shows an error snackbar and re-enables placement.
- **List, edit, delete:** the panel under the panorama lists every hotspot of the scene (all `CursorPage` pages). Edit destination is offered for navigation hotspots only (the server drops a target on any other type) and is one `PATCH /hotspots/:id` (`target_scene_id`, `title`); a failed PATCH leaves the hotspot as it was and shows the server's reason, and an answer whose `target_scene_id` is not the chosen scene is shown as a failure. Delete asks first, then `DELETE /hotspots/:id`; a failed delete reads the list again. A hotspot whose stored position is invalid still lists.

### 7. Floor Plans & LiDAR

#### Feature: Floor plan gallery

- **Screens/Components:** `features/tours/presentation/floor_plan_screen.dart`, `core/api/backend_api.dart` (`getFloorPlans`, `generateFloorPlan`), `core/models/api_dtos.dart` (`FloorPlanDto`, `FloorPlanMarkerDto`)
- **User flow:**
  1. `/asset/:id/floorplan` (needs `remoteTourId`) fetches `GET /tours/:id/floor-plans` and renders each plan (name, "Floor N", cached network image) in a list. The list reads every `CursorPage` page of the floor-plans table.
  2. **Generate from tour**: the app-bar action (or the empty state's "Generate from tour" button) posts `POST /tours/:id/floor-plans/generate` with no body, refetches the list and snackbars "Estimated from your rooms and doorways — schematic, not to scale." A failure shows the server's reason (e.g. "A floor plan needs at least two scenes.").
  3. **Markers**: each stored marker (`x`/`y` percentages) renders as a numbered pin on the drawing, and the legend under it lists the same numbers with the marker's label (or "Room N"). Tapping a pin or a legend row opens that scene's hotspot editor (`/asset/:id/scenes/:sceneId/hotspots`).
  4. Empty → "No floor plan yet." with the generate button; the text also says a measured plan added in the web editor shows here.
- **User story:** "As a photographer, I want to attach a measured floor plan to a tour, so that buyers see real room dimensions."
- **Expected behavior:**
  - Image load failures show "Image unavailable"; API errors show the error text.
  - A pin's centre sits at the stored percentage of the drawing, and a bad `x`/`y` is clamped to the image instead of escaping it.
  - Generating replaces the previous AI-estimated plan; it never claims a measured plan was generated.
- **Acceptance criteria:**
  1. A tour with floor plans renders one entry per plan, with its markers numbered on the image and named in the legend.
  2. A marker opens the hotspot editor of the scene it points at.
  3. A tour without plans shows the empty state with the "Generate from tour" action, and running it lists the new plan.
  4. A generation failure keeps the list and shows the server's reason.

#### Feature: LiDAR room scan (Apple RoomPlan)

- **Screens/Components:** `features/lidar/presentation/lidar_scan_screen.dart`, `app/packages/lidar_scanner/`
- **User flow:**
  1. `/lidar` checks capability (`LidarScanner.checkCapability`); unsupported devices get "LiDAR not available on this device." with a "Use guided photo scan" CTA → `/capture`.
  2. "Start scanning" launches the native RoomPlan session; the app shows live instruction, progress bar, and wall count from `scanEvents`.
  3. "Finish scan" (or the native Done button) → `stopScan` → measurements list (label, meters, "±2 cm" lidar accuracy or "estimate").
  4. "Share 3D scan" shares the USDZ via the system sheet; "Scan again" restarts.
- **User story:** "As a photographer on a Pro iPhone, I want true-to-scale room measurements, so that listings can show real dimensions."
- **Expected behavior:**
  - Popping the screen mid-scan stops the native session (camera release).
  - Errors (start/session/stop) surface as inline error text.
- **Acceptance criteria:**
  1. Unsupported device shows the fallback screen, not a crash.
  2. A completed scan lists measurements with accuracy labels and can share the USDZ.
- On supported Apple devices, use the RoomPlan JSON to review an estimated plan. Confirm the current metric geometry before building. The native USDZ share is a separate action.


### 8. Publishing & Sharing

#### Feature: Publish tour + public link, QR code, embed code

- **Screens/Components:** `features/share/presentation/share_screen.dart`, `features/share/data/api_share_repository.dart`, `features/share/domain/embed_code.dart`, `core/models/models.dart` (`ShareLink`)
- **User flow:**
  1. `/asset/:id/share` (needs `remoteTourId`): `ApiShareRepository.createLink` reuses the asset's `shareCode` if present; otherwise `POST /tours/:id/publish` mints it, and the code is persisted back to the asset.
  2. The public link uses `/v/<code>` and opens the web viewer. If the server omits the short code, the app shows a publish error and offers a retry.
  3. "Share" opens the system share sheet with the link; "Copy link" copies it; QR code loads from `GET /tours/:id/qr-code` (rendered as bytes; "QR unavailable" on error).
  4. The embed section shows a generated iframe (`generateEmbedCode(tourId)`: `src="${viewerBase}/embed/<tourId>"`, width 100%, height 480, allowfullscreen, sandbox, lazy-loading, `style="border: none; border-radius: 8px;"`), copyable.
  5. Publish failures surface as "Could not publish the tour. Check your connection and try again." with a Try again button (`SharePublishException`).
- **User story:** "As a photographer, I want a shareable link, QR, and embed snippet for every tour, so that I can put the tour in front of clients in any channel."
- **Expected behavior:**
  - Publishing happens once: a persisted `shareCode` is never re-published.
  - The link is selectable (long-press copy) and opens any device's browser.
- **Acceptance criteria:**
  1. First visit to Share with no `shareCode` calls `POST /tours/:id/publish` once and persists the code.
  2. Second visit uses the persisted code with no API call.
  3. Copy link / copy embed code show snackbar confirmations.
  4. A publish network failure shows the friendly error and allows retry (invalidate).

### 9. Tour Viewing (Embed)

#### Feature: In-app WebView viewer

- **Screens/Components:** `features/viewer/presentation/viewer_screen.dart`, `core/env.dart` (`viewerBase`)
- **User flow:**
  1. From the asset detail "View 360°" → `/asset/:id/view`: a WebView loads `${viewerBase}/embed/<tourId>?minimal=1&branding=0` — the same chromeless renderer the public share link uses. The viewer has one mode only; the old 3D mode is removed, and legacy `view3d` deep links open this viewer too.
  2. While `remoteTourId` is missing, the screen shows a spinner ("still loading") or "This tour is still uploading…"; terminal states show an actionable "not available to view yet" message.
  3. Load errors show "Could not load the tour." with Retry (reloads the same tour id); main-frame errors only.
- **User story:** "As a photographer, I want to preview exactly what my client will see, so that I can verify the tour before sharing it."
- **Expected behavior:**
  - The load is kicked off once per tour id (`_loadStarted` guard), from `didChangeDependencies` or a provider listener — never from `build`.
- **Acceptance criteria:**
  1. A ready asset with a tour id loads the embed and clears the loading spinner on page finish.
  2. Retry after a web-resource error reloads the same URL.

### 10. Analytics

#### Feature: Tour view analytics

- **Screens/Components:** `features/analytics/presentation/analytics_screen.dart`, `features/share/data/api_share_repository.dart` (`getAnalytics`)
- **User flow:**
  1. `/asset/:id/analytics` (needs `remoteTourId`) fetches `GET /tours/:id/analytics` and maps `total_views` → Views, summed `session_durations` → Time spent (formatted s/m/h), summed `hotspot_clicks` values → "Hotspot clicks" (taps on hotspots inside the tour; the backend has no "showing request" event).
  2. Zero views → a CTA card "Share your tour to start getting views." → `/asset/:id/share`.
  3. Pull-to-refresh invalidates and re-fetches; API errors show "Analytics unavailable".
- **User story:** "As a photographer, I want to see how many people opened my tour and how long they stayed, so that I can prove engagement to clients."
- **Expected behavior:**
  - Stats render as three cards with labels and details; refresh works without leaving the screen.
- **Acceptance criteria:**
  1. A tour with data renders Views, Time spent, and Hotspot clicks from the API payload fields.
  2. A zero-view tour shows the share CTA linking to the share screen.
  3. Pull-to-refresh re-fetches from the backend.

### 11. 3D World Generation

Removed with splat removal: the generate-3d screen, `POST /tours/:id/generate-3d` (the backend route is gone), the `processing3d` status and `model3dUrl`.

### 12. Settings & Processing Preferences

#### Feature: Language (System default, English, Hindi)

- **Screens/Components:** `features/settings/presentation/settings_screen.dart:33-34`, `:186-217`, `features/settings/domain/locale_preference.dart`, `lib/l10n/app_en.arb`, `lib/l10n/app_hi.arb`; iOS `Info.plist` (`CFBundleLocalizations` en, hi) and `hi.lproj/InfoPlist.strings`; Android `values-hi/strings.xml`
- **User flow:**
  1. `/settings` shows a "Language" card: "System default", "English", "हिन्दी".
  2. The choice is saved on the phone and the app texts change at once.
- **User story:** "As a Hindi-speaking photographer, I want the capture screens in Hindi, so that I can follow the guidance without errors."
- **Expected behavior:** The capture screens, review sheet, property picker, settings, guided capture, account deletion and the camera, photo and location permission prompts (6 iOS keys) have English and Hindi text. A failed save shows "Could not save the language. Try again." and keeps the old value.
- **Acceptance criteria:**
  1. Picking "हिन्दी" shows the Hindi texts and persists across restarts.
  2. "System default" stores no language and follows the phone language (`locale_preference.dart:6-11`).
- **Known gap:** the Hindi text was drafted by an agent and has no native-speaker review (see TD-029). Hindi permission prompts on a device are NOT-RUN.

#### Feature: Account deletion

- **Screens/Components:** `settings_screen.dart:115-140`, `features/settings/presentation/account_deletion_screen.dart`, `account_deletion_controller.dart`, `features/settings/data/local_account_purge.dart`, `core/api/backend_api.dart`
- **User flow:**
  1. Signed-in users see Settings → Account → "Delete account" ("Delete your 360ghar account and the captures on this phone") → `/settings/delete-account`.
  2. The screen says: the 360ghar account is deleted for all 360ghar apps; the user cannot sign in with it again; personal details are removed; the captures on this phone are deleted, also the ones that are not uploaded; this cannot be undone.
  3. "Delete my account" → confirm dialog "Delete your account?" (account_deletion_screen.dart:91-107) → `DELETE /users/me`.
  4. On 204 the app deletes the local data of this user (assets, rooms, upload jobs, files, the quarantined asset and room records of the user with their files, the legacy capture session and the guided session folder when the session record names the user, and the image caches; only direct children of `<docs>/captures`), shows "Your account is deleted." and signs out. It signs out only when the deleted user is still the signed-in user (account_deletion_controller.dart).
- **User story:** "As a user, I want to delete my account from the app, so that my data is removed (store rule)."
- **Expected behavior:** On an error nothing changes: a 503 shows "Account deletion is not available now. Try again in a moment." (account_deletion_screen.dart:119); no network or other errors show their own text, plus "Your account and the data on this phone did not change." The local purge makes no backend call.
- **Acceptance criteria (unit and widget tests):**
  1. Cancel in the confirm dialog sends no request.
  2. A 204 purges only the signed-in user's local data and signs out.
  3. A 503 keeps the account, the local data and the session.
- **Known gap:** published tours stay after account deletion; the backend behaviour for them is an open question. A live `DELETE /users/me` with a test account is NOT-RUN.

#### Feature: Processing preference + capture hardware

- **Screens/Components:** `features/settings/presentation/settings_screen.dart`, `features/settings/domain/processing_preference.dart`, `app/packages/insta360_capture/`
- **User flow:**
  1. `/settings` shows a radio group: "On-device first" (default; cloud only steps in when device stitching fails) vs "Cloud first" (ship raw frames to the backend stitcher; needs a connection).
  2. The choice persists to `SharedPreferences` (`processing_preference`), written before the UI state flips; a failed write reverts the selection and shows "Could not save the preference. Try again."
  3. "LiDAR room scan" tile → `/lidar`. "Insta360 camera" tile probes the network (`Insta360Capture.discoverCameras`): "Looking for a camera…" → "None found. Join the camera's WiFi and reopen." or "<name> detected. SDK linkage pending".
- **User story:** "As a photographer, I want to choose where heavy processing runs, so that weak phones still produce good panoramas."
- **Expected behavior:**
  - The preference is read by the capture controller at save time (`preferDevice = pref != cloudFirst`) and honored by the stitch ladder.
- **Acceptance criteria:**
  1. Selecting Cloud first persists across app restarts and makes captures skip the OpenCV rung.
  2. A failed preference write keeps the radio on the persisted value and shows the error snackbar.
  3. The Insta360 tile shows the three states (searching / none / detected) without crashing on unlinked SDK.

### 13. Cross-App Flows (Mobile ↔ Web Viewer)

The mobile `viewer` and `share` features load web routes at runtime over WebView. Root `AGENTS.md` requires byte-parity between `mobile/app/lib/features/share/domain/embed_code.dart` and `web/src/utils/embedCode.ts` (covered by `mobile/app/test/embed_code_test.dart`), and the web routes involved are `/view/:id`, `/embed/:id` (`web/src/constants/routes.ts`).

#### Feature: Mobile publish → web public viewer

- **Flow:** Mobile upload pipeline publishes the tour (`POST /tours/:id/publish`) and stores `short_code` (`upload_queue.dart` publish step). The share screen surfaces `${apiRoot}/v/<code>` (`Env.apiRoot`, `https://api.360ghar.com`) — a backend OG page that redirects to the web public viewer route `/view/:id` (`web/src/constants/routes.ts` `PUBLIC_TOUR`). A publish that returns no `short_code` is an error; the app builds no other public link (the backend sends no `share_url`).
- **User story:** "As a photographer, I want the link I share from my phone to open the full public web viewer on any device."
- **Expected behavior:** the URL is browser-openable without auth; the asset's `shareCode` persists so the same link is stable across app restarts.
- **Acceptance criteria:** a published tour's share URL contains the tour's short code and resolves to the web viewer route; reopening Share after restart shows the same URL without a new publish call.

#### Feature: Mobile share → embed code → web /embed/:id

- **Flow:** `generateEmbedCode(tourId)` produces an iframe with `src="${Env.viewerBase}/embed/<tourId>"` (no query params by default) and iframe attributes (`allow="fullscreen; xr-spatial-tracking; accelerometer; gyroscope"`, `sandbox="allow-scripts allow-same-origin allow-popups allow-forms"`, `referrerpolicy="strict-origin-when-cross-origin"`, `allowfullscreen`, `loading="lazy"`, `style="border: none; border-radius: 8px;"`). The embed page is the chromeless public embed route `EMBED_TOUR` (`/embed/:id`).
- **User story:** "As a photographer, I want to paste one snippet into my listing site, so that the tour renders inline."
- **Acceptance criteria:** the copied snippet contains the viewer host, the tour id, and the sandbox/allow attributes; pasting it into an HTML page loads the embed.

#### Feature: Mobile viewer screen → web /embed/:id

- **Flow:** the in-app viewer (`viewer_screen.dart`) loads `${viewerBase}/embed/<tourId>?minimal=1&branding=0` — the same web pages public visitors use, in a chromeless frame.
- **User story:** "As a photographer, I want to preview the exact public experience in the app before sharing."
- **Acceptance criteria:** the viewer loads the embed URL with `minimal=1&branding=0` and clears the loading spinner on page-finish.

#### Feature: Hotspot editor → web /embed/:id?editmode=1&minimal=1

- **Flow:** `hotspot_editor_screen.dart` loads `${viewerBase}/embed/<tourId>?editmode=1&minimal=1` and injects a `message` listener bridging `window.parent` posts to a `FlutterBridge` JavaScript channel. The embed posts `panoramaClick {yaw, pitch, sceneId}`; the app creates the navigation hotspot via the backend, then reloads the embed.
- **User story:** "As a photographer, I want to place room-to-room links by tapping the panorama itself."
- **Acceptance criteria:** a panorama tap triggers exactly one `createHotspot` call with clamped angles and a valid `target_scene_id`, and the embed reloads showing the marker.

#### Parity contract & current divergence (bytes)

- **Contract:** `embed_code.dart` "keep the iframe attributes in sync" with `web/src/utils/embedCode.ts`; the Dart test `embed_code_test.dart` pins the iframe attributes, the URL host, and `minimal=1&branding=0`.
- **Current divergence (verified against both files):**
  - **Height:** mobile default `height: 480` (`embed_code.dart` `generateEmbedCode`) vs web `DEFAULT_OPTIONS.height = 500` (`web/src/utils/embedCode.ts`).
  - **Query params:** mobile emits `minimal=1` and `branding=0` (`embed_code.dart`) while web emits `minimal=true` / `branding=false` (boolean strings, `buildQueryParams`); the web generator also adds `autoplay=true` by default, which the mobile snippet never includes.
  - **Dimensions:** web formats numeric dimensions with a `px` suffix (`formatDimension`) and defaults `width: '100%'`; mobile hardcodes `width="100%"`, `height="480"`.
- **Known gap:** `embed_code_test.dart` is self-referential — it asserts the Dart constants (including `height="480"` and `minimal=1&branding=0`) against themselves, not against `web/src/utils/embedCode.ts`, so it cannot catch the divergences above; the doc-level contract in root `AGENTS.md` is not mechanically enforced.

#### Feature: Deep links into the app (share, viewer and "Create 360 tour" links)

- **Screens/Components:** `main.dart:150-158`, `core/deep_links.dart`, `core/deep_link_coordinator.dart`, `core/app_deep_links.dart`, `android/app/src/main/AndroidManifest.xml`, iOS `Runner.entitlements` and `Info.plist`
- **Flow:**
  1. `AppLinks().uriLinkStream` is the only link source; Flutter's own deep linking is off. app_links 7.x sends the link that launched the app to the first listener, so the app does not also call `getInitialLink` (main.dart:150-158).
  2. `parseDeepLink` accepts `v/{code}` (share), `view/{id}`, legacy `view3d/{id}` (both open the viewer) and `create[/{propertyId}]`, in the path of an http(s) link (with an optional leading `tours` segment) and on the `tours360://` scheme (deep_links.dart:65-69, 104-122). The parser does not check the host: the OS limits which links reach the app (step 6: the Android `api.360ghar.com` `/tours/` filter and the iOS `applinks:api.360ghar.com` domain). `create/new`, `create` or a bad id give no property.
  3. With no settled signed-in user (signed out, or the session still restores), the link waits as pending (the last link wins) and runs after sign-in (deep_link_coordinator.dart:97-132). The same link again within 2 s does nothing (`repeatWindow`, :89).
  4. A create link pushes `/capture` or `/capture?propertyId=<n>` (deep_links.dart:126-129), but not when a capture page is already open (deep_link_coordinator.dart:135-140).
  5. A share or viewer link for an asset this device owns goes to `/asset/:id` (share) or `/asset/:id/view` (viewer). A link for a tour this device does not own opens the web viewer in the system browser (deep_link_coordinator.dart:141-154).
  6. Android declares an `autoVerify` https filter for `api.360ghar.com` with path prefix `/tours/`, plus the `tours360` scheme; iOS has `applinks:api.360ghar.com` and the `tours360` URL scheme.
- **User story:** "As an owner, I want to tap 'Create 360 tour' on the web or in the 360Ghar app and land in the capture flow for that property, so that the tour links to the right listing."
- **Expected behavior:** The capture review sheet checks the property against the user's list; an unknown id leaves the tour unlinked with a note. A pending link runs for the next user who signs in; the coordinator keeps only the URI (deep_link_coordinator.dart:119-124).
- **Acceptance criteria (unit and router tests with fakes):**
  1. `https://api.360ghar.com/tours/create/42` while signed in opens `/capture?propertyId=42`.
  2. The same link while signed out opens capture after sign-in.
  3. A viewer link for a tour not on this device opens the browser.
  4. A create link while guided capture runs does not open a second capture page.
- **Known gap:** verified Android app links and iOS universal links need the backend AASA (paths `/tours/*` for the tours app, with `/v/*` kept out) and `assetlinks.json` (`app.agentpilot.tours360` with the release SHA-256) on `api.360ghar.com`. The backend code serves them but is not deployed, and the release SHA-256 is not known. Cold-start links on a real iPhone and Android phone are NOT-RUN; the cold-start behaviour comes from reading the app_links 7.2.2 native sources.

#### Feature: "Create 360 tour" link from other 360ghar apps (tours v2 P0)

- **Flow:** the link `https://api.360ghar.com/tours/create/{propertyId}` (`new` when there is no property) opens the capture flow of this app (see "Deep links into the app"). Entry points in P0:
  - Web `/tours/capture` QR code and button (`web/src/pages/tours/GuidedCapturePage.tsx`).
  - 360ghar.com: "Create 360 tour" for owners in My listings and in the post-property success sheet, same tab, with store badges only when `PUBLIC_TOURS_*` are set (`360ghar-web-ui/src/features/tours-app/`).
  - 360Ghar app: a "Create 360 tour" card for the property owner on the property details screen, after the media section (`360-ghar-app/lib/core/utils/tours_app_link.dart`).
  - Backend fallback page when the app is not installed: it tries `tours360://create/{id}`, then offers "View on Website" → `https://tours.360ghar.com/tours/create?property_id={id}` (web `/tours/create`, capture card). It has no "Get the App" button until a store URL is set.
- **Acceptance criteria:** each entry point builds the same link for the same property id.
- **Known gap:** none of the hand-offs is checked on a device. The backend change is not deployed, the association files are not live, the Android SHA-256 is not known, and the 360 Tours app is not in the stores (NOT-RUN).

#### Feature: Public viewer → 360-vr app (tours v2 P0)

- **Flow:** the web "Enter VR" link (section 8) opens `${VITE_VR_BASE_URL}/t/{tourId}` in the 360-vr app. 360-vr opens a published tour directly with one `GET` (counts a view), loads the 8192 px `vr_url` texture when present (else 6144 px), and sends yaw and pitch with `scene_view` events. A wrong id or a missing, draft, archived or private tour shows "We cannot find this tour"; Esc goes to the rooftop.
- **Known gap:** 360-vr is configured for Cloudflare Workers but not deployed; `vr.360ghar.com` is a placeholder host. Backend and R2 CORS for the VR host and real headsets are NOT-RUN.

#### Feature: tours.360ghar.com tours on 360ghar.com and in the 360Ghar app (tours v2 P0)

- **Flow:** a property's `virtual_tour_url` on `tours.360ghar.com` (`/embed/{id}` or `/view/{id}`) plays on 360ghar.com (gallery and `/property/:id/virtual-tour`, with the tours sandbox, `allow` list and referrer policy; "Open in a new tab" goes to `/view/{id}`) and in the 360Ghar app tour WebView. A non-https tour URL counts as no tour.
- **Known gap:** framing by the deployed tours host, playback in a native WebView, and gyroscope or WebXR inside the frame are NOT-RUN.

#### Feature: Admin moderation, credits and job list (tours v2 P0)

- **Flow:** the admin dashboard (admin role only) has Admin Tools → 360 Tours: Tour Jobs (`/tours/jobs`, all tour AI jobs, filters in the URL, refresh every 15 s, no cancel or retry), Tour Credits (`/tours/credits/:userId`: this month's credits, set tier and grant, adjust credits with a reason) and Tour Moderation (Flagged, Rejected, Approved tabs; approve, reject or flag with a note). A flagged or rejected tour gives 404 on the public viewer, the embed and share links of this repo.
- The owner sees review status. An administrator can open a private preview of a flagged or rejected tour. Approval requires inspection of all presented scenes, alternatives and models and the same server review revision. The credit ledger supports paging and reason and period filters.


## Tours v2 Phases 2 to 5

These flows describe the draft implementation. The verification log lists the checks that require an account, a device or a release. Earlier phase descriptions are historical where the behavior below differs.

### Phase 2. Publish and view a property

1. Link an owned property, prepare scenes or a world, and request publication. A flagged draft waits for review. A ready model requires human review. An administrator inspects protected media and can reject or approve the reviewed revision.
2. The latest eligible release or manual selection supplies the property gallery. An external tour stays intact. An unpublish invalidates the release and its media URLs in locked delivery mode. The listing can then fall back to another eligible release. This requires a private origin and a cache cutover. It cannot recall files already copied.
3. Create a recipient link, then share it through WhatsApp. An unlisted release can use direct links. Only a public release can appear in the property gallery. When sharing is unavailable, an owner can still revoke a previous recipient link. The consented viewer session supplies attribution. A recipient can request contact, a visit or an eligible stay. These remain separate actions.
4. Follow scene links, turn in the minimap or measure using depth when available. The viewer uses tiles for scenes that provide them. Open the lazy 3D view for a ready GLB or Gaussian model. The XR viewer limits the splat budget. Use a supported flat view when immersive playback is unavailable. Gallery embeds can open the building and show the current released style variants. An explicit scene link keeps its target.

### Phase 3. Review a plan or build a shell

1. Upload a dimensioned plan or import a RoomPlan capture. Consent to a LiDAR scan before recording. Upload uses a separate consent. If a scan has no usable floor geometry, export it locally. Check each room, door, scale and declared area. Confirmation applies to that revision. An edit requires a new confirmation. A walk can give a room estimate without walls. Confirm it for the minimap or supply a replacement plan with walls to render a dollhouse.
2. Select a finish and daylight setting. The worker renders from the room positions, joins rooms at doors and saves a dollhouse. The tour carries the artist's impression label. A builder can reuse a unit layout for another draft.
3. Enter the map anchor and selected floor. Use an OpenStreetMap footprint or supply a local outline. A building-only tour can open without a panorama. With a unit, use Walk in to enter the first scene.
4. When data is available, compare carpet area, heading and Vastu. The assistant accepts English, Hindi and Hinglish. Browser speech output depends on installed voices. Owners can inspect room time and heatmaps.

### Phase 4. Use video or review changes

1. Resume a private phone, 360 or drone upload. The worker checks the object version, redacts frames and builds a scene. A drone exterior needs an anchor. A phone track can supply metric scale. Generated views remain estimates. If waiting for a build times out in the capture app, Retry checks the same job without requesting another build.
2. Choose a room from the scene grid, even if it has no navigation link. Keep the original when staging or decluttering a room. The visitor can select a labelled AI edit. Inspect each option before release. Compare dated models and export a reel on a browser that supports MP4 recording.
3. A signed-in host starts a live session. A guest opens the temporary invitation and explicitly joins. Only scene changes are shared. Leaving, expiry or withdrawal of the release ends the session. Keep the invitation private.
4. A verified-capture badge requires an independent operator decision tied to the exact release. Google publication also requires OAuth and specific owner consent. For a custom domain, retain the TXT record and recheck verification after the operator provisions TLS and routing. The [optional hostname Worker](../web/edge/README.md) handles `/view/{tour-id}`. An inactive certificate, missing release or different owner blocks the request.

### Phase 5. Optional providers and partners

- Android walkthrough capture needs an allowed device and a successful stationary rotation test. A drift over 10 cm blocks recording. No device is enabled by default. For a tracked walk, move forward and turn for at least two seconds. Before a paid upload, the app checks for four or more poses and rejects tracks that cannot show enough movement or rotation. If the walk is too limited, record it again or choose to export the raw MP4 without the pose file. The raw video has no server privacy filter. Account changes cancel capture. Motion alone cannot guarantee enough image matches for reconstruction.
- Atlas accepts normal photos with consent. The operator must configure a paid, training-disabled account and trusted download hosts. The worker requests a maximum of 500,000 splats and checks the complete model before the draft becomes ready. AI drafts keep their provenance.
- Authorized partner tools on the existing MCP server can return up to 50 eligible public tours for one property per request. They do not grant draft access. The private camera SDK is an integration point only. No proprietary binaries ship here.


## Cross-cutting notes

- **Tours v2 P0 backend changes that affect both apps** (`360ghar-backend/docs/tours-v2.md`): tour AI and media jobs run only in a separate worker service (`python -m app.worker`), and job progress comes from a row poll (`/ws/jobs` about 1 s, `/ws/user` about 5 s). Users have monthly tour credits (free 30, agent 200, builder 1000, team 10000; provisional); a job without enough credits gives 402 `QUOTA_EXCEEDED`, and burst limits give 429. Owners can upload full-resolution panoramas to R2 (`POST /tours/{id}/uploads`, then `scenes/from-upload`, which runs a `pano_derive` job for web, VR and tiled images). Flagged or rejected tours are hidden publicly. Neither app calls the R2 upload routes or shows credits in P0. The worker service, R2 and the GPU provider are not deployed.
- **Persistence:** all app data lives in JSON collections under the app documents dir (`assets`, `rooms`, `upload_queue`), written atomically (tmp file + rename) and streamed via `LocalStore.watch`.
- **Local store format:** each collection file is `{"schemaVersion": 1, "items": [...]}`. A corrupt, wrong-shape or newer-schema file is renamed `.corrupt-<ts>` (newest 3 kept). One unreadable record moves to `<collection>_quarantine` (newest 50 kept) and the rest of the list still loads. The asset repository filters by `ownerId` on the raw record before it parses, and an unknown status fails closed. `recoverQuarantined` runs at start and after sign-in and restores quarantined records and files that this build can read; data that is still unreadable stays quarantined with no screen to list it. Sign-out empties the image caches and keeps the local store (TD-023).
- At startup, `sweepOrphanedCaptures` checks capture folders at least 24 hours old. It keeps files linked to saved or quarantined assets and rooms. It skips cleanup when a collection is marked corrupt.

### Customer attribution

The web entry captures allowlisted campaign tags in the current tab for 30 minutes. The authenticated profile flow reports the session to the shared customer API. Production tracking respects browser Do Not Track and Global Privacy Control. The mobile link handler reports a recognized link’s campaign tags and landing category immediately for signed-in users. Otherwise it keeps them in memory for up to 30 minutes and reports them on sign-in. Release builds can opt out with `--dart-define=CUSTOMER_ANALYTICS=false`. Measurement failure leaves sign-in and navigation intact.

See `web/src/lib/customerTouch.ts`, `web/src/api/auth.ts`, `mobile/app/lib/core/deep_link_coordinator.dart` and `mobile/app/lib/core/api/api_client.dart`.

## Walkthrough review · 23 December 2026

This section supersedes earlier descriptions of the model viewer and phone handoff. The releases require the corresponding backend draft. Production availability and physical device performance remain unverified.

### Owner journey

1. In the iOS capture app, choose **Record a walkthrough** from the empty library or open the world recorder. Review permission, processing and charge information before capture. Walk through the doorways and show each room from several angles. The in-app recorder keeps the video and timed camera poses together. For an existing iPhone clip, choose Share → Save to Files in Photos. In Phone video, choose the MOV or MP4 and enter its duration in seconds (2–600 seconds, up to 4 GiB). An imported original can include audio and location metadata. It has no synchronized ARKit track and cannot establish metric scale by itself.
2. Submit the private build. Follow or resume the existing upload and job. A ready model has separate actions to review the tour and edit the walkthrough. **Edit walkthrough** opens the authenticated web route `/tours/{id}/edit?walkthrough=1`. The browser may ask the owner to sign in. No app session token travels in the URL. The same-browser return path survives a visit to password recovery or registration.
3. The owner can also choose **Edit walkthrough** on the web tour page, or **Walkthrough** in the editor. Review the estimate. Each supported floor needs room polygons and walls. A draft with only contours retains its minimap. Supply a measured plan or a RoomPlan export if the build cannot recover geometry. A clip alone cannot establish the property's scale.
4. Choose **Doors** to place a 90 cm door on a wall or draw a partition with a central door by selecting its two ends. Verify the passage, width and swing against the property. Remove an incorrect opening before replacing it. Use **Walk** to test the result.
5. **Furnish** switches to an overhead view. Add a bed, chair, sofa, counter, cabinet or table. Drag to a clear space or adjust the selected object with arrow keys. Rotate in 15° steps. A collision, blocked doorway or out-of-room footprint prevents placement. Check the full swing and walking route before confirming. RoomPlan can supply supported, upright objects. Ordinary video does not identify movable furniture. The editable scene and the captured scan remain separate.
6. **Layout file** exports the floor geometry, revision and furnishings. It excludes account credentials, media and room names. Dimensions and object identifiers may be sensitive. Use only approved inputs in external tools. The optional agent skill is `.agents/skills/walkthrough-layout`. Run `npm --prefix web run check:layout -- /path/original.json /path/edited.json` to validate a copy with Node 22 and the installed web dependencies. Only the furniture array may differ. A local import previews the changes and does not save them.
7. **Save layout** writes the exact floor revision and returns it to estimated status. A conflict keeps the local preview available for download. Reload before applying another change. Confirm the inspected revision. A change to an existing release takes it offline. Complete any required moderation, then publish again. Static renders and original video frames do not change with furniture edits. Rebuild plan-based panoramas if needed.
8. The capture app checks the active owner, ready asset, job and current publication before opening or sharing a model. Viewing or sharing a model does not publish it. The app uses the shared WebView route with touch controls. A failed or missing release offers a recovery path.

### Buyer journey

On `/view/:id` and `/embed/:id`, use **Walk in 3D** to open a confirmed plan. Select a floor from the model list. Drag to look, use WASD or the touch pad to walk, and press E or tap the door action within reach. A closed door, wall or placed item blocks movement. The live floor map shows heading and position. Choose a room on the map or in the selector to jump to a clear location. The published view has no editing controls. **Back to 360°** returns to the panorama.

**Artist’s impression** identifies the rendered floor. The viewer uses local [surface maps](../web/src/components/features/walkthrough/materials/README.md), simulated lighting and illustrative fittings. It uses the plan to place wall openings. Exterior windows can admit simulated daylight. Glazed partitions show the adjoining space. The viewer does not infer a window, a view outside, a specific finish or furniture from a recording. Owners can furnish a floor by hand or import supported RoomPlan objects. These edits do not change the scan or the original panoramas.

After a layout change, the viewer keeps the same position and heading if there is enough space. If furniture blocks that position, the viewer looks for another clear point in the room, then on the same floor. An obstructed moving door returns to its closed position. The viewer can reduce detail during motion on a slow device and restore detail when motion stops. WebGL 2 devices without floating-point render targets use simpler lighting. If 3D is unavailable, use the 2D plan.

A video splat also has **Explore scan**. This is a free camera, bounded by the model, without collision geometry. The camera starts from the first timed pose when the capture is unambiguous, the original pose is still estimated and the pose lies inside the scan. After a position edit or confirmation the saved coordinates no longer identify an untouched camera pose. The viewer then starts at the centre of the scan bounds, which can be in another room. Orbit remains available. A later full-resolution download updates the movement bounds without resetting the viewpoint. A raw scan does not model hinged doors or separate objects. An exterior can still open first with **Walk in** to enter the property.

Implementation is in `web/src/components/features/WalkthroughEditor.tsx`, `walkthrough/`, `viewer/WorldLayer.tsx`, `viewer/WorldViewer.tsx`, `web/src/lib/walkthroughFile.ts`, and the mobile world, asset, viewer and share features.

### Building and unit review

1. In **Map/building**, enter the pin and floor count. If the draft has a saved property link, check the owner's matching listing. You can search for a RERA project by name or developer. Check the registration number, district and tower before using its details. The sector height limit describes a planning rule. It cannot establish the actual height of a tower.
2. Select OpenStreetMap, enter outline points or trace a north-up site plan. OpenStreetMap sends the pin to Overpass. For a local trace, enter the width of the whole drawing in metres. Place the pin, then select the building corners in sequence. The browser sends coordinates in metres east and south of the pin. It keeps the drawing on the device.
3. **Review building** shows the pin, count and selected level. Ground is 1 on the input and 0 in the build request. Choose **Copy retry details** before submission if you might need to reload. Treat the copy as private. The browser can reuse a pending request in the same session. A full reload can require the exact coordinates again. A cancelled or failed job needs a new review.
4. Set the tour pin and heading under **North and map pin**. Check the building and floor against the property. The public viewer uses the verified plan's north direction when available and the heading otherwise. It places the centre of the plan bounds at the tour pin. A sole floor 0 can stand for a locally numbered unit on the selected storey. Placement and height are estimates. No positioning check can distinguish flats that share an entrance pin.
5. A compatible building opens first. The teal overlay requires a matching plan inside the outline. Missing coordinates, ambiguous floors and an edge that crosses the boundary suppress the overlay. **Walk highlighted unit** opens the plan. **Open exterior at pin** opens a single nearby geotagged exterior. Its marker does not establish scale or camera altitude. **Walk in** returns to the first panorama. You can still select the separate models from the list.
6. **Create another unit from this layout** starts a private draft from the first confirmed floor. Select the mirror option for a left-right reflection of walls, openings, furniture and north. Check the door swings and compass direction in the new unit. Review it before building. Media and listing details stay with the source. **Resume unit copy** checks for a completed copy first. Forgetting a retry preserves any draft already created.

### Owner sharing and media releases

Owner sharing is unavailable when the API returns `media_release_ready: false`. An omitted value from an older server preserves the existing sharing rules. Current servers return a boolean. Review the media and republish before sharing. Property linking is a separate owner action.
