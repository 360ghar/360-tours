# QUALITY_SCORE

Grades for product domains and shared layers. Scale: **A** (solid + tested) … **D** (incomplete / high risk) · **F** (broken / unusable). Re-grade after major changes.

Last reviewed: 2026-07-25 (full codebase audit + fix pass). Updated 2026-08 (W3e core-reliability fix pass: re-stitch retry, presign staleness, queue observability, auth-hold, orphan sweep, wrong-shape quarantine, room status, <2-frames warning). Updated 2026-10 (contract pass: typed DTOs and error envelope, generated wire enums, backend-shaped contract tests, main scene id on the asset, idempotency keys, terminal 4xx, cloud stitch read from the job, startup sweep, store schema header and owner filter). Updated 2026-12-17 (tours v2 P0, ExecPlans `ws1-m1-1-capture-ux.md` and `ws7-store-readiness.md`: guided iOS capture with an on-device preview stitch and session recovery, English and Hindi text for capture, settings, account deletion and permissions, a language setting, in-app account deletion, the "Create 360 tour" deep link, Android app links).

Reviewed 2026-12-23 for P1 on Flutter 3.50.4. Device, live storage
and production billing checks remain open.

## Domains

| Domain | Grade | Notes |
|--------|-------|-------|
| capture (math + targets) | **A** | Orientation snapshotted at shutter; init re-entrancy guard; sensor pause on lifecycle; haptic feedback; dead code removed; `retryStitch` re-runs the ladder for a failed legacy asset, but no screen calls it (TD-025); `sweepOrphanedCaptures` cleans abandoned sessions at app start (it keeps guided session folders that a record names) |
| guided capture (iOS, Android) | **B-** | Quick uses the game rotation vector on Android. Precise uses ARKit on iOS. Tested with 90° and 270° synthetic replay, recovery on camera failure, permission refusal and account changes. The Android debug APK builds. Both iOS builds and physical tests for this change are NOT-RUN (TD-028). Guided capture stays enabled in releases. No default mode has been selected. |
| gallery selection and upload | **B-** | Bounded header reads, GPano crops, bilingual consent, private copies, interrupted handoff, multipart recovery, per-photo rejection and assembly have automated tests. Device pickers and live storage remain NOT-RUN. |
| standard panorama queue | **B** | Standard panoramas and rooms use private storage and verify preprocessing before publication. Sequential transfer, persistent receipts, startup sweep, owner filtering, re-signing, authentication holds, retry limits and main scene reconciliation are covered. |
| private upload queue | **B+** | Session and assembly request keys, frame registration, storage receipts, free image retry, paid stitch retry and scene verification are tested against fakes and backend fixtures. Live expiry, worker delivery and charging remain NOT-RUN. |
| local store / models | **A** | 2026-10: `{schemaVersion, items}` header, bounded quarantine files and quarantine records, restore of readable quarantined data at start (`recoverQuarantined`), owner filter before parse, strict models (unknown status fails closed), image caches purged on sign-out. Earlier: durable write-before-cache, corrupt-JSON quarantine (now also wrong-shape/TypeError), copyWith null-reset sentinel; `Room.status`/`lastError` added; dead `ShareLink.embedCode` + `AssetType.lidar` removed |
| auth | **B+** | Stream error handling, tri-state restoring/splash, force-unwrap fixes, Google init race, loading feedback; `authExpiredStream` signals failed 401 refresh so UI + queue can react |
| assets list/detail | **A-** | Pending deletions retain the tour ID and block sharing. Tests cover retries after restart, a second account and a server 404. Owner-checked asset and preview reads, localized progress and error codes, paid retry confirmation, free image retry, private fallback and gallery cancellation have widget coverage. Guided rooms surface sign-in, failure and free versus paid retries. Detailed progress remains open (TD-037). |
| share / embed | **A-** | Owner guards for link and QR requests, account-change tests, protected private previews and byte-stable embed code. |
| viewer | **B+** | Published tours open at a saved scene. Tests cover non-main scenes, unpublished data, load timeout and retry. The live host remains untested in this phase. |
| tours (rooms/hotspots/floor) | **A-** | 2026-10: floor plans generate from the tour (`POST /tours/{id}/floor-plans/generate`, AI-estimated and labelled as schematic) and draw their markers as numbered pins with a legend that opens the scene's editor; hotspot editor lists every hotspot (all pages), edits with one PATCH, shows server errors, uses the real scene id for the main room; room delete is server-first. Earlier: delete confirmation, yaw/pitch clamp, web error handling; `Room.status`/`lastError` and failed-room rendering |
| lidar | **B-** | Native cleanup on dispose, error-phase handling, share/export action; scan HUD overlap remains |
| threed | Removed | Feature deleted with splat removal (TD-013, TD-018 closed as removed). |
| analytics | **B** | Empty-state CTA, pull-to-refresh, loading-flash guard; the click stat is labelled "Hotspot clicks" |
| settings | **B+** | Persist-before-set with rollback + error surfacing; TD-010 move blocked by capture import. 2026-12: app language (system, English, Hindi); account deletion (`DELETE /users/me`, confirm, local purge, sign-out) with real-file tests; the live DELETE is NOT-RUN, and the purge misses quarantined records (TD-027) |
| deep links | **B+** | 2026-12: `DeepLinkCoordinator` (pending link until sign-in and the session restore, create link → `/capture?propertyId=`), browser URLs never under `https://api.360ghar.com/tours/`, one owner of incoming links (`app_links`), router-level tests. Verified links need the backend AASA and `assetlinks.json` (TD-004); device checks NOT-RUN |
| insta360 plugin | **D** | Discovery without SDK works; capture blocked until NDA SDK linked |
| frontend polish | **B** | English and Hindi cover capture, intake, upload cards, settings, account deletion and permission prompts. Other screens still have English-only text (TD-029). |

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
13. The Hindi text awaits native-speaker review. Some screens are still English only (TD-029).
14. Android main-lens guided capture needs a new capture log mode (TD-035). The current log omits lens distortion (TD-036). Added rooms keep cloud progress in their job, without a dedicated card (TD-037).

Many prior gaps (auth session race, upload backoff bypass, local-store durability, capture orientation timing, missing loading/error/empty states, failed-stitch dead end, room failure invisibility) were resolved in the 2026-07-25 audit pass and the 2026-08 W3e core-reliability pass.

## How to re-grade

After a feature lands: update the row, date the review, and if grade drops, add debt or an ExecPlan rather than ignoring it.
