# Tours v2 P1 (mobile) — Android capture, cloud stitch upload, map anchor, 360 photo upload

This ExecPlan is a living document. Maintain Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective per docs/PLANS.md.

Design: `../../../../docs/design/2026-12-15-tours-v2-design.md` (WS1 M1.4 and M1.5, WS2 step 1, WS5b step 1, step E3).
Previous plan: `ws1-m1-1-capture-ux.md` (guided iOS capture and on-device preview). Its M5 device gate did not run, so the default capture mode is **not decided**. Keep the capture mode a parameter everywhere. Never record a default-mode decision. Never fill the M5 gate table.
Contract (do not change): `../../../../docs/capture-log-v1.md` (golden byte parity with the backend).
Backend contract of this phase: `360ghar-backend/docs/openapi.json` and `360ghar-backend/docs/tours-v2.md` (the truth files, written by the backend lane). The backend plan is `360ghar-backend/docs/superpowers/plans/2026-12-17-tours-v2-p1-stitch-upload-assembly.md`. "Wire contract" in Interfaces is a summary; when it and the OpenAPI document differ, the OpenAPI document wins and the task records the difference in Surprises.

Scope includes `360-tours/mobile/**` and the Flutter pin in `.github/workflows/harness.yml`. Never `web/`, never the root `docs/` of 360-tours (the end-of-phase docs step writes those; see "Docs notes for the root docs step").

## Purpose / Big Picture

After this change:

- **Android guided capture (M1.5).** An Android phone with an ultra-wide lens (CameraX zoom ratio < 1) and a game rotation vector sensor gets the guided capture of `ws1-m1-1`: native preview, target dots, coverage sphere, auto-shutter, AE/AWB lock with 50 Hz antibanding, full 4:3 stills, runtime K, and the on-device preview stitch. Only Quick (mode B) runs on Android. The mode picker shows only the modes that can run. Other Android phones keep the current capture screen.
- **Cloud stitch upload (M1.4).** Show the local preview at once. Upload frames to a private capture session. Follow stitch and privacy processing to the resulting scene. Offer a retry after failure. Persist each step.
- **Map anchor (WS5b-1).** At capture start, once, the app reads GPS and the compass heading (outside the AR session). It sends them as the session `location` (new tours) and as `compass_heading_deg` on the frame of target 0. A denied permission never blocks capture.
- **360 photo upload (WS2).** "Upload 360 photos" picks photos from the gallery or Files, checks 2:1 and GPano XMP on the phone, explains rejects (Insta360 `.insp`/`.insv`: "Export as 360 photo from the Insta360 app first"), uploads accepted photos to R2 (single PUT or multipart), creates scenes, and starts the AI tour v2 assembly job. All new UI text is in English and Hindi.

How to see it: `cd app && flutter test` runs domain, queue and widget tests with fakes (fake plugin, pose replay, fake backend API, fixtures). `flutter build apk --debug` and the two iOS builds compile the Kotlin and Swift. Device and live-backend behaviour is NOT-RUN (see "NOT-RUN checks").

Out of scope: the default-mode decision; ARCore (Phase 5); the tour location editor, north arrow, property link and scene positions (web lane); video intake; deleting local frames after upload (TD-030 follow-up).

## Progress

- [x] 2026-12-23. PR #108 review. The camera checks its grid on
  resume, and Android rolls back incomplete outputs. Capture upload
  requires a full planned target set, a recorded mode and a matching
  stitch key. A failed gallery stop retries cancellation only. Cleanup
  retains shared paths and unverified transfers. The ARCore platform
  channel is owned by `pano_capture`. Device checks remain open.

