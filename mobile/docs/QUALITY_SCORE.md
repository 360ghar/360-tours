# QUALITY_SCORE

Grades for product domains and shared layers. Scale: **A** (solid + tested) … **D** (incomplete / high risk) · **F** (broken / unusable). Re-grade after major changes.

Last reviewed: 2026-07-25 (full codebase audit + fix pass). Updated 2026-08 (W3e core-reliability fix pass: re-stitch retry, presign staleness, queue observability, auth-hold, orphan sweep, wrong-shape quarantine, room status, <2-frames warning). Updated 2026-10 (contract pass: typed DTOs and error envelope, generated wire enums, backend-shaped contract tests, main scene id on the asset, idempotency keys, terminal 4xx, cloud stitch read from the job, startup sweep, store schema header and owner filter). Updated 2026-12-17 (tours v2 P0, ExecPlans `ws1-m1-1-capture-ux.md` and `ws7-store-readiness.md`: guided iOS capture with an on-device preview stitch and session recovery, English and Hindi text for capture, settings, account deletion and permissions, a language setting, in-app account deletion, the "Create 360 tour" deep link, Android app links).

## Domains

| Domain | Grade | Notes |
|--------|-------|-------|
| capture (math + targets) | **A** | Orientation snapshotted at shutter; init re-entrancy guard; sensor pause on lifecycle; haptic feedback; dead code removed; `retryStitch` re-runs the ladder for a failed legacy asset, but no screen calls it (TD-025); `sweepOrphanedCaptures` cleans abandoned sessions at app start (it keeps guided session folders that a record names) |
| guided capture (iOS) | **B-** | 2026-12: `/capture` entry, mode picker with no default, world-fixed dots, coverage sphere, pivot ring, auto-shutter, lock with 50 Hz snap, nadir last, preview stitch at 4096×2048 with re-shoot, resume with re-anchor, phase-aware lifecycle, kill-window guard, no legacy cloud stitch for guided assets. Tested with a fake plugin and pose replay fixtures (domain, controller, screen); both iOS builds pass. No device has run it (NOT-RUN), yet `GUIDED_CAPTURE` is on by default (TD-028). The residual check is advice only, and the results sheet shows it as advice (TD-024) |
| upload queue | **A** | 2026-10: main scene id stored on the asset (a finished job never creates a second scene), `Idempotency-Key` on creates, 4xx other than 408/429 terminal, `Retry-After` honoured, cloud stitch outcome read from `GET /ai/jobs/{id}` (`awaitStitch`), startup sweep, queue runs only the signed-in account's jobs. Earlier: backoff bypass, stale-write, retry-default, and expired-presign bugs fixed; shared failure helper extracted; **crash-restart resumes re-presign** stale Cloudinary signatures; auth-expiry holds jobs in `waiting-auth` without burning attempts; room jobs mark the room `failed` on give-up; <2-frames cloud-stitch skip warns instead of claiming ready; `watchJob` exposes per-asset queue state |
| local store / models | **A** | 2026-10: `{schemaVersion, items}` header, bounded quarantine files and quarantine records, restore of readable quarantined data at start (`recoverQuarantined`), owner filter before parse, strict models (unknown status fails closed), image caches purged on sign-out. Earlier: durable write-before-cache, corrupt-JSON quarantine (now also wrong-shape/TypeError), copyWith null-reset sentinel; `Room.status`/`lastError` added; dead `ShareLink.embedCode` + `AssetType.lidar` removed |
| auth | **B+** | Stream error handling, tri-state restoring/splash, force-unwrap fixes, Google init race, loading feedback; `authExpiredStream` signals failed 401 refresh so UI + queue can react |
| assets list/detail | **A-** | Migrated to shared provider, error retry, pull-to-refresh, delete/upload race closed, disabled-action hints; detail screen now surfaces queue backoff countdown + last error + terminal-failure reason, offers "Retry refinement" when the cloud stitch failed (the on-device `retryStitch` has no caller, TD-025), and shows a session-expired banner with Sign in |
| share / embed | **A-** | HTML-escaped embed, share-sheet error handling, friendly publish errors, loading-flash guard |
| viewer | **B+** | Side-effect-free build, retry button, uploading/not-ready differentiation, labeled loading |
| tours (rooms/hotspots/floor) | **A-** | 2026-10: floor plans generate from the tour (`POST /tours/{id}/floor-plans/generate`, AI-estimated and labelled as schematic) and draw their markers as numbered pins with a legend that opens the scene's editor; hotspot editor lists every hotspot (all pages), edits with one PATCH, shows server errors, uses the real scene id for the main room; room delete is server-first. Earlier: delete confirmation, yaw/pitch clamp, web error handling; `Room.status`/`lastError` and failed-room rendering |
| lidar | **B-** | Native cleanup on dispose, error-phase handling, share/export action; scan HUD overlap remains |
| threed | Removed | Feature deleted with splat removal (TD-013, TD-018 closed as removed). |
| analytics | **B** | Empty-state CTA, pull-to-refresh, loading-flash guard; the click stat is labelled "Hotspot clicks" |
| settings | **B+** | Persist-before-set with rollback + error surfacing; TD-010 move blocked by capture import. 2026-12: app language (system, English, Hindi); account deletion (`DELETE /users/me`, confirm, local purge, sign-out) with real-file tests; the live DELETE is NOT-RUN, and the purge misses quarantined records (TD-027) |
| deep links | **B+** | 2026-12: `DeepLinkCoordinator` (pending link until sign-in and the session restore, create link → `/capture?propertyId=`), browser URLs never under `https://api.360ghar.com/tours/`, one owner of incoming links (`app_links`), router-level tests. Verified links need the backend AASA and `assetlinks.json` (TD-004); device checks NOT-RUN |
| insta360 plugin | **D** | Discovery without SDK works; capture blocked until NDA SDK linked |
| frontend polish | **B** | Loading/error/empty states added across all screens; haptics on capture. 2026-12: capture, settings, account deletion and permission text in English and Hindi; other screens are English only (TD-029) |

