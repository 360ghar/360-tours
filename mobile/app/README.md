# 360 Tours

Capture a room as a guided 360° panorama in under a minute, stitch it on
device, publish it to the 360ghar backend, and share a public link.

> **Agents:** start at the repo root [`AGENTS.md`](../AGENTS.md) (same content as
> `CLAUDE.md`). This README is the human runbook for the Flutter package.

## Stack

- Flutter + Riverpod + go_router, feature-first layout under `lib/features/`.
- Auth: Supabase (email, Google, Apple) — the backend at api.360ghar.com
  verifies the Supabase JWT.
- Tours/scenes/hotspots/uploads/analytics: existing 360ghar backend
  (`/api/v1`), presigned direct-to-Cloudinary uploads.
- Viewing: the 360-viewer web app (`/embed/:id`, `/view/:id`; the legacy
  `/view3d/:id` route opens the same 360 viewer) in a WebView; public share
  links are `https://api.360ghar.com/v/{code}`.
- Stitching ladder: on-device OpenCV (`opencv_dart` Stitcher) → pure-Dart
  orientation compositing fallback → backend OpenCV re-stitch
  (`POST /scenes/{id}/stitch`) fed by the raw frames.
- Native plugins (in `packages/`):
  - `lidar_scanner` — Apple RoomPlan scan (USDZ + parametric JSON +
    measurements) and RealityKit photogrammetry (iOS 17+).
  - `insta360_capture` — camera discovery over WiFi; SDK call sites are
    marked and documented (the official INSCameraSDK is NDA-gated, see the
    plugin README).

## Run

```sh
flutter run
```

Supabase credentials ship in the bundled `.env` asset (publishable/anon keys
only — they are public by design). Precedence in `core/env.dart`:
`--dart-define` > `.env` > default. To point at a local backend or another
Supabase project:

```sh
flutter run \
  --dart-define=API_BASE=http://localhost:3600/api/v1 \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

Optional overrides: `API_BASE` (default `https://api.360ghar.com/api/v1`),
`API_ROOT` (default: `API_BASE` without `/api/v1`; share links are built from it,
so a release build must pass `--dart-define=API_ROOT=<the host the backend uses as its `PUBLIC_BASE_URL`>`),
`VIEWER_BASE` (default `https://tours.360ghar.com`; the old 360viewer.360ghar.com host does not serve TLS).

Camera, motion sensors, LiDAR and photogrammetry need a physical iPhone;
everything else (auth, list, viewer, share, upload queue) works on the
simulator.

## Tests

```sh
flutter analyze && flutter test
```

Covers the orientation math (sensor fusion, wrap-around), target projection,
the naive stitcher output (2:1 equirect), the persistent upload queue
(resume without duplicate tours), local store, models, and the embed-code
generator (kept byte-compatible with 360-viewer's `embedCode.ts`).

## iOS auth setup (one-time)

Google sign-in on iOS needs an iOS OAuth client (none exists yet — the
backend's `/auth/config` returns `google_ios_client_id: null`):

1. Google Cloud console → create an **iOS** OAuth client for bundle id
   `app.agentpilot.tours360`.
2. Set it in the backend config so `/auth/config` serves it.
3. Replace `com.googleusercontent.apps.REPLACE-WITH-IOS-CLIENT-ID` in
   `ios/Runner/Info.plist` with the REVERSED client id.

Until then the Google button fails with a clear message; email and Apple
sign-in work (Apple needs the Sign in with Apple capability enabled for the
bundle id in the developer portal — the entitlement file is already wired).
Deep links (`applinks:api.360ghar.com`) additionally require the AASA file
on the backend to list this app's team+bundle id.