- [x] 2026-12-23. [Mobile Harness run 51301009121](https://github.com/360ghar/360-tours/actions/runs/51301009121)
  stopped before the contract suite when GitHub returned HTTP 429 for
  OpenCV 4.13.0. The app test runner now retries that native download
  failure after 60 and 120 seconds. It keeps the real native build and
  both test commands. A third failure stops the job. Test failures and
  other downloads do not trigger retries. From `mobile/`, run
  `bash scripts/test_run_flutter_tests.sh` for the offline checks. From
  `app/`, run `bash ../scripts/run_flutter_tests.sh test/contract`
  followed by `bash ../scripts/run_flutter_tests.sh`.

- [x] 2026-12-23. Review findings 1, 3, 5, 7 and 8. Standard panoramas now
  use private tickets and preprocessing. Guided rooms have sign-in and
  retry controls. Terminal cancellations verify the session before scene
  deletion. Mixed-tour sharing verifies current room receipts. A rejected
  Android Quick session offers the standard camera, and declining consent
  on a replacement route returns to the asset list.

- [x] 2026-12-22. An independent critic reviewed the plan. The planner
  revised the native clock, privacy, E3, recovery and retry rules below.
  The Phase 1 start in this checkout is `652bda2`. Baseline on Flutter
  3.47.4. Per owner instruction, migrate the Tours code and the harness
  workflow to Flutter 3.50.4 at T1. Check Material imports, dependencies,
  generated bindings and plugin tests. Leave the main app on 3.44.6.
  Keep the current deep-link parser (F49).

- [x] (2026-12-21) Plan written (this file).
- [x] T1 (2026-12-22) Android CameraX plugin, pose source, preview,
  Pigeon update and Flutter 3.50.4 migration. The full APK retry passed.
- [x] T2 (2026-12-22) Android Quick integration, permission and
  consent, private previews, recovery on camera interruption, owner-scoped
  capture records and AA error text.
- [x] T3 (2026-12-22) Map anchor (plugin `readMapAnchor`, bearing maths, permission, `map_anchor.json`, `cloud_meta.json`).
- [x] T4 (2026-12-22) Gallery pick and local panorama check (no upload yet).
- [x] T5 (2026-12-22) E3 sync, DTOs, P1 API calls and direct R2 transfers.
- [x] T6 (2026-12-22) Private capture frames, stitch and image follow, verified publication and scoped retries.
- [x] T7 (2026-12-22) Gallery handoff, resumable uploads, scene checks and automatic assembly.
- [x] T8 (2026-12-22) Bilingual progress and retry cards, owner checks and the published scene viewer.
- [x] T9 (2026-12-22) Updated the mobile references and completed locally available gates. Device and live checks remain open.

- [x] 2026-12-22. Reproduce a republish after an owner unpublishes on
  another device and a failed image retry without a polling timestamp.
  The two queue suites passed 66 tests after the fixes.
- [x] 2026-12-22. Keep a pending deletion through a network failure.
  Reconcile the owner’s tour ID from the queue before local cleanup.
  Added tests for restart, account changes, a late create and a server 404.
  The focused run passed 212 tests including concurrent deletion requests.
- [x] 2026-12-22. Move the room model to a part of the same Dart library
  after the 602-line file exceeded the 600-line limit. The rerun passed
  the architecture and docs checks, both analysis runs, 1,146 app tests
  with three skips, 11 plugin tests, the debug APK and 11 Kotlin tests.
  Swift syntax passed on 14 files. The iOS builds still require Xcode.
- [x] 2026-12-23. Independent review checked owner changes, recovery and
  attribution after the merge from main. The review run passed 202 tests.
  Two more tests in `b2a9f2f` check the save error and retry after a read
  failure. The focused run passed 20 tests.
- [ ] Repeat native builds and device checks. Keep this plan active.

## Surprises & Discoveries

- A draft can retain its old short code after unpublish. A lost publish
  reply must not give the phone permission to restore the link. Stop
  gallery recovery with `VISIBILITY_CHANGED` when the draft has a code.
  A second image retry must start a fresh polling clock. The original
  paid stitch and the original image stay the same.

- 2026-12-22, T9. Several earlier milestones still described the gallery
  button as disabled, the guided upload as held and the embed as opening
  only the main scene. Checked those statements against the current
  launcher, transfer records, owner checks and viewer tests.

- 2026-12-22, T8. The existing embed accepts a scene ID. The viewer test
  reproduced the missing non-main scene parameter and a request for an
  unpublished tour. The link provider also returned an old code when an
  account changed during a disk read. Recheck ownership after each await
  and scope backend requests to the initiating account. A missing gallery
  job must never offer a working upload or cancellation control.

- 2026-12-22, T7. An upload can be interrupted before either the asset
  or queue record exists. The old orphan sweep would remove photos on
  that path. Reserve the gallery folder for its manifest and require
  both the account and the asset ID to match before cleanup.
- The first entry test pumped real picker I/O while the route animation
  was waiting for a frame. Let the navigation finish before asserting the
  return to the asset list.

- 2026-12-22, T6. A saved room waits for its main scene. Holding that scene
  ID until publication would also leave the main capture waiting for the
  room. Save the ID when the web image is verified. Keep the draft private
  while any guided room lacks a verified image. A room saved on an older
  build has no proof of privacy processing.
- A second call to save a failed guided room can arrive after a process
  restart. If enqueue also retries it, the user could be charged twice.
  Keep the operation idempotent and require a room-specific retry.

- 2026-12-22, T5. The backend schema imports initialize Settings even
  for local fixtures. The original command failed with four missing
  settings. The generator now sets inert values for its process. No
  database or external service is needed. The before and after status
  of the backend checkout matched.
- The checked OpenAPI file at `58bafc4` uses `SceneBatchFromUpload`
  and `TourAssembleRequest`. A preprocess result has its image in
  `derive.web_url`. A derive has it in `web_url`. The job result can be
  null. Batch items contain a job without an enclosing job object.
  The published schema accepts an empty scene image during processing.
  Keep the owner original key out of the public scene model and UI.

- 2026-12-22, T4. WebP often stores XMP after the compressed image.
  A crop with narrow dimensions and XMP beyond the 256 KiB prefix was
  incorrectly rejected by aspect alone. The regression now defers that
  case, and incomplete JPEG or PNG metadata, to original-file validation.
  Picker tests exercise a content grant with neither a filesystem path
  nor a declared length.

- 2026-12-22, T3. The first full app gate passed 919 tests and skipped
  three. Five failures were old assumptions about the Android manifest
  and the camera opening without a location prompt. The permission tests
  now exercise foreground-only declarations, optional GPS, and a refusal
  in both languages. The rationale is shown over an animated spinner, so
  tests advance the dialog animation and wait for the camera event. All
  27 permission and entry tests passed on the corrected run.

- 2026-12-22, T2. P0 could publish the local guided preview at several
  steps, including a retry after a completed upload. An old mixed tour can
  also contain a private room. Keep the standard-camera pipeline for
  ordinary tours with consent. Hold mixed tours before publication and
  guard the separate share-link path. Until T6 and T7 introduce default
  blur before publication, tell users that standard-camera uploads can
  publish without blur.
- 2026-12-22, T2. A session could offer a folder outside the private
  captures root. Validate the folder before reading its log. Use owner keys
  for new records. Never open records with missing or blank owner IDs.
  The explicit removal action checks other sessions and saved assets and
  rejects links out of the captures tree.

- 2026-12-22, T1. The Flutter 3.50.4 analyzer reported 48 deprecated
  Material imports and a deprecated generated delegate. The new plugin tests
  also reported the missing Android enum values. The first Gradle check
  stopped at the Flutter version check. Gradle 9.1.0, AGP 9.0.1 and Kotlin
  2.3.20 were below the new minimums. The Flutter 3.47.4 baseline used
  these older versions. CameraX `camera-view` 1.6.2 resolved here.
- 2026-12-22, T1. Adding the Android platform view exposed nine widget
  tests that tried to create a real camera on the test platform. Inject a
  preview through the existing provider in those tests. Keep the native view
  type and channel tests in the plugin. The 168 focused tests now pass.
- 2026-12-22, T1. The Linux Swift parser still reports a missing `!`
  at the unchanged `completion(.success(()))` in the iOS host. The
  previous checkout has the same diagnostic. Leave that valid line intact
  and run both iOS builds on macOS with Xcode.

- Observation: iOS plugins build through Swift Package Manager (`FlutterGeneratedPluginSwiftPackage` in `project.pbxproj`; `permission_handler` is not in `Podfile.lock`). `permission_handler_apple` 9.5.0 turns on its `PERMISSION_*` macros from the Info.plist keys, so camera and location requests work with no Podfile change. `pano_capture` itself still builds from its podspec.
  Evidence: `app/ios/Runner.xcodeproj/project.pbxproj`; `~/.pub-cache/hosted/pub.dev/permission_handler_apple-9.5.0/ios/permission_handler_apple/Package.swift`.
- Observation: `ScanAsset.cloudStitchPending` and `cloudStitchFailed` exist and the detail and viewer screens read them, but no code writes them.
  Evidence: `grep -rn cloudStitchPending app/lib`.
- Observation: `tool/gen_enums.py` reads `web/openapi/openapi.json`. That file belongs to the web lane, which changes it in this phase. `tool/api_fixtures.py` already reads the backend checkout (`APP.parents[2]/360ghar-backend`); its docstring names an old path.
- Observation: files near the 600-line hard limit: `core/models/models.dart` 586, `core/upload/upload_queue.dart` 559, `asset_detail_screen.dart` 586, `core/models/api_dtos.dart` 546, `core/upload/upload_pipelines.dart` 500. New code goes to new files.
- Observation: the backend honours `Idempotency-Key` only in bookings. A lost response to a create call can make a duplicate. The queue already guards scene creation with `_sceneFor`.
- Observation: the backend stitcher keeps the world gauge of the seed poses (`align.py`, `best_fit_rotation`) and maps CV ray `(x, y, z)` to `lon = atan2(x, z)`. With `R_cv = C·R·C`, `C = diag(1, −1, −1)`, pano yaw 0 is log world −z. So the app must upload app-yaw poses to put target 0 at pano yaw 0, as the on-device preview does.
- Observation: `session.json` (capture log v1) has no yaw origin and no distortion field. The yaw origin lives only in the guided record, which `saveGuidedCapture` clears.
- Observation: the P0 backend stores frame metadata with the defaults `capture_mode=multi_yaw` and `tracking_backend=imu_pdr`. The frame `capture_mode` enum is `multi_yaw|equirect|video_spin`; the capture mode of this app (`arkit_main`…) goes only in the session `capture_meta`.
- Observation: the Android app manifest has no `<uses-permission>`. `pano_capture` has no `android/` folder. No plugin in `app/packages/` has Android code to copy from.
- Observation: the Gradle cache has CameraX `camera-core`, `camera-camera2`, `camera-lifecycle` 1.5.3 and 1.6.2, `androidx.exifinterface`, `junit` 4.13.2 and Robolectric, but not `camera-view`. The pub cache has `image_picker` 1.2.4 and `geolocator` 14.0.3, but not `file_picker`.
- Observation: the web embed page reads `branding`, `minimal`, `autohide`, `editmode` only. No scene parameter exists.
- Observation: `test/l10n_test.dart` allows only the key prefixes `capture`, `guided`, `mode`, `settings`, `account`, `permission`.

## Decision Log

- 2026-12-23. The backend accepts original keys for calibrated stitch
  groups only. Standard camera images lack per-frame calibration. Retain
  the on-device stitch and preprocess its private panorama. Never send
  public frame URLs to the legacy re-stitch endpoint. Guided captures
  retain the paid cloud stitch and free image retry.

- 2026-12-22, T9. Track release validation and remaining platform gaps
  in TD-028 to TD-030 and TD-035 to TD-037. Keep this plan active until
  independent review. No device result or default-mode choice is inferred
  from the APK build, synthetic poses or JVM tests.

- 2026-12-22, T8. Convert queue rows to typed progress states. Display
  localized reasons, photo numbers and counts. Hide paths, signed URLs,
  keys and raw messages. A failed stitch requires explicit confirmation
  before a possible five-credit retry. A privacy retry is free. Keeping
  the local preview clears the failure flag without publishing it.
  Open the published tour at the verified scene, including a non-main
  scene. The share embed generator and golden stay unchanged.

- 2026-12-22, T7. Seal the approved selection before moving it to
  `captures/intake-<assetId>`. Startup checks both sides of that move
  and adopts a matching pending manifest. Store only generated copy
  names and immutable operation IDs. Mark the handoff complete after
  writing the asset and job. Revalidate paths, sizes and owner before
  each transfer. Expired grants and sign-out discard signed URLs.
- Replay an uncertain gallery batch by its private original keys after
  reading the owner tour. Require matching scene, job, processed web
  image and privacy report before assembly. Check the scene again before
  publication. A declined item may be skipped. A completed image without
  privacy confirmation blocks publication. Cancellation checks uncertain
  completion first. A completed original is left for the tour purge.

- 2026-12-22, T6. Save the owner, session, parent and approval for a new
  share link in `cloud_owner.json`. Keep capture log v1 unchanged. Store
  private upload keys and receipts in the queue. Never persist signed URLs.
  Each mobile save covers one room and one waypoint, so one stitch job
  and the next image job are enough for a queue row. Reconcile an uncertain
  frame against the owner session before registering it again. Recheck the
  account, local asset and job revision before each action. Replace a
  scene only while the tour and previous image still match.

- 2026-12-22, T5. Bind the JWT and any refresh replay to the initiating
  Supabase user. A signed PUT uses a separate client, streams only the
  requested range, blocks redirects and drops storage response messages.
  A missing ETag is a failed part. D18 applies only to a failed stitch.
  If stitching succeeded but delivery failed, use the zero-credit
  `POST /scenes/{scene_id}/preprocess` with `{}`. Never retry a stale image.
- A new capture draft starts private. The API makes a private draft
  public if it is published directly. After consent, set the new
  share-by-link draft to unlisted before publishing it. Do not change
  visibility or publish on a room update or replacement of an existing tour.

- 2026-12-22, T2. Hold guided uploads at `awaitingCaptureSession`
  until T6. Block queued legacy steps and direct sharing of unpublished
  previews. Keep old remote IDs and outstanding stitch job IDs for
  reconciliation. Do not upload the local stitch, republish it, or erase
  the source frames. An already sent legacy request may still complete
  remotely. No live service was queried or changed in these checks.

- 2026-12-22, T1. Use Flutter 3.50.4 and the official `material_ui`
  1.14.0. Regenerate the localizations and the three Pigeon outputs.
  CI checks the lockfiles and binding parity. Use Gradle 9.5.0-bin with
  its published SHA-256, AGP 9.2.1 and Kotlin 2.4.10. The installed SDK
  supports these versions. Keep the application ID and signing unchanged.
- 2026-12-22, T1. Android checks the camera in a worker. Quick needs
  API 30 for Camera2 zoom results. Start and each shot verify the physical
  lens and zoom. Require a REALTIME timestamp source. Reject a shutter
  without a matching result or motion readings within a 60 ms interval.
  A temporary surface lets CameraX report K before Flutter shows the
  preview. Dart converts the Android axes at the Pigeon boundary. T2
  carries the same orientation into aim, restart and re-anchor.

### Review changes on 2026-12-22

These changes apply to the task list and tests below.

- T1 to T3. Resolve camera capability without blocking the Android main
  thread. Check zoom and the active physical lens at the time of exposure.
  Reject an unverified camera clock or missing samples. Test timestamp
  matching, shutter interpolation, EXIF, and orientation 90 and 270 through
  aim, lab, restart and re-anchor. Keep a short, bounded sample interval.
- T2. Handle a terminal `capture_failed` on each pose subscription, including
  restart and re-anchor (PR 104 R7). Serialize suspension with an in-flight
  shutter. Test the recovery screen and resumption with a fake stream.
  Device confirmation on iPhone stays NOT-RUN until the owner tests it.
- T2 and T3. Keep guided capture available in release builds (TD-028).
  Block ownerless legacy records. Offer explicit local removal (TD-032).
  Preserve other users' records. Use `dangerStrong` for danger text on light
  backgrounds where AA requires it (TD-033). Test both themes.
- T2, T4 and T8. Ask for consent before capture and upload. Explain rights,
  frame upload, blur, credit use and the public location from GPS or EXIF.
  Test denial in English and Hindi. Never publish a local preview or use an
  unprocessed upload as public fallback. Keep the local preview on failure.
- T5. Wait for the backend review. Sync models with the actual spec. Test
  empty `image_url`, nullable `assets`, `vr_url`, `processing_error`,
  `is_processed`, owner `assets.original.key`, `source_mode` and job results.
  Follow `next_job_id` to either preprocess or derive, then read the scene.
  A stale derive or a replaced image must not start a new paid attempt.
- T5 to T7. Send ticket headers. Disable redirects and redact signed URLs.
  Test recreation after each stage, 401 and 403 from storage, missing ETag,
  URL renewal, lost completion, 51 files with one failure and concurrent
  retries. Reconcile uncertain completion before any abort.
- T6. Make `InMemoryStore.update` call `readAll` (R8). Test a read error in
  both merged saves. Use `saveRoomMerged` after network calls. Cover a rename
  or delete during upload. An existing remote scene ID alone cannot complete
  a pending job. Deduplicate a repeated guided save. Validate every local
  file path against the session root using the resume checks.
- T7. Store a manifest below the protected captures directory before queueing
  intake. Cover process death, the orphan sweep, cancel, local removal,
  delete and account purge. Restrict cleanup to this owner and this asset.
- T8. Coordinate `?scene=<id>` with the web viewer. Verify a non-main scene.
  Keep the embed code generators and their golden file unchanged.


- Decision D1: Android runs Quick (mode B) only: game rotation vector + the ultra-wide lens at the minimum CameraX zoom ratio (< 1). A phone with no zoom ratio < 1 or no `TYPE_GAME_ROTATION_VECTOR` has no runnable guided mode and keeps `CaptureScreen`.
  Rationale: capture log v1 has `motion_ultrawide` but no gyro + main-lens mode, and the log contract is out of scope. A main-lens mode needs a log mode first (docs note N1; TD row).
  Date/Author: 2026-12-21 / planner.
- Decision D2: On Android the mode picker shows only runnable modes (goal). iOS keeps the P0 rule (blocked modes show with reasons). On both, the user taps a mode; the app never picks, also when only one mode can run.
  Date/Author: 2026-12-21 / planner.
- Decision D3: The plugin sends the raw game rotation vector quaternion (`PoseFrameMsg.androidDevice`) and the camera `SENSOR_ORIENTATION`. Dart converts it to the log convention (formula in Interfaces), because Dart has unit tests for the axis maths.
  Date/Author: 2026-12-21 / planner.
- Decision D4. Buffer native game rotation samples for at least two seconds. Interpolate at the shutter timestamp from the matched Camera2 result. Use REALTIME or verify a clock mapping. Mark capture unavailable when the clocks cannot be matched.
  Date/Author: 2026-12-22 / planner.
- Decision D5: K comes from Kotlin per frame, in pixels of the stored JPEG grid (sensor-native landscape, EXIF orientation rewritten to 1). Preferred source: `LENS_INTRINSIC_CALIBRATION` of the active physical camera, rescaled from its active array to the output crop. Fallback: `fx = fy = f_mm / (physW_mm / pixelArrayW) · (outW / cropW)`, centre principal point. Distortion correction is set to `HIGH_QUALITY` when listed; `distortion` is always null in P1 because capture log v1 has no distortion field (TD row). The Camera2 `LENS_DISTORTION [k1..k5]` → OpenCV `[k1,k2,k4,k5,k3]` mapping is noted for later.
  Date/Author: 2026-12-21 / planner.
- Decision D6: The preview platform view is CameraX `PreviewView` (`camera-view`) when Gradle can fetch it; otherwise a `TextureView` with a `Preview.SurfaceProvider`. Dart shows it with `AndroidView` and view type `kPanoCapturePreviewViewType`.
  Date/Author: 2026-12-21 / planner.
- Decision D7. Keep the preview on the phone. A new capture creates a private draft through the session API. Send the tour ID for an existing tour. Use replace only for an authorized existing scene. Publish after privacy processing succeeds and the user consents.
  Date/Author: 2026-12-22 / planner.
- Decision D8: Frames go up in the **app yaw** frame: `q_app = rotateYaw(q_raw, −yawOriginRawDeg)` and `p_app = rotateVec(yawRotation(−yawOriginRawDeg), p_raw)`. Target 0 is then pano yaw 0 in the device preview and in v3.
  Date/Author: 2026-12-21 / planner.
- Decision D9: Two sidecar files in the session folder; `session.json` does not change. `map_anchor.json` is written once at capture start (T3). `cloud_meta.json` is written by `saveGuidedCapture` before it clears the record (T3). Shapes in Interfaces.
  Date/Author: 2026-12-21 / planner.
- Decision D10: The session `capture_meta` carries `capture_mode` = the log `mode` of `session.json` (`arkit_main`, `motion_ultrawide`), `lens` (`wide`, `ultra_wide`), `pose_source` (`arkit`, `coremotion`, `game_rotation_vector`) from `cloud_meta.json`. Frame metadata never carries `capture_mode`. No value has a fallback: when `session.json` or `cloud_meta.json` cannot be read, the cloud steps stop with the code `LOG_UNREADABLE` and the preview stays.
  Date/Author: 2026-12-21 / planner.
- Decision D11: One stitch group per capture: `room_id` = log `session_id`, `waypoint_id` = `w0`, `waypoint_index` = 0, `frame_index` = log frame index, `room_label` = asset or room name (≤ 255).
  Date/Author: 2026-12-21 / planner.
- Decision D12: The session `location` goes only with a new-tour capture (asset job) and only when latitude and longitude exist. A room capture sends none (the tour heading is the bearing of the first scene's yaw 0). Both send `compass_heading_deg` on the frame of target 0 when a heading exists.
  Date/Author: 2026-12-21 / planner.
- Decision D13. Sample the north attitude before AR. Pair it with a simultaneous raw yaw or a stable initial pose. Heading is the camera bearing plus the signed change from that yaw to the yaw origin, wrapped to [0, 360). Discard a tilted, stale or uncertain measurement. Never pair a delayed GPS response with the latest yaw.
  Date/Author: 2026-12-22 / planner.
- T3 implementation, 2026-12-22. The native read reserves 500 ms of a three-second timeout for the attitude. Pigeon adds `attitudeTimestampS` so Dart can compare camera and compass clocks without using GPS time. The first three stable poses pair a fresh heading. The fix is written at open and the paired heading is committed by atomic replacement on the first saved frame. A restart before that frame discards the pending heading. This avoids carrying a heading across an unrelated yaw origin. No coordinate is required for capture.

- Decision D14. Ask once through PermissionGate before session start. Read GPS outside AR with a timeout. Keep the attitude timestamp independent. Continue without a fix on denial or timeout. Drop a late result after discard.
  Date/Author: 2026-12-22 / planner.
- Decision D15. Persist an Idempotency-Key per owner and attempt before session create, tour create and assembly. Replay the same request after a lost response (F19). Use a fresh key only for a new, explicit attempt. Register by session, room, waypoint and index. Replay upload batches by original key and reconcile item results.
  Date/Author: 2026-12-22 / planner.
- Decision D16: Cloud-step failures never fail the asset. 400 `CAPTURE_NOT_STITCHABLE`, 402 `QUOTA_EXCEEDED`, 503 `R2_NOT_CONFIGURED`, 404/409 upload codes, and a failed job (`STITCH_QUALITY_FAILED:`, `FRAME_GEOMETRY_MISMATCH:`, …) end the cloud steps with `cloudStitchFailed = true` and a stored code; the asset stays `ready` with the preview. Network errors, 408, 429 and 5xx retry with the queue backoff; 401 holds for auth.
  Date/Author: 2026-12-21 / planner.
- Decision D17: The job follow has its own limit: poll every 5 s, back off to 60 s, stop after 2 h with code `TIMEOUT`. "Retry refinement" first reads the old jobs again; only a final failure starts a new attempt.
  Date/Author: 2026-12-21 / planner.
- Decision D18: "Retry refinement" on a guided asset makes a new session on the same tour that re-registers the stored R2 keys (no re-upload) and completes with `replace`. It costs 5 credits again. It never calls the legacy `requestCloudStitch`.
  Date/Author: 2026-12-21 / planner.
- Decision D19. Run v3 when the user consents. Keep the instant preview private on the phone. ProcessingPreference applies only to legacy capture.
  Date/Author: 2026-12-22 / planner.
- Decision D20: A room keeps its cloud state in its queue job only (`Room` gets no field; `models.dart` is at 586 lines). The room list shows sign-in and failure state and requires confirmation for paid retries. Per-frame progress remains open.
  Date/Author: 2026-12-21 / planner.
- Decision D21: Local frames stay on the phone after upload (TD-030 is updated, not closed).
  Date/Author: 2026-12-21 / planner.
- Decision D22: Gallery picker: `file_picker` (MIT; record the version and licence) with two sources: Photos (`FileType.image`, multiple) and Files (`FileType.custom`, extensions `jpg jpeg png webp heic heif insp insv`). The picker must give the original bytes (GPano kept). If `flutter pub get` cannot fetch it, or it breaks a build, use `image_picker` 1.2.4 (BSD-3, cached) for Photos only (`requestFullMetadata: true`, no resize) and drop Files; record that `.insp` is then caught only by the server 422. No new storage or photo permission (both pickers use the system picker).
  Date/Author: 2026-12-21 / planner.
- T4 implementation, 2026-12-22. Use `file_picker` 13.6.3 (MIT) with
  `android_file_picker` 2.4.1 and `file_picker_darwin` 2.7.1 (both MIT).
  Select the current iOS representation and disable compression. Promote
  the already locked pure Dart `xml` 7.0.1 (MIT) for namespace-aware GPano
  events. The backend now reads 256 KiB and uses stored dimensions before
  EXIF. Use that stricter bound, the same 16K area limit, 1% crop tolerance
  and horizontal seam rule. No new OS permission is requested.
- T4 drafts use `<docs>/intake/<assetId>/` with a private owner marker.
  Remove that marker at the T7 handoff, after writing the protected durable
  manifest. Never sweep a queued file as an abandoned draft.

- Decision D23: The local check reads headers only (≤ 1 MiB): JPEG SOF + APP1 XMP GPano, PNG IHDR (+ iTXt XMP), WebP VP8/VP8L/VP8X (+ XMP chunk). HEIC/HEIF and unreadable headers are `unknown` and go to the server. Rules mirror the backend intake table: `.insp`/`.insv` → reject (Insta360 message); GPano full → full; GPano partial → partial; no GPano and `|w/h − 2| ≤ 0.02` → full; `w/h > 2.02` → partial (accepted); `w/h < 1.98` → reject (not a panorama); size > 200 MiB → reject. The executor checks the backend intake code for EXIF orientation handling and mirrors it.
  Date/Author: 2026-12-21 / planner.
- Decision D24. Use bare Dio for signed PUTs. Persist multipart ID, part size, ETags and the stage. Renew multipart URLs with POST /tours/{id}/uploads/refresh and key, multipart_upload_id, content_type and size_bytes. Never persist credentials. Complete both transfer kinds. Reconcile response loss before retrying.
  Date/Author: 2026-12-22 / planner.
- Decision D25: Gallery upload is a queue job of kind `intake`, id `intake-<assetId>`: createTour (unlisted) → per item ticket/transfer/complete → `from-uploads` (≤ 50 items per call) → follow each scene job → assemble → follow `generate_tour` → publish. Assembly failure (402, 409 `SCENE_NOT_READY`, job failed) is non-fatal: the tour is published with the ready scenes. 409 `SCENES_PROCESSING` waits and retries. The asset is `ready` when at least one scene is ready, `failed` when none is.
  Date/Author: 2026-12-21 / planner.
- Decision D26: E3 for mobile: `tool/gen_enums.py` reads `360ghar-backend/docs/openapi.json` (default, `APP.parents[2]`) with a `--spec PATH` override, not the web copy. Fixtures come from `tool/api_fixtures.py` run in the backend environment with `uv run --frozen --no-sync --project <backend>`; the backend `git status --short` must not change.
  Date/Author: 2026-12-21 / planner.
- Decision D27. Add API methods in backend_api_v2.dart. Split DTOs into files. Update api_dtos.dart for the existing scene and job models. Keep each file under 600 lines.
  Date/Author: 2026-12-22 / planner.
- Decision D28: A room is a guided room when its `panoramaPath` ends with `/stitch/panorama.jpg` and `<dir>/session.json` exists; `<dir>` is its session folder.
  Date/Author: 2026-12-21 / planner.
- Decision D29. The View action on a refined asset opens its exact scene, including a non-main room, via the web viewer scene parameter.
  Date/Author: 2026-12-22 / planner.
- Decision D30: Android uses the existing `GUIDED_CAPTURE` kill switch. TD-028 is extended to Android (no device has run it).
  Date/Author: 2026-12-21 / planner.

## Outcomes & Retrospective

- Review follow-up, 2026-12-23. The focused queue, room, gallery, privacy
  and sharing run passed 219 tests. Plugin analysis and all 11 tests
  passed. Pigeon output, generated enums and 12 backend fixture groups
  matched. Android APK and Kotlin checks remain blocked. Flutter found no
  installed Android SDK and the SDK manager requires license acceptance
  to install the platform and build tools. No license was accepted.
  Xcode and physical-device validation remain outstanding on Linux.

- T9, 2026-12-22. The lockfile check, app and plugin analysis, docs
  harness and architecture check passed. Architecture examined 152 files
  with seven soft size warnings. The app ran 1,135 passing tests and
  skipped three opt-in checks for preview and legacy stitch performance
  and the seed fixture. The plugin passed 11 tests. Generated enums,
  capture log v1 and the shared embed fixture retained parity. The mobile
  docs now cover optional location, consent, storage, restart, retry
  costs, owner checks and the scene URL. Relative links and referenced
  tests were checked on the revised pages.
- The debug Android APK built on Flutter 3.50.4. Signature verification
  passed. The APK contains Flutter and OpenCV libraries for arm64-v8a,
  armeabi-v7a and x86_64. A fresh offline execution passed
  11 Kotlin JVM tests (8 camera math and 3 map anchor). Flutter warns of future minimums of AGP 9.3.1 and Kotlin 2.4.20.
  The pinned AGP 9.2.1 and Kotlin 2.4.10 remain accepted by this SDK.
  The current Linux environment has no Mac, Xcode or phone. Both iOS
  builds, device and live-service checks and native Hindi review remain
  NOT-RUN. No default mode has been selected.
- Notes for the root documentation owner. Android offers Quick when
  supported and always leaves mode selection to the user. Optional
  capture location, private frame upload, scene verification and the
  gallery assembly workflow are implemented in the app. The capture log
  still has no main-lens gyro mode or distortion field (N1).
  Document the capture, upload, image retry and assembly endpoints
  listed in N2. Sync mobile enums from the backend OpenAPI file (N3).
  The signed-in viewer opens the published scene with `scene=<id>`
  as described in N4. The share snippet and both goldens are unchanged.

- T8, 2026-12-22. Analysis and all 168 focused checks passed. Tests
  cover account changes, missing rows, a declined paid retry, free
  privacy retry, stopping a gallery upload and a non-main scene. Both
  languages passed, including the enlarged text retry dialog. The app
  suite passed 1,135 tests with three opt-in skips. Native-speaker
  review, a device WebView and live publication remain NOT-RUN.

- T7, 2026-12-22. Static analysis passed. The 266 focused tests include
  recovery at both store writes, a lost 50-item response in a 51-photo
  selection, URL renewal, receipt checks, mixed failures, a repeated tap
  and both languages. The full app suite passed 1,064 tests with three
  opt-in skips. No live storage, assembly, billing, picker devices or iOS
  builds were exercised.

- T6, 2026-12-22. The lockfile check and all 38 routing, permissions,
  orientation and auth tests passed after the upstream dependency merge.
  A late response from a previous user is rejected. The first broader
  queue run found that a standard save completing during sign-out could
  lose its pending job. A first local save now parks for the owner and
  cannot resume someone else's job. All 242 focused tests passed on
  rerun, including 31 new queue cases. Analysis, architecture and the
  docs harness passed. The full suite passed 1,024 tests with three
  opt-in skips. These use local files and fakes. Live R2, server jobs,
  credits, physical camera tests and both iOS builds remain NOT-RUN.

- T5, 2026-12-22. The enum generator passed both default and explicit
  `--spec` checks. All 19 request schemas matched the backend field and
  required-key sets. All 11 enum sets matched. Capture log v1 still matches
  both golden copies. The 125 focused contract and authentication tests
  passed. Analysis, docs and architecture passed with the existing eight
  size warnings. The full suite passed 984 tests with 3 performance
  skips. Storage PUTs and API responses used fakes and fixture bytes.
  Live storage, billing, the two iOS builds and devices remain NOT-RUN.

- T4, 2026-12-22. The local-only route supports Photos and Files.
  A fake system picker confirmed original bytes without a filesystem
  path or size. Consent, permission boundaries, cleanup after an
  interrupted draft and per-account isolation passed. The first full
  gate passed 951 app tests. With the content-grant and incomplete
  metadata regressions, the rerun passed 953. Three opt-in performance
  tests stayed skipped, one also requiring a fixture directory. Real
  picker behaviour on phones, iOS simulator and iOS device builds
  remain NOT-RUN. Upload and the launcher wait for T7.
  The final local gate passed both analyzers, docs, architecture (131
  files, eight existing size warnings), 11 plugin tests, 11 Kotlin tests
  and the debug APK. The v2 signature verified. Flutter and OpenCV
  libraries were present on arm64-v8a, armeabi-v7a and x86_64. The
  merged permission list matched T3 exactly.

- T3, 2026-12-22. Pigeon regeneration was byte-stable. Both analyzers
  passed, the plugin passed 11 tests, and all 11 Kotlin tests passed.
  The complete app rerun passed 924 tests with three performance skips.
  A signed debug APK built with Flutter and OpenCV for all three ABIs.
  The merged Android manifest has optional GPS and foreground coarse
  and fine location, with no background location. Both iOS builds and
  real sensor checks are NOT-RUN. The Linux Swift syntax preflight still
  reports its baseline diagnostic on the unchanged void success reply.

- T2, 2026-12-22. Android Quick at 90° and 270° reached the preview
  stitch in a synthetic replay and recorded `game_rotation_vector`.
  The app suite passed 898 tests with three skips. Subsequent focused
  runs passed 35 widget tests and 16 lab tests, including three more cases
  for the stored Quick mode, pivot direction and lab camera loss. The
  plugin passed ten tests. Do not infer a device result from the replays.
  Both iOS builds and physical camera tests remain NOT-RUN.

- T1, 2026-12-22. Both analyzers, lockfile checks, binding regeneration,
  docs and architecture passed. The architecture check still has eight
  existing size warnings. App tests passed 858 with three performance
  skips. Plugin tests passed 10. The JVM ran eight CameraMath tests with
  no failures or skips. The full gate failed at `:app:mergeDebugNativeLibs`
  when the shared disk filled and Gradle could no longer make transform
  directories. The full APK retry passed during T2 with more space.
  `apksigner verify --verbose` found one v2 signer. `unzip -l` showed
  Flutter and OpenCV libraries for arm64-v8a, armeabi-v7a and x86_64.
  The offline Kotlin check passed. Flutter warns about future minimums
  for AGP and Kotlin. The two
  iOS builds and device checks are NOT-RUN. No Mac or phone here.

## Context and Orientation

Read first: `../../../AGENTS.md`, `../../../ARCHITECTURE.md` (both in `mobile/`), `ws1-m1-1-capture-ux.md` (Decision Log and Interfaces), `../../../../docs/capture-log-v1.md`.

Code this plan changes (lines at plan time):

- Plugin `app/packages/pano_capture/`: `pigeons/messages.dart` (Pigeon 26.3.4; outputs `lib/src/messages.g.dart`, `ios/Classes/Messages.g.swift`), `lib/pano_capture.dart` (facade, `PanoCapturePreview`: `UiKitView` on iOS, black box elsewhere), `ios/Classes/*.swift`, `pubspec.yaml` (iOS only), `test/`.
- Capture feature `app/lib/features/capture/`:
  - `data/pano_capture_provider.dart` (`captureCapabilityProvider` returns null off iOS; `modeBlocksOf`), `data/pano_frame_mapping.dart` (`logQuatOf`, `frameFromMsg`; backends arkit/coremotion only), `data/capture_log_writer.dart`, `data/capture_session_store.dart`.
  - `domain/capture_mode.dart` (`CaptureMode {precise, quick}`, `ModeBlockReason`, `modeBlockReasons`), `domain/pose_conversion.dart` (`Quat`), `domain/pose_math.dart` (`rotateYaw`, `yawRotation`, `rotateVecInverse`), `domain/screen_projection.dart` (`PreviewProjector`, iOS axis rule), `domain/capture_log.dart` (372), `domain/capture_log_enums.dart` (`TrackingBackend.gameRotationVector` exists), `domain/guided_session.dart` (`GuidedSessionRecord {sessionId, sessionDir, mode, plan, yawOriginRawDeg, …}`).
  - `presentation/guided_run.dart` (`_configFor`: precise → arkit + wide; quick → coremotion + ultraWide), `presentation/guided_aim.dart` (yaw origin: first pose with |pitch| < 60°), `presentation/guided_save.dart` (`guidedAsset`, `saveGuidedCapture`), `presentation/capture_entry_screen.dart` (262; legacy when capability null or all modes blocked), `presentation/widgets/mode_picker_sheet.dart`, `widgets/pivot_ring.dart` (iOS axis rule), `widgets/guided_preview.dart`.
- Upload: `core/upload/upload_queue.dart` (559; `part 'upload_pipelines.dart'` 500), `upload_step_rules.dart` (117; `resumeStep`, `failureAction`), `upload_sweep.dart` (`sweepStuckUploads`). Job kinds `asset`, `room`, `spatial`. `kind != 'room'` means "the asset job" at `upload_queue.dart:105,127`, `upload_pipelines.dart:369`, `upload_sweep.dart:78`.
- API: `core/api/backend_api.dart` (357; `_send`, `_listAll`, bare Dio for Cloudinary), `core/models/api_dtos.dart` (546; `AiJobSnapshotDto`), `core/models/wire_enums.dart` (generated), `core/models/models.dart` (586; `ScanAsset.cloudStitchPending/cloudStitchFailed/captureLogDir`, `Room`).
- Wiring: `app/lib/main.dart` builds `UploadQueue(store, api, …)` and `LocalAssetRepository`.
- Assets UI: `features/assets/presentation/asset_detail_screen.dart` (586, English text, TD-029; cloud banner with "Retry refinement" and "Use current panorama"), `asset_list_screen.dart` (FAB → `/capture`).
- Permissions: `core/permissions/permission_rationale.dart` (`PermissionGate`, `requestCameraWithRationale`). ARB keys `permissionLocationRationale`, `permissionPhotosRationale` exist; iOS Info.plist has the location and photo strings (en, hi); Android `res/values{,-hi}/strings.xml` have the rationale strings.
- Contract tooling: `app/tool/gen_enums.py`, `app/tool/api_fixtures.py`, `app/test/contract/{backend_api_test,models_test,wire_enums_test,support}.dart`, `app/test/fixtures/api/*.json`, `app/test/fakes.dart` (`FakeBackendApi extends BackendApi`).
- Test helpers: `test/support/{fake_pano_capture,pose_replay,capture_entry_overrides,l10n_app,guided_capture_harness,synthetic_capture}.dart`.
- Android: `app/android/app/build.gradle.kts` (namespace and `applicationId` `app.agentpilot.tours360` — never change), `compileSdk = maxOf(flutter.compileSdkVersion, 37)`, Java 17, AGP 9.0.1, Kotlin 2.3.20, `android.builtInKotlin=false`. Manifest: no permissions.

Terms: **app yaw** = raw yaw − `yawOriginRawDeg`; **preview** = a private image on the phone; **cloud steps** = the capture-session steps before publish; **intake** = gallery upload.

## Plan of Work

Tasks run in order. T1–T4 need no backend. T5–T8 need the backend P1 contract in `360ghar-backend/docs/openapi.json`; T5 starts with the E3 sync, and T6–T8 re-run it if the backend document changed since T5 (`git -C ../../../360ghar-backend log -1 --format=%h -- docs/openapi.json`).

### T1 — `pano_capture` Android (M1.5 native)

1. Pigeon delta (Interfaces "Pigeon delta T1"): add `kotlinOut: 'android/src/main/kotlin/com/tours360/pano_capture/Messages.g.kt'` with `KotlinOptions(package: 'com.tours360.pano_capture')`; enum values `PoseFrameMsg.androidDevice`, `PoseSourceMsg.gameRotationVector`; `IntrinsicsMsg.sensorOrientationDeg` (int?); `CapabilityMsg.sensorOrientationDeg` (int?) and `minZoomRatio` (double?). Run `dart run pigeon --input pigeons/messages.dart` in the plugin folder. Fix every exhaustive switch in Swift and Dart (`logQuatOf`, `frameFromMsg`, the Swift plugin) so iOS still builds; iOS never sends the new values.
2. `pubspec.yaml`: `android: {package: com.tours360.pano_capture, pluginClass: PanoCapturePlugin}`. Create `android/` from the Flutter plugin template in the lane scratch folder (Kotlin, Gradle Kotlin DSL if the template gives it), then copy only the needed files. Plugin `namespace = "com.tours360.pano_capture"` (this is not the app id). Dependencies: CameraX `camera-core`, `camera-camera2`, `camera-lifecycle` 1.6.2 (cached), `camera-view` 1.6.2 when it resolves (D6), `androidx.exifinterface`, `androidx.core`; `testImplementation junit:junit:4.13.2`.
3. Kotlin files (each ≤ 400 lines): `PanoCapturePlugin.kt` (FlutterPlugin + ActivityAware; registers the host API, the pose event channel and the preview view factory), `CameraSession.kt` (CameraX: own `LifecycleOwner`, back camera, `Preview` + `ImageCapture` at the largest 4:3 size, zoom = `minZoomRatio` when < 1 for `LensMsg.ultraWide`, `Camera2Interop` session capture callback to read `TotalCaptureResult` per still, matched by `SENSOR_TIMESTAMP`), `ExposureLock.kt` (AE/AWB lock through `Camera2CameraControl`; `CONTROL_AE_ANTIBANDING_MODE_50HZ` when listed in `CONTROL_AE_AVAILABLE_ANTIBANDING_MODES`; focus lock with `startFocusAndMetering` at the centre; returns `LockResultMsg`), `PoseSource.kt` (`TYPE_GAME_ROTATION_VECTOR` at `SENSOR_DELAY_GAME`, ring buffer, slerp, ≤ 30 Hz event stream; D4), `CameraMath.kt` (pure: K rule of D5, crop for 4:3, slerp, WB gains `[R, (Geven+Godd)/2, B]`), `FrameWriter.kt` (JPEG bytes as delivered, EXIF orientation rewritten to 1, check width ≥ height, preview JPEG with the long side `previewLongSide`), `PreviewViewFactory.kt`.
4. Capability on Android: `arkitHighRes = false`; `ultraWideAvailable = minZoomRatio < 1`; `motionAvailable` = a game rotation vector sensor exists; `sensorOrientationDeg`; `device.platform = "android"`, `osVersion = Build.VERSION.RELEASE`. `startSession` with `PoseSourceMsg` other than `gameRotationVector` or without camera permission throws `PlatformException` codes `unsupported` / `permission_denied` (same codes as iOS).
5. Dart facade: `PanoCapturePreview` returns `AndroidView(viewType: kPanoCapturePreviewViewType)` on Android.
6. Tests: plugin `test/` (Dart facade: Android preview widget type; new enum round trip through the fake host API); Kotlin JVM tests `android/src/test/kotlin/.../CameraMathTest.kt` (K from a known focal length and sensor size; intrinsic calibration rescale; 4:3 crop; slerp half-way; gains). Run `cd app/android && ./gradlew :pano_capture:testDebugUnitTest --offline`; if Gradle cannot run it offline, record the error and mark it NOT-RUN.

### T2 — Dart Android integration

1. `features/capture/domain/android_pose.dart`: `Quat logQuatFromAndroid(Quat deviceToWorld, int sensorOrientationDeg)` (Interfaces "Android pose rule"). `pano_frame_mapping.dart`: `logQuatOf` handles `androidDevice` (needs the sensor orientation: pass it in, or carry it on the controller from the capability); `frameFromMsg` maps `PoseSourceMsg.gameRotationVector` → `TrackingBackend.gameRotationVector`.
2. `PreviewProjector({k, viewSize, sensorOrientationDeg = 90})`: 270 mirrors the rule (portrait x = `v`, portrait y = `k.width − u`; `screenDirection` signs flip). `PivotRing` takes the same parameter. Tests for 90 and 270.
3. `captureCapabilityProvider` runs on iOS and Android. `modeBlockReasons(…, isIos)`: `needsIos16` only on iOS; on Android precise → `arkitUnavailable`; quick → `noUltraWideCamera` / `noMotionSensors` as today. `modeBlocksOf(cap)` reads `cap.device.platform`.
4. Capture entry and picker: on Android pass only modes with no block reasons to `ModePickerSheet` (D2); the stored-mode rule and the "Change" chip use the same filtered set. No auto-pick.
5. `guided_run.dart` `_configFor`: on Android, quick → `gameRotationVector` + `ultraWide`; the log mode is `motion_ultrawide`. Precise on Android never starts (assert).
6. Before `PanoCapture.start` on Android: `requestCameraWithRationale`; denied → the existing permission error state.
7. Tests: an Android pose replay fixture (synthetic device-to-world quaternions for a Quick plan, sensor orientation 90 and 270) through `fakePanoCapture`; controller test: Android Quick reaches the preview stitch; entry test: Android shows only Quick; Android with no ultra-wide opens `CaptureScreen`; iOS picker unchanged.

### T3 — Map anchor and capture sidecars

1. Pigeon delta T3 (Interfaces): `HeadingFrameMsg`, `MapAnchorRequestMsg`, `MapAnchorMsg`, `@async MapAnchorMsg readMapAnchor(MapAnchorRequestMsg request)`. Swift: `CMMotionManager` device motion with `.xTrueNorthZVertical` (or `.xMagneticNorthZVertical` when the first is not in `availableAttitudeReferenceFrames()`), one sample; `CLLocationManager.requestLocation()` with the timeout, only when authorized; `heading accuracy` from `CLLocationManager.heading?.headingAccuracy` when available. Add `CoreLocation` to the podspec frameworks. Kotlin: one `TYPE_ROTATION_VECTOR` sample (accuracy from `SensorEvent.values[4]` when present, in radians → degrees); `LocationManagerCompat.getCurrentLocation` (GPS, else network) with the timeout; `GeomagneticField` declination from the fix. Each part is optional in the reply; the call never throws for "no fix" or "no sensor".
2. `features/capture/domain/map_anchor.dart` (pure): `double? cameraBearingDeg(Quat deviceToRef, HeadingFrame frame)` (Interfaces "Bearing rule"); `double? headingAtYawOrigin({bearingDeg, rawYawAtReadDeg, yawOriginRawDeg})` (D13); `MapAnchor` model with `toJson`/`fromJson` (`map_anchor.json`, Interfaces).
3. `features/capture/data/map_anchor_store.dart`: read once per session (skip when `map_anchor.json` exists, so resume does not read again), write atomically (temp file + rename).
4. Read the anchor once before start (D13, D14). Save the timestamp and pair the heading at the origin. Drop late data when the owner or session changes.
5. Android manifest (`app/android/app/src/main/AndroidManifest.xml`): `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `<uses-feature android:name="android.hardware.location.gps" android:required="false"/>`. The plugin manifest declares `CAMERA` and `<uses-feature android:name="android.hardware.camera" android:required="false"/>`.
6. `cloud_meta.json` (Interfaces): `saveGuidedCapture` writes it from the record (yaw origin, app mode, log mode, lens, pose source, target count) before it clears the record; a write failure fails the save (the record stays, as for other save errors).
7. Tests: bearing rule cases (Interfaces); heading at yaw origin with wrap-around (359° + 2° turn); pitch > 60° → null; `MapAnchor` JSON round trip; controller test with the fake plugin: one `readMapAnchor` call, file written, permission denied → capture continues and no file has a location; `saveGuidedCapture` writes `cloud_meta.json` with the record values.

### T4 — Gallery pick and local panorama check (no upload)

1. Add the picker package (D22); record version and licence in this Decision Log.
2. `features/intake/domain/pano_probe.dart` (pure, bytes in): `PanoProbe probePano(Uint8List head, {required String fileName, required int sizeBytes})` → `{format, width?, height?, gpano?: {projection, fullW, fullH, croppedW, croppedH, left, top}, exifOrientation?}`. `features/intake/domain/intake_rules.dart`: `IntakeVerdict classify(PanoProbe p)` → `full | partial | unknown | rejectInsta360 | rejectNotPanorama | rejectTooLarge | rejectUnsupported` (D23).
3. `features/intake/data/intake_picker.dart` (the package behind an interface `IntakePicker { Future<List<PickedFile>> pickPhotos(); Future<List<PickedFile>> pickFiles(); }`, a provider, and a fake for tests); `intake_files.dart` copies accepted files to `<docs>/intake/<assetId>/NNN.<ext>` and reads at most 256 KiB for the probe.
4. `features/intake/presentation/intake_screen.dart` + `intake_controller.dart`: pick → list with thumbnail (from the file when decodable, else an icon), verdict text and a remove button; "Upload N photos" stays disabled in T4 (T7 enables it). Route `/upload` in `core/router.dart`. No entry point yet (T7).
5. Strings en + hi with the new prefix `intake` (add it to `test/l10n_test.dart`). The Insta360 text: "Export as 360 photo from the Insta360 app first".
6. Tests: probe fixtures built in the test (a JPEG with an APP1 XMP GPano packet, full and partial; a 2:1 JPEG without XMP; 2.5:1; 1.5:1; PNG IHDR; WebP VP8X and VP8L; a truncated header; `.insp` name); classify table; widget test with a fake picker (verdict texts in en and hi).

### T5 — E3 sync, DTOs, API calls, R2 transfer (needs backend)

1. Check that `360ghar-backend/docs/openapi.json` has the P1 paths (`/api/v1/capture-sessions/{session_id}/complete` body, `/api/v1/tours/{tour_id}/scenes/from-uploads`, `/api/v1/ai/tours/{tour_id}/assemble`). If not, stop and report (the backend lane is not done).
2. `tool/gen_enums.py`: `SPEC = APP.parents[2] / "360ghar-backend" / "docs" / "openapi.json"`, `--spec` override, header text; `USED` += the enums the app now reads (at least `TourUploadKind`, `CaptureSessionStatus`; `AIJobType` gains `pano_preprocess`; use the names in the document). Run `python3 tool/gen_enums.py`, then `--check`. Update `wire_enums_test.dart` for the new sets.
3. `tool/api_fixtures.py`: fix the docstring path; add samples for `CaptureSessionCreate` (P1 fields), `CaptureFrameCreate` with `r2_key` and full v3 metadata, `CaptureSessionComplete`, the session response with `processing`, `TourUploadCreate`/`TourUploadTicket` (single and multipart)/`TourUploadResult`, `SceneFromUploads` request/response, assemble request, `PanoStitchV3Result`, `PanoPreprocessResult`; add the new request schemas to `request_schemas.json`. Run it (Concrete Steps) and check that the backend `git status --short` did not change.
4. DTOs (D27): `capture_session_dtos.dart` (`CaptureSessionDto {id, tourId, status, createdTour, processing?}`, `CaptureProcessingDto`, `CaptureProcessingItemDto {roomId, waypointId, sceneId, jobId, frameCount, replaced, status, nextJobId?}`, `CaptureFrameDto {id, r2Key?, frameIndex, roomId, waypointId}`, request bodies `CaptureSessionCreateBody`, `CaptureFrameBody`, `CaptureFrameMetadataBody` with `toJson` that writes only declared keys and omits nulls); `intake_dtos.dart` (`UploadTicketDto`, `UploadPartDto`, `UploadResultDto`, `FromUploadsItemDto {index, originalKey, scene?, job?, error?}`, `AssembleBody`). Every `fromJson` throws `FormatException` on a wrong type.
5. `backend_api_v2.dart` (Interfaces "API calls").
6. `core/api/r2_transfer.dart`: `R2Transfer { Future<void> putSingle(ticket, file, {onProgress}); Future<String> putPart(partUrl, file, offset, length) /* ETag */; }` on a bare Dio; errors map to `ApiException.fromDio(e, fromStorage: true)`.
7. `test/fakes.dart`: `FakeBackendApi` overrides for every new call, with scripted answers and call logs; a `FakeR2Transfer`.
8. Contract tests: each new call sends only declared keys (checked against `request_schemas.json`), parses the fixtures, and maps the error envelope codes (`INSTA360_EXPORT_REQUIRED`, `NOT_A_PANORAMA`, `CAPTURE_NOT_STITCHABLE` with `details.skipped`, `SCENES_PROCESSING` with `details.scene_ids`, `QUOTA_EXCEEDED`). Check that `ApiException` exposes `code` and `details`; extend it if not.
9. `docs/references/backend-api.md` and `docs/generated/feature-map.md`: the enum source path (the full docs pass is T9).

### T6 — Capture-session upload pipeline (needs backend)

1. Port in core: `core/upload/capture_upload_plan.dart` (`CaptureUploadPlan {title, captureMeta, deviceInfo, location?, frames: [CaptureFrameUpload {file, roomId, roomLabel, waypointId, waypointIndex, frameIndex, metadata: CaptureFrameMetadataBody}]}`, `typedef CaptureUploadLoader = Future<CaptureUploadPlan> Function(String sessionDir, {required String title, required bool newTour})`). `UploadQueue` gets an optional `captureUploadLoader`; `main.dart` passes the feature loader.
2. Loader `features/capture/data/capture_upload_loader.dart`: reads `session.json`, `cloud_meta.json`, `map_anchor.json`; builds frames in app yaw (D8) with the metadata mapping of Interfaces; `compass_heading_deg` on the frame whose target index is 0 (D12); `location` only when `newTour` and lat/lng exist. Throws `CaptureUploadUnreadable` (→ code `LOG_UNREADABLE`, D10).
3. Run csCreate → csFrames → csComplete → csFollow before publish. Persist ticket, PUT, complete and register separately per frame. Use D7 and D15. Follow the returned job chain. Refresh the scene and verify the image before publish. Never route the preview to the legacy uploader.
4. Asset flags: set `cloudStitchPending = true` at `csCreate`; failures by D16 set `cloudStitchFailed = true` and store `cloudErrorCode` in the job. The asset status stays `ready`.
5. `upload_step_rules.dart`: `resumeStep` for the cs steps; `failureAction` keeps the generic rules, and a new `cloudFailureCode(ApiException)` returns the D16 non-fatal code or null.
6. Retry (D18): `UploadQueue.retryRefinement(assetId)`: re-read the old jobs; if the old chain is still open, resume `csFollow`; if final-failed, start `csCreate` with `reuseKeys = true` (register the stored keys, no upload).
7. Audit the four `kind != 'room'` sites and the sweep: a guided asset in `ready` with an open cs job is not touched by the sweep; `upload_queue.dart` stays ≤ 590 lines (move code to the part file).
8. Tests (`test/capture_session_queue_test.dart`, loader test): happy path call order; kill after each sub-step and resume with no duplicate register (fake GET shows the frame); 402 / 400 `CAPTURE_NOT_STITCHABLE` / 503 → flags set, asset `ready`; job `STITCH_QUALITY_FAILED:` → failed code; follow timeout; retry reuses keys and sends no PUT; new and replacement room jobs; loader: app-yaw rotation of quaternion and position, metadata has no `capture_mode`, heading only on target 0, location only for a new tour, unreadable log → code.

### T7 — Gallery upload, scenes and assembly (needs backend)

1. `UploadQueue.enqueueIntake(ScanAsset asset, List<IntakeItem> items)` and the part `core/upload/upload_intake.dart` (D24, D25; job record in Interfaces). The intake asset: status `uploading`, `panoramaPath` = the first accepted copy, no `captureLogDir`.
2. Steps: `createTour` → `inUpload` (per item: ticket `pano_original` with the real content type and size → transfer → complete) → `inDerive` (`from-uploads`, chunks of 50; D15 guard) → `inFollow` (each scene job until final; item error codes stored) → `inAssemble` (`POST /ai/tours/{id}/assemble` with defaults; 409 `SCENES_PROCESSING` waits 30 s and retries; non-fatal by D25) → `inAssembleFollow` → `publish` → asset `ready` (or `failed` when no scene is ready).
3. Per-item 422 `INSTA360_EXPORT_REQUIRED` / `NOT_A_PANORAMA` (from the server) mark the item rejected; other items go on.
4. Intake screen: "Upload N photos" saves the asset and enqueues; then returns to the list. Entry point: an "Upload 360 photos" action on the asset list (app bar action or a second FAB action), text from ARB.
5. Check the sweep: an `intake` job is "the asset job" for its asset; the sweep never marks an intake asset failed for a missing panorama.
6. Tests (`test/intake_queue_test.dart`): single PUT and multipart (ETag persisted per part; kill between parts resumes at the next part); expired multipart ticket → renew missing parts; from-uploads partial errors; lost response → reconcile, replay with same key; 409 `SCENES_PROCESSING` wait; 402 on assemble → published, asset `ready`; all items fail → `failed`. Widget test: the entry point opens `/upload`; Upload enqueues one job.

### T8 — Asset UI for cloud refinement and upload state (needs backend)

1. Split `asset_detail_screen.dart` first: move the cloud banner and related helpers to `features/assets/presentation/widgets/cloud_refine_card.dart` and other sections to widget files until the screen is ≤ 450 lines.
2. `CloudRefineCard` (localized, prefix `cloud`): states from the asset flags and the job (`watchJob`): refining (with stage: uploading frames n/N, stitching, finishing), refined ("Refined panorama ready" + "View" → `/asset/:id/view`), failed (message by code: quality gate, not stitchable, quota, storage not ready, timeout, log unreadable, other) with "Retry refinement" (→ `retryRefinement`) and "Use current panorama" (clears `cloudStitchFailed`). A guided asset never reaches the legacy `enqueueUpload(status: pendingCloudStitch)` path.
3. `IntakeProgressCard` (prefix `intake`): items uploaded n/N, scenes ready, rejected items with reasons, assembly state.
4. Add `cloud` to the l10n prefix list. en + hi for all new text.
5. Widget tests for each state in en and hi; Retry calls `retryRefinement`; View navigates.

### T9 — Docs and full gates

Update mobile docs (Interfaces "Docs to update"), this plan (Progress, Surprises, Outcomes), a pointer line in `ws1-m1-1-capture-ux.md` ("P1 follow-up: `ws1-m1-5-android-and-cloud-capture.md`"), the tech-debt tracker and `QUALITY_SCORE.md`. Run the full gates (Concrete Steps). Write the docs notes for the root docs step into the Outcomes section.

### Task map

| Task | Needs backend | Main new files | Gates beyond analyze + tests + harness |
|------|---------------|----------------|----------------------------------------|
| T1 | no | plugin `android/**`, `pigeons/messages.dart`, generated files | plugin analyze/test; Kotlin JVM test (or NOT-RUN); `flutter build apk --debug`; both iOS builds (Pigeon) |
| T2 | no | `domain/android_pose.dart`, Android replay fixture | `flutter build apk --debug` |
| T3 | no | `domain/map_anchor.dart`, `data/map_anchor_store.dart`, Swift/Kotlin anchor | plugin analyze/test; apk; both iOS builds |
| T4 | no | `features/intake/**` | apk if the picker adds Android code; iOS simulator build if it adds iOS code |
| T5 | yes | `backend_api_v2.dart`, DTO files, `r2_transfer.dart`, fixtures | — |
| T6 | yes | `capture_upload_plan.dart`, `capture_upload_loader.dart`, `upload_capture_session.dart` | — |
| T7 | yes | `upload_intake.dart`, entry point | — |
| T8 | yes | `cloud_refine_card.dart`, `intake_progress_card.dart` | — |
| T9 | yes | docs | full gates |

## Concrete Steps

Flutter: `flutter` (JDK 21; Android SDK at `$ANDROID_HOME`). Never run Flutter commands for `360-ghar-app`.

Before each task (from `360-tours/`): `git log --oneline -20` and `git status --short`.

Per task, from `360-tours/mobile/app`:

    flutter analyze
    flutter test test/<your new or changed tests>
    flutter test

When the plugin changes (from `app/packages/pano_capture`):

    dart run pigeon --input pigeons/messages.dart   # only when pigeons/messages.dart changed
    flutter analyze
    flutter test

Kotlin JVM tests (T1, T3), from `app/android` (fetch stable dependencies first):

    ./gradlew :pano_capture:testDebugUnitTest --offline

From `360-tours/mobile`:

    ./scripts/check_docs_harness.sh
    dart run scripts/check_architecture.dart

Builds, from `app`: `flutter build apk --debug` (Kotlin, Gradle or Android config changed); `flutter build ios --simulator --debug` and `flutter build ios --debug --no-codesign` (Swift, Pigeon or iOS config changed). Only this lane runs iOS builds, one at a time. Simulator: only "iPhone 18 Pro"; never create, erase or boot extra devices.

E3 (T5), from `app`:

    python3 tool/gen_enums.py && python3 tool/gen_enums.py --check
    git -C ../../../360ghar-backend status --short > /tmp/before.txt   # use the lane scratch folder, not /tmp, if the brief requires
    uv run --frozen --no-sync --project ../../../360ghar-backend python tool/api_fixtures.py
    git -C ../../../360ghar-backend status --short | diff - /tmp/before.txt

Format only the files you write: `dart format <files>`. Never format `*.g.dart`, `messages.g.dart`, `app_localizations*.dart`. After ARB edits: `flutter gen-l10n` (config `app/l10n.yaml`).

Commit (from `360-tours/`), own paths only, after `git config user.email` prints `saksham1991999@gmail.com`:

    git add -- <paths>
    git commit -m "feat(mobile): <summary>" -- <paths>

On `index.lock`: wait 5 s and retry, up to 10 times; never delete the lock.

## Validation and Acceptance

- T1: plugin tests pass; Kotlin `CameraMathTest` passes (or NOT-RUN with the Gradle error); APK and both iOS builds pass.
- T2: with the Android replay fixture, the guided controller finishes a Quick capture and writes `session.json` with `mode = motion_ultrawide` and `tracking_backend = game_rotation_vector`; an upright north-facing pose gives log forward (0, 0, −1) and camera +y = log +x; Android picker shows Quick only; the iOS picker test is unchanged.
- T3: bearing tests pass for both frames; denying location does not stop a capture; `cloud_meta.json` and `map_anchor.json` match their shapes.
- T4: the classify table test passes for every row of D23; the screen shows the Insta360 message in en and hi.
- T5: `gen_enums.py --check` passes; contract tests pass; the backend checkout is unchanged.
- T6: queue tests prove: one session per attempt, no duplicate frame register after a kill, replace only on an existing scene, non-fatal codes keep the asset `ready`, retry reuses keys.
- T7: queue tests prove resumable multipart, the reconcile guard, the assembly wait, and the final asset status rule.
- T8: widget tests for every card state in en and hi.
- T9: every full gate passes (or is listed NOT-RUN with its reason). The 2026-12-22 baseline on Flutter 3.47.4 reproduced 855 passes, 3 skips and 8 plugin passes. Recheck all counts. Use macOS for both iOS builds.

## NOT-RUN checks

The following checks still require physical devices, macOS, a review
or a separate live run. The local Android tests and dependency fetch
are recorded in Outcomes.

1. Android camera on a device: preview view, 4:3 still size, zoom < 1 switches to the ultra-wide, AE/AWB lock, 50 Hz antibanding result, EXIF orientation 1 with sensor-native pixels (T1, T2).
2. Pose and shutter clock sync on a device (`SENSOR_INFO_TIMESTAMP_SOURCE`), pose drift of the game rotation vector during a capture (T1).
3. K accuracy against a calibration target, for the main and the ultra-wide lens (T1).
4. Preview dot alignment with sensor orientation 270 (T2).
5. GPS fix indoors, compass heading accuracy (indoor error about 17°), iOS true-north frame availability, Android declination (T3).
6. Picker behaviour: original bytes with GPano XMP kept, `.insp` selectable from Files, HEIC from Photos (T4).
7. Live backend: R2 presigned PUT and multipart, capture-session complete, stitch v3 and preprocess jobs, from-uploads, assembly, credits (T5–T8). Tests use fakes and fixtures only.
8. Hindi review by a native speaker (T4, T8; TD-029).
9. The M5 comparative device gate and the default-mode decision (never run, never recorded).
10. Both iOS builds require macOS and Xcode. The Linux workspace cannot
    compile the simulator or unsigned device target. Physical ARKit
    interruption, camera recovery and the native picker remain untested.
11. The live WebView, published link and QR flow need a real account and
    hosted media. No live account, worker, billing or store action was run.

## Idempotence and Recovery

- Every queue step persists its result before the next step. A kill at any point resumes at the persisted step (`resumeStep`). Calls that are not idempotent have the D15 guards.
- Pigeon generation is repeatable; re-run it after any `pigeons/messages.dart` edit and commit the generated files with it.
- `gen_enums.py` and `api_fixtures.py` rewrite their outputs fully; re-running gives the same bytes for the same backend document.
- `map_anchor.json` is written once per session (skip when present); `cloud_meta.json` is rewritten by each save attempt (same values).
- To back out a task: revert its commit (a human action; agents never revert). No step changes hosted state.

## Artifacts and Notes

### Notes for the root documentation owner

- N1. Capture log v1 has no gyro + main-lens mode and no distortion field. Android phones without an ultra-wide therefore have no guided capture (D1). A log v1.1 with `motion_main` and `distortion` would open them (needs backend golden parity).
- N2. Mobile now uses `/capture-sessions` for create, read, frames,
  complete and cancel. It also calls `/tours/{id}/uploads` for tickets,
  refresh, completion and abort, `/tours/{id}/scenes/from-uploads`,
  `/scenes/{id}/preprocess`, `/ai/tours/{id}/assemble` and
  `/ai/jobs/{id}`. Document Android capture, cloud refinement, map
  anchors and gallery upload in the root feature guide.
- N3. `tool/gen_enums.py` reads `360ghar-backend/docs/openapi.json` directly.
- N4. The owner viewer opens the published embed with `scene=<id>` when
  a remote scene is saved. The web route already accepts that parameter.
  The public share snippet remains byte-identical.

## Interfaces and Dependencies

### Pigeon delta T1 (`pigeons/messages.dart`)

    enum PoseFrameMsg { arkitCamera, coremotionDevice, androidDevice }
    enum PoseSourceMsg { arkit, coremotion, gameRotationVector }
    class IntrinsicsMsg { ... int? sensorOrientationDeg; }   // Android 90 | 270; iOS null (= 90)
    class CapabilityMsg { ... int? sensorOrientationDeg; double? minZoomRatio; }
    // PigeonOptions: kotlinOut 'android/src/main/kotlin/com/tours360/pano_capture/Messages.g.kt',
    //                kotlinOptions KotlinOptions(package: 'com.tours360.pano_capture')

`PoseMsg` with `frame = androidDevice`: `q*` = the game rotation vector as a unit quaternion (device → Android world: X east-ish, Y north-ish, Z up), `px/py/pz` null, `trackingQuality` `good` (or `limited` while the sensor reports low accuracy).

### Pigeon delta T3

    enum HeadingFrameMsg { trueNorthNwu, magneticEnu }    // iOS X north, Y west, Z up | Android X east, Y north, Z up
    class MapAnchorRequestMsg { int timeoutMs; bool wantLocation; }
    class MapAnchorMsg {
      double? qw; double? qx; double? qy; double? qz;      // device -> reference frame
      double? attitudeTimestampS;   // platform time of the north attitude
      HeadingFrameMsg? headingFrame; double? declinationDeg; double? headingAccuracyDeg;
      double? latitude; double? longitude; double? altitudeM; double? accuracyM;
    }
    @async MapAnchorMsg readMapAnchor(MapAnchorRequestMsg request);   // HostApi

### Android pose rule (T2)

`logQuatFromAndroid(q, θ) = Qx(−90°) · q · Qz(−θ)`, where `Qx(a)` = `Quat.axisAngle([1,0,0], a)` and `Qz(a)` = `Quat.axisAngle([0,0,1], a)`, θ = `SENSOR_ORIENTATION` (90 or 270).
- `Qz(−θ)`: camera axes in device axes (θ = 90: camera +x = device −y, camera +y = device +x, camera +z = device +z).
- `Qx(−90°)`: Android world (X, Y, Z) → log world (X, Z, −Y).
- Test: phone upright, back camera facing Android +Y: `q` has columns device x → X, y → Z, z → −Y. Result: camera forward (log −z of camera) = log (0, 0, −1); camera +y = log (1, 0, 0) for θ = 90 and (−1, 0, 0) for θ = 270.

### Bearing rule (T3)

`v = rotateVec(q, [0, 0, −1])` (device −z = back camera look direction, in the reference frame). Horizontal norm `h = hypot(v0, v1)`; return null when `|v2| > sin(60°)` or `h < 1e-6`.
- `magneticEnu`: `bearing = wrap360(atan2(v0, v1)° + declinationDeg)`.
- `trueNorthNwu`: `bearing = wrap360(atan2(−v1, v0)° + (declinationDeg ?? 0))`.
- Tests: upright facing north → 0; facing east → 90 (both frames); declination 2° → 2; pitch 70° → null.

### Session files (T3)

    map_anchor.json  {"schema":"tours360.map-anchor/1","latitude":..|null,"longitude":..|null,
                      "altitude_m":..|null,"accuracy_m":..|null,"heading_deg":..|null,
                      "heading_accuracy_deg":..|null,"heading_frame":"true_north_nwu"|"magnetic_enu"|null,
                      "read_at":"<ISO 8601 UTC>"}
    cloud_meta.json  {"schema":"tours360.capture-cloud/1","app_mode":"precise"|"quick",
                      "log_mode":"arkit_main"|"motion_ultrawide","lens":"wide"|"ultra_wide",
                      "pose_source":"arkit"|"coremotion"|"game_rotation_vector",
                      "yaw_origin_raw_deg":<double>,"target_count":<int>}

`target_count` is the length of the saved capture plan. Each target needs exactly one frame. For an older standalone asset only, use its separately recorded plan size if the field is absent. If neither count is available, recapture the room.

`heading_deg` is the bearing of app yaw 0 (D13). A reader rejects another `schema`.

### API calls (`core/api/backend_api_v2.dart`, T5)

    Future<CaptureSessionDto> createCaptureSession(CaptureSessionCreateBody body, String idempotencyKey);
    Future<CaptureSessionDetailDto> getCaptureSession(String id);          // includes frames
    Future<CaptureFrameDto> addCaptureFrame(String sessionId, CaptureFrameBody body);
    Future<CaptureSessionDto> completeCaptureSession(String id, {List<CaptureReplace> replace});
    Future<UploadTicketDto> createUploadTicket(String tourId, {required String kind, required String filename, required String contentType, required int sizeBytes});
    Future<UploadTicketDto> refreshUpload(String tourId, UploadRefreshBody body);
    Future<UploadResultDto> completeUpload(String tourId, {required String key, String? multipartUploadId, List<UploadPartEtag> parts});
    Future<void> abortUpload(String tourId, {required String key, String? multipartUploadId});
    Future<List<FromUploadsItemDto>> scenesFromUploads(String tourId, List<FromUploadItemBody> items);
    Future<AiJobSnapshotDto> assembleTour(String tourId, AssembleBody body, String idempotencyKey);
    // existing: getAiJob, getTour, publishTour

### Wire contract used by mobile (summary; OpenAPI wins)

- `POST /capture-sessions` `{title, device_info?, tour_id?, capture_meta {capture_mode, lens, pose_source}, location? {latitude, longitude, altitude_m?, accuracy_m?, heading_deg?, heading_accuracy_deg?}}` → `{id, tour_id, created_tour, status, capture_meta, processing}`.
- `POST /tours/{tour_id}/uploads` `{kind: capture_frame|pano_original, filename, content_type, size_bytes}` → ticket `{key, multipart, method, url?, headers, multipart_upload_id?, part_size?, parts[{part_number,url}], expires_at}`; capture_frame jpeg ≤ 50 MiB; pano_original ≤ 200 MiB (jpeg, png, webp, heic, heif); a `.insp`/`.insv` name → 422 `INSTA360_EXPORT_REQUIRED`. `POST .../uploads/complete {key, multipart_upload_id?, parts[{part_number, etag}]}`; `POST .../uploads/abort {key, multipart_upload_id?}`.
- `POST /capture-sessions/{id}/frames` `{room_id, room_label?, waypoint_id, waypoint_index, frame_index, r2_key, metadata}`; 404 `UPLOAD_NOT_FOUND`, 409 `UPLOAD_NOT_IN_STORAGE`; unknown metadata key → 422.
- Frame `metadata` (strict): `{timestamp_s, pose {orientation_quat {w,x,y,z} (app yaw, unit), position_m {x,y,z}|null, tracking_quality, tracking_backend arkit|coremotion|game_rotation_vector}, camera {intrinsics {fx,fy,cx,cy}, resolution [w,h], distortion null}, exposure {duration_s, iso, locked}?, white_balance {gains_rgb [3], locked}?, target?, compass_heading_deg?}`. Never `capture_mode`. `target` shape from the OpenAPI document (log target: index, yaw_deg, pitch_deg).
- `POST /capture-sessions/{id}/complete {replace:[{room_id, waypoint_id, scene_id}]}` → session with `processing {items[{room_id, waypoint_id, scene_id, job_id, frame_count, replaced, status, next_job_id}], skipped, started_at}`; errors 400, 400 `CAPTURE_NOT_STITCHABLE {details.skipped}`, 503 `R2_NOT_CONFIGURED`, 402 `QUOTA_EXCEEDED`; idempotent.
- `GET /ai/jobs/{id}`: `pano_stitch_v3` result `{scene_id, passed, quality, next_job_id, next_job_type}`; failed with `STITCH_QUALITY_FAILED: …`; then `pano_derive` or `pano_preprocess` result `{scene_id, kind, …}`.
- `POST /tours/{id}/scenes/from-uploads {items:[{original_key, title?, preprocess?}] 1..50}` → 202 `{items:[{index, original_key, scene|null, job|null, error{code,message}|null}]}`.
- `POST /ai/tours/{id}/assemble {}` (defaults) → 202 job `generate_tour`; 409 `SCENES_PROCESSING {details.scene_ids}`; 409 `SCENE_NOT_READY`; 402.

### Frame metadata mapping (T6, from `session.json` frame `f`)

`timestamp_s = f.timestampS`; `pose.orientation_quat = rotateYaw(f.pose.orientation, −yaw_origin_raw_deg)`; `pose.position_m = f.pose.position` rotated by `yawRotation(−yaw_origin_raw_deg)` or null; `tracking_quality = f.pose.trackingQuality.wire`; `tracking_backend = f.pose.trackingBackend.wire`; `camera.intrinsics = f.intrinsics`; `camera.resolution = [f.width, f.height]`; `camera.distortion = null`; `exposure = {duration_s, iso, locked}` when present; `white_balance = {gains_rgb, locked}` when present; `target = {index, yaw_deg, pitch_deg}` when present; `compass_heading_deg` = `map_anchor.heading_deg` on the frame with target index 0 only. The upload file is `<sessionDir>/<f.file>`.

### Job record fields

All jobs persist the owner and operation keys. Asset and room jobs gain: `csSessionId`, `csAttempt` (int), `csFrames` (list of `{index, key, registered}`), `csItems` (list of `{jobId, nextJobId, status}`), `csErrorCode`, `csStartedAt`, `csReuseKeys` (bool). Intake job (`kind: intake`, `id: intake-<assetId>`): `tourId`, `items` (list of `{index, path, fileName, contentType, sizeBytes, key, uploadId, partSize, etags: {partNumber: etag}, ticketExpiresAt, uploaded, sceneId, jobId, status, errorCode}`), `derivePosted` (bool), `assembleJobId`, `assembleErrorCode`. Steps: asset/room `csCreate, csFrames, csComplete, csFollow, csDone`; intake `createTour, inUpload, inDerive, inFollow, inAssemble, inAssembleFollow, publish, done`.

### Docs to update (T9; mobile only)

`docs/references/backend-api.md` (new endpoints, enum source), `docs/references/native-plugins.md` (Android plugin, `readMapAnchor`), `docs/generated/feature-map.md` (feature `intake`, new files), `ARCHITECTURE.md` (`mobile/ARCHITECTURE.md`, inside the scope; feature table row `intake`), `docs/product-specs/` (capture spec: Android, cloud refinement, map anchor; new spec page for 360 photo upload, linked from `index.md`), `docs/RELIABILITY.md` (cloud steps and intake steps, guards, timeouts), `docs/SECURITY.md` (location data: when read and where sent; R2 presigned URLs on a bare client), `docs/QUALITY_SCORE.md`, `docs/exec-plans/tech-debt-tracker.md` (TD-028 Android, TD-030 update, new rows: main-lens Android mode (D1), distortion not sent (D5), room cloud state not shown (D20)).

### Dependencies

New packages: `file_picker` (D22; MIT) or none (fallback `image_picker` 1.2.4). Android: CameraX 1.6.2 (`camera-core`, `camera-camera2`, `camera-lifecycle`, optional `camera-view`), `androidx.exifinterface`, `androidx.core`, `junit` 4.13.2 (test). iOS: `CoreMotion`, `CoreLocation` (system). No change to bundle IDs, `applicationId`, Google client IDs or signing.