## Layers

| Layer | Grade | Notes |
|-------|-------|-------|
| core API (`BackendApi`) | **A-** | Typed DTOs for every response, `ApiException` from the error envelope, `CursorPage` paging, declared-keys-only bodies, generated wire enums, fixtures from the backend's Pydantic models, `test/contract/` |
| repository contracts | **B+** | Clear auth/asset/share interfaces |
| DI / providers | **B+** | Overrides in main; shared asset providers extracted |
| architecture enforcement | **B** | Harness scripts added; not full custom lint platform |
| docs / agent harness | **B+** | Progressive disclosure structure in place (this pass) |
| CI | **B** | `harness.yml` analyze + test + structure checks |

## Known gaps (see also tech-debt-tracker)

1. Google iOS OAuth client id missing from backend config / Info.plist placeholder (TD-002).
2. Insta360 SDK linkage points incomplete by design (NDA) (TD-001).
3. ~~`BackendApi` maps not mapped to models at the boundary (TD-005).~~ Done 2026-10.
4. Sparse integration tests for the full publish E2E, and some guided screen paths have no widget test (TD-007). Capture entry, guided screen, review sheet, settings and account deletion have widget tests since 2026-12.
5. Deep link AASA and `assetlinks.json` coordination is backend-side (TD-004).
6. ~~`sweepOrphanedCaptures` implemented but not yet called from main.dart.~~ Done: `main.dart` calls it at start. `sweepStuckUploads` (stuck assets and rooms) is called at start and after sign-in.
7. ~~No hotspot list/delete/edit UI (TD-012).~~ Done 2026-10. A measured floor plan still cannot be created from the app: the screen generates an AI-estimated schematic plan (TD-020, partly done).
8. ~~`/view3d/{id}` deep link lands on detail, not the 3D viewer (TD-014).~~ Resolved: legacy `/view3d` links open the panorama viewer. The dead '3d' viewer mode and the "Generate 3D world" action were removed in 2026-12 (`ws1-m1-1-capture-ux.md` E4).
9. ~~Retry on a published failed asset can duplicate a scene (TD-019).~~ Done 2026-10: a retry reuses the stored scene id, and a lost create response is reconciled by finding the scene by its image URL (`_sceneFor`). The backend still ignores `Idempotency-Key` on tour and scene create (TD-021, open), so a lost `POST /tours` response can still leave a duplicate tour.
10. ~~`AssetStatus.processing3d` read by UIs but still not written by generate_3d_screen (TD-018).~~ Removed with splat removal.
11. Guided capture has not run on a device: live preview, dot alignment, pivot thresholds, auto-shutter feel, the lock and 50 Hz result, on-device stitch time and memory, re-anchor accuracy. `GUIDED_CAPTURE` is `true` by default (TD-028). The default capture mode is not decided (M5 gate, `ws1-m1-0-capture-spike.md`).
12. ~~`flutter build apk --debug` fails at `:app:checkDebugAarMetadata` (compileSdk 37 needed by `permission_handler_android`) (TD-026).~~ Fixed 2026-12-18: `app/android/app/build.gradle.kts` sets `compileSdk = maxOf(flutter.compileSdkVersion, 37)`; targetSdk does not change. `flutter build apk --debug` passes.
13. The Hindi text is agent-drafted, with no native-speaker review, and only part of the UI is localized (TD-029).

Many prior gaps (auth session race, upload backoff bypass, local-store durability, capture orientation timing, missing loading/error/empty states, failed-stitch dead end, room failure invisibility) were resolved in the 2026-07-25 audit pass and the 2026-08 W3e core-reliability pass.

## How to re-grade

After a feature lands: update the row, date the review, and if grade drops, add debt or an ExecPlan rather than ignoring it.
