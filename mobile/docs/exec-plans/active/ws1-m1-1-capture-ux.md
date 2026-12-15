# Tours v2 WS1 M1.1–M1.2 — guided iOS capture, on-device preview, E4 clean-up

This ExecPlan is a living document. Maintain Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective per docs/PLANS.md.

Design: `../../../../docs/design/2026-12-15-tours-v2-design.md` (WS1 M1.1, M1.2; step E4).
Previous milestone: `ws1-m1-0-capture-spike.md` (plugin, capture log v1, Capture lab). Its M5 device gate did not run, so the default capture mode is **not decided**.
Store items and the "Create 360 tour" deep link: `ws7-store-readiness.md`.
Contract: `../../../../docs/capture-log-v1.md` (do not change it; it has golden byte parity with the backend).

## Purpose / Big Picture

After this change an iPhone user taps "New capture" and gets a guided capture on top of the `pano_capture` plugin:

- A live camera preview (a native platform view fed by the plugin's own session), target dots that stay fixed on the room, a coverage sphere that fills as photos are taken, and in Precise mode a pivot ring that warns when the phone moves away from the capture point.
- The user picks the mode: **Precise** (mode A: ARKit + main lens, iOS 16+) or **Quick** (mode B: ultra-wide lens + gyro). Each option has a one-line explanation. The first run asks. Later runs use the last choice. No mode is the default.
- The app locks exposure and white balance before the first shot, and tries 50 Hz antibanding at the lock. Each photo is taken automatically when the aim error is at most 3° and the phone turns slower than 0.1 rad/s. The floor (nadir) photo comes last, after a "step back" prompt.
- After the last photo the phone stitches a 4096×2048 preview, shows a coverage map, and asks the user to re-shoot weak photos while they still stand in the room.
- The panorama then goes through the existing upload path (presign → scene → publish).
- Capture text is in English and Hindi. Settings has a language choice.
- Android, and iPhones where neither mode runs, keep the current capture screen (`CaptureScreen`).

E4: the dead '3d' viewer mode and the dead "Generate 3D world" action are removed. Legacy `view3d` links still open the panorama viewer. The finished phase-5 plan moves to `completed/`.

How to see it: `cd app && flutter test` runs the domain, controller and widget tests with a fake plugin and pose replay fixtures. `flutter build ios --simulator --debug` compiles the Swift. Device behaviour is NOT-RUN (see "NOT-RUN checks").

Out of scope: the default-mode decision (M5 gate), M1.3 cloud stitch v3, M1.4 capture-session upload, the Android plugin (M1.5), a Metal stitch (only when the time rule in S1 trips), store IDs (WS7 step 1).

## Progress

- [x] (2026-12-16) Plan written: this file and `ws7-store-readiness.md`.
- [ ] E4 Remove the '3d' viewer mode and the "Generate 3D world" action; move the phase-5 plan; fix mobile docs.
- [ ] L0 l10n base: `flutter_localizations` + gen-l10n (ARB en, hi), language setting, existing capture screen strings, `CaptureReviewSheet` extracted.
- [ ] P1 `pano_capture` M1.1 native: Pigeon delta, preview platform view, lock result with 50 Hz antibanding, preview JPEGs, facade, shared test fake.
- [ ] D1 Capture domain (pure Dart): intrinsics, profile from K, guided plan, pose maths, projector, aim tracker, pivot monitor, auto-shutter, coverage grid, mode store, capture-log decode, pose replay fixtures.
- [ ] S1 M1.2 preview stitch: per-frame K + quaternion blend at 4096×2048 in an isolate, overlap residual check, weak targets, timing recorded.
- [ ] C1 Guided capture controller: session, auto-shutter loop, lock, quality gate, `session.json` per frame, preview stitch and re-shoot, save to asset or room, upload.
- [ ] C2 Guided session recovery: resume with re-anchor, app lifecycle, retry stitch, delete and sweep of session folders.
- [ ] U1 Guided capture UI: `/capture` entry, mode choice, preview + dots + sphere + pivot ring, prompts, results and re-shoot, review sheet; en + hi.
- [ ] Z Docs and full lane gates (shared with `ws7-store-readiness.md`).

## Surprises & Discoveries

- Observation: `asset_detail_screen.dart:121` pushes `/asset/:id/generate3d`. The router has no such route, so the "Generate 3D world" action opens the go_router error page.
- Observation: `AssetType.model3d`, `AssetStatus.processing3d` and `ScanAsset.model3dUrl` are still in `core/models/models.dart`, although `tech-debt-tracker.md` TD-018 says the enum was deleted. Stored records can hold these values, and the strict model fails closed on an unknown status.
- Observation: `FrameQualityGate.evaluate` decodes the whole JPEG synchronously with the `image` package. A 12 MP frame must not go through it on the UI isolate.
- Observation: the legacy cloud stitch (`POST /scenes/{id}/stitch`) sends frame URLs only, with no poses. Guided frames are sensor-native landscape, so that job could replace a good scene with a wrong one.
- Observation: `StitcherService.workingLongSide = 640` gives about 451 px/rad for the main lens. A 4096 px wide equirect needs 4096 / 2π ≈ 652 px/rad. The ultra-wide (f ≈ 1575 px at 4032 px) needs a long side of about 1670 px.
- Observation: the iOS SDK has no antibanding frequency setting. The iOS 27 SDK adds `AVCaptureDeviceExposureSignalFlicker`, an auto-exposure input that can move the aperture; it is not a 50/60 Hz choice.
- Observation: `capture_screen.dart` has 580 lines and `capture_controller.dart` 570. The hard limit is 600 (`scripts/check_architecture.dart`).
- Observation: Flutter 3.47.4 gen-l10n has no synthetic package. Output goes to the ARB folder under `lib/`, where `check_architecture.dart` counts its lines.
- Observation: no current widget test pumps `CaptureScreen` or `SettingsScreen`.
- Observation: the backend capture-log reader (`360ghar-backend/app/services/capture_stitch/log_format.py`) accepts any `index >= 0` with a `file` per frame. Index gaps after a re-shoot are valid.

## Decision Log

- Decision: the capture mode is a user choice. `CaptureMode { precise, quick }` has no default value anywhere in code. The first run shows the picker with both options, no preselection and no "recommended" label. A mode that cannot run on the device is disabled and shows the reason from `CapabilityMsg.reason`; the user still taps the mode that can run. Later runs use the stored last choice when it can run on this device, with a "Change" control before the first shot. If the stored mode cannot run now, the picker shows again. If no mode can run (Android, simulator, iOS 15 without an ultra-wide camera), `/capture` opens the legacy `CaptureScreen`. Only a user tap writes the stored choice. The Capture lab rule "start on `arkitMain`, else pick the first runnable mode" is not copied.
  Rationale: the M5 gate did not run (brief). Date/Author: 2026-12-16 / Claude
- Decision: one entry route, `/capture?assetId=&propertyId=`, opens `CaptureEntryScreen`. It checks the platform and the plugin capability and dispatches to `GuidedCaptureScreen` or the legacy `CaptureScreen`. `Env.guidedCapture` (`GUIDED_CAPTURE`, default `true`) is a kill switch: when false, the entry always opens the legacy screen.
  Rationale: `pano_capture` is iOS only; device behaviour is NOT-RUN, so a build without the new flow must stay possible. Date/Author: 2026-12-16 / Claude
- Decision: new code goes into new files. `capture_controller.dart` and `capture_screen.dart` only get the small edits that L0 and W1 need; L0 moves the review sheet out of `capture_screen.dart`.
  Rationale: 600-line hard limit. Date/Author: 2026-12-16 / Claude
- Decision: aim error is the angle between the camera forward vector and the target direction (not the yaw/pitch deltas of `isAligned`, which fail at the nadir). Angular rate comes from successive pose quaternions in Dart: `ω = 2·acos(|q_i·q_{i−1}|)/Δt`, mean over the last 0.2 s, at least 3 samples. The auto-shutter fires when aim ≤ 3°, rate < 0.1 rad/s, pivot not `block`, tracking not `unavailable`, no shot in flight, and no step-back prompt open, on 2 consecutive pose updates. It fires once per target and re-arms after the shot.
  Rationale: pose replay can test both values; no native gyro channel is needed. Date/Author: 2026-12-16 / Claude
- Decision: pivot check (Precise only). Samples: ARKit camera positions with tracking `good`. Window: the last 1.5 s; the window needs at least 10 samples, else the state is `unknown` (no block). Reference point P0: the mean position of the window at the moment the first frame is accepted. Statistic: `offset = |mean(window) − P0|` in metres. States: `ok` ≤ 0.02, `warn` (0.02, 0.04], `block` > 0.04. For the nadir target only the horizontal part (x, z) counts. `block` stops the auto and manual shutter, and the UI shows the direction back to P0. Quick mode has no position, so it has no pivot ring.
  Rationale: the design gives thresholds but no reference or statistic; this is the simplest rule that suppresses ARKit jitter. Date/Author: 2026-12-16 / Claude
- Decision: 50 Hz antibanding. iOS has no public frequency setting. At lock time, when `LockConfigMsg.antibanding50Hz` is true and the device supports `.custom` exposure, the plugin snaps the current exposure duration to `max(10 ms, round(d / 10 ms) · 10 ms)` and sets `ISO' = ISO · d / d'`, with `setExposureModeCustom(duration:iso:)`. It does not apply the snap when `d'` is outside the active format's duration range or `ISO'` is outside its ISO range, and then locks the current values and sets `note`. On iOS 27+ the note also says whether `supportedExposureSignals` contains `.flicker`. `LockResultMsg` reports the result. The live result is NOT-RUN.
  Rationale: a whole multiple of 10 ms integrates the 100 Hz flicker of 50 Hz mains evenly. Date/Author: 2026-12-16 / Claude
- Decision: the plugin writes a preview JPEG next to each frame (`<outputDir>/preview/%04d.jpg`, quality 0.85, long side set by Dart through `captureFrame(index, previewLongSide)`). Dart sets the long side with `previewLongSideFor(k)` = `ceil(4096 / 2π · longSide / f_long)`, clamped to 960…2048. The quality gate, the coverage map and the preview stitch read only previews. Dart never decodes a 12 MP frame.
  Rationale: a pure-Dart 12 MP decode is the largest cost and blocks memory; the native scaler is cheap. Date/Author: 2026-12-16 / Claude
- Decision: dots use the K that `startSession` returns, rotated to portrait and scaled for an aspect-fill preview. Back camera, portrait UI: screen right = camera +y, screen down = camera +x (from `_cameraInDevice` in `pose_conversion.dart`). Both native previews use aspect fill.
  Rationale: one projection rule for both modes; the platform view crops the sides. Date/Author: 2026-12-16 / Claude
- Decision: preview view lifetime. The plugin keeps one weak `PreviewHostView` (the last one created). When the view is created and a source runs, the plugin attaches the source's preview. When a source starts and a host exists, it attaches. `stopSession` and view disposal detach. Mode A attaches an `ARSCNView` whose `session` is the source's `ARSession`. Mode B attaches an `AVCaptureVideoPreviewLayer` on the source's `AVCaptureSession` (aspect fill, portrait rotation on the layer's connection only).
  Rationale: Flutter can build the view before or after `startSession`. Date/Author: 2026-12-16 / Claude
- Decision: `session.json` (capture log v1) is written after each accepted frame. The progress record (`GuidedSessionRecord`) lives in `CaptureSessionStore` under id `active_guided`, separate from the legacy `active` record. Frame `index` is the file sequence number; a re-shoot writes a new index and deletes the replaced files, so indices can have gaps. Frames are listed in capture order. Mode maps `precise → arkit_main`, `quick → motion_ultrawide`.
  Rationale: recovery needs quaternion, K, exposure and mode per frame; the backend reader accepts gaps. Date/Author: 2026-12-16 / Claude
- Decision: resume after a process kill or app backgrounding. A new ARKit or CoreMotion session has a new yaw origin and (ARKit) a new position origin. Resume therefore re-anchors: the UI shows the preview of the lowest captured target and asks the user to point at the same spot; on "Continue" (rate < 0.1 rad/s) the controller sets the new yaw origin `o2 = rawYaw(now) − appYaw(stored frame)`. New poses are stored in the first segment's world: `q = rotateYaw(q_raw, o1 − o2)`, `p = rotateYawVec(p_raw − a2, o1 − o2) + a1` (`a1` = stored pivot anchor, `a2` = window mean at "Continue"). Exposure is locked again before the next shot. New timestamps continue after the last stored one. A residual of a few degrees is expected; the S1 residual check and the M1.3 bundle adjustment (3° gate) absorb it.
  Rationale: the log has one world frame; the design asks to reuse session recovery. Date/Author: 2026-12-16 / Claude
- Decision: guided assets carry `ScanAsset.captureLogDir` (absolute session folder). Such assets never enter `pendingCloudStitch`; the upload `publish` step never requests the legacy cloud stitch for them; `retryStitch` re-runs the preview stitch from `session.json`; asset delete removes the folder; the orphan sweep keeps it. Frames stay on the phone (about 100 MB per Precise capture) until the asset is deleted; M1.4 uploads them.
  Rationale: the legacy cloud stitch has no pose input (Surprises). Date/Author: 2026-12-16 / Claude
- Decision: the preview stitch is a new per-frame-intrinsics path next to the legacy one: `basisFromLogQuat` (geometry), `accumulateFrameK` (blending, longitude and latitude culling), `runPreviewStitch` (isolate), `checkOverlaps` (residual). `accumulateFrame`, `frameLatitudeBand` and `collectBlendStats` keep their signatures, and the legacy tests stay green. Log world (y up, camera looks −z) maps to the stitcher world (z up, x east, y north) with `(x, y, z) → (x, −z, y)`.
  Rationale: the two conventions differ; an additive API keeps the legacy ladder safe. Date/Author: 2026-12-16 / Claude
- Decision: the Metal rule. S1 measures the preview stitch in the test VM (JIT) with generated frames of the real preview sizes. If the VM time for the Precise plan is above 30 s, S1 makes the blend cheaper in Dart first (culling, working size) and records a tech-debt row for a Metal path; it does not build Metal in this phase. The on-device time is NOT-RUN.
  Rationale: the design says "Metal only if > 30 s"; only a device can show the real number. Date/Author: 2026-12-16 / Claude
- Decision: l10n output lives in `app/lib/l10n/` (ARB and generated Dart). Generated files are committed and are never formatted by hand. `check_architecture.dart` skips `app/lib/l10n/app_localizations*.dart` in the size rule only. Key names start with the feature (`capture…`, `guided…`, `mode…`, `settings…`, `account…`, `permission…`). Every new user-facing string goes into both ARB files. Hindi text is agent-drafted; a native-speaker review is NOT-RUN.
  Rationale: Surprises (gen-l10n output path, line limit). Date/Author: 2026-12-16 / Claude
- Decision: the language setting (`AppLanguage { system, english, hindi }`, SharedPreferences key `app_language`) follows the `processing_preference.dart` pattern (persist, then set state).
  Rationale: same pattern as the existing setting. Date/Author: 2026-12-16 / Claude
- Decision (E4): keep `AssetType.model3d`, `AssetStatus.processing3d` and `model3dUrl` in the model. Remove only the UI paths: `ViewerScreen.mode` and the "Generate 3D world" action. `parseDeepLink` keeps `view3d → pano viewer`.
  Rationale: stored records use these values (Surprises). Date/Author: 2026-12-16 / Claude

## Outcomes & Retrospective

(Fill at each milestone and at the end.)

## Context and Orientation

All paths are relative to `360-tours/mobile/` unless stated. Commands run from `app/` unless stated.

- Capture feature `app/lib/features/capture/`:
  - Legacy flow (stays for Android and as fallback): `presentation/capture_screen.dart` (580 lines), `capture_controller.dart` (570), `capture_state.dart`, `capture_camera.dart`, `capture_session_persistence.dart`, `capture_recovery.dart` (`retryStitch`, `sweepOrphanedCaptures`), `widgets/target_overlay.dart`, `widgets/property_picker.dart` (`PropertyPicker`, `myPropertiesProvider`).
  - Domain: `capture_targets.dart` (`CameraProfile`, `CaptureTargetPlanner.createPlan`, `kHFovDeg = 55`, `kVFovDeg = 69`), `frame_quality.dart` (`FrameQualityGate.evaluate(path)`, `.assess(q, consecutiveRejects:)`, `kMaxAutoRejects = 3`), `capture_session.dart`, `capture_log.dart` (`CaptureLog`, `encodeCaptureLog`; no decoder yet), `pose_conversion.dart` (`Quat`, `logPoseFromArkit`, `logPoseFromCoreMotion`, `yawPitchFromLogPose`), `stitch_pipeline.dart`.
  - Stitching `domain/stitching/`: `panorama_geometry.dart` (`Vec3`, `CameraBasis`, `cameraBasis(yaw,pitch,roll)`, `equirectToWorld`, `worldToEquirect`; world x east, y north, z up), `panorama_blending.dart` (`BlendFrame`, `BlendAccumulator`, `frameWeight`, `computeFrameGains`, `meanLumaOfRgb`, `sampleBilinear`, `frameLatitudeBand(basis, profile)`, `accumulateFrame`, `finalizeBlend`), `panorama_quality.dart` (`exposureScoreFromGains`, `sharpnessScoreOfImage`), `stitcher_service.dart` (legacy ladder, 2048×1024).
  - Data: `capture_session_store.dart` (`CaptureSessionStore`, collection `capture_sessions`, id `active`), `capture_log_writer.dart` (`writeSessionJson`, `zipSession`), `pano_frame_mapping.dart` (`logQuatOf`, `labCameraProfile`, `frameFromMsg`, `deviceFromMsg`).
  - Capture lab (dev tool, keep working): `presentation/capture_lab_controller.dart` (defines `panoCaptureProvider`), `capture_lab_state.dart`, `capture_lab_screen.dart`, `test/capture_lab_test.dart`.
- Plugin `app/packages/pano_capture/`: `pigeons/messages.dart`, generated `lib/src/messages.g.dart` and `ios/Classes/Messages.g.swift`, facade `lib/pano_capture.dart` (`PanoCapture`, `PanoCaptureException`), Swift `PanoCapturePlugin.swift`, `CaptureSource.swift`, `ArkitCaptureSource.swift` (`@available(iOS 16, *)`), `MotionUltraWideCaptureSource.swift`, `DeviceSettings.swift` (`lockCurrentSettings`, `restoreAutoSettings`), `FrameWriter.swift`, podspec (`platform :ios, '15.0'`), `test/pano_capture_test.dart`.
- Models `app/lib/core/models/models.dart` (574 lines): `ScanAsset` (`framePaths`, `frameOrientations`, `captureHFovDeg`, `captureVFovDeg`, `frameTargetIndices`, `frameLowQuality`, capture metrics, `propertyId`), `Room`, `FrameOrientation`, `AssetStatus`.
- Upload: `core/upload/upload_queue.dart`, `upload_pipelines.dart` (steps `presign → upload → confirm → createTour → createScene → publish → [uploadFrames → requestStitch → awaitStitch]`; cloud stitch runs only when the asset status is `pendingCloudStitch` and frames exist).
- App shell: `app/lib/main.dart` (`ToursApp`, `MaterialApp.router`, deep links), `core/router.dart` (`/capture` reads `assetId`), `core/env.dart`, `features/settings/presentation/settings_screen.dart`, `features/settings/domain/processing_preference.dart`, `features/viewer/presentation/viewer_screen.dart`, `features/assets/presentation/asset_detail_screen.dart`, `features/assets/data/local_asset_repository.dart`.
- Harness: `scripts/check_architecture.dart` (cross-feature screen imports, domain imports, warn > 400 lines, fail > 600), `scripts/check_docs_harness.sh`.
- Terms. **Log convention**: camera-to-world rotation, ARKit camera axes (x right, y up, looks along −z) in the sensor-native grid, world y up. **App yaw**: yaw relative to the session's yaw origin (first pose with |pitch| < 60°). **Sensor-native grid**: the landscape pixel grid the sensor delivers; frames keep it (EXIF orientation 1). **Preview JPEG**: native downscale of a frame, sized from K. **Weak target**: a target whose photo the residual check flags.

## Plan of Work

### E4 — dead 3D paths and the phase-5 plan

`features/viewer/presentation/viewer_screen.dart`: remove the `mode` parameter and the `/view3d` branch; the URL is always `${Env.viewerBase}/embed/$tourId?minimal=1&branding=0`. `test/viewer_screen_test.dart`: remove the `mode` argument and the "3d mode loads the /view3d route" test. `features/assets/presentation/asset_detail_screen.dart`: remove the `_Action` "Generate 3D world / View 3D world" (dead route `/asset/:id/generate3d`); add a test in `test/asset_detail_screen_test.dart` that no "3D world" action shows. Keep `core/deep_links.dart` behaviour (`view3d → pano viewer`) and its tests. Do not touch `models.dart`.
`git mv docs/exec-plans/active/phase-5-ai-spatial-navigation.md docs/exec-plans/completed/`; grep `mobile/` for `phase-5-ai-spatial-navigation` and fix any link (none found on 2026-12-16); link the plan from `docs/product-specs/ai-spatial-navigation.md`.
Docs: `ARCHITECTURE.md:96` (the web app serves `/embed` and `/view`; `/view3d` is a legacy route that opens the 360 viewer), `app/README.md:16`, `docs/product-specs/share-and-viewer.md` (lines 12, 15), `docs/QUALITY_SCORE.md` known gap 8 (resolved: legacy `/view3d` links open the panorama viewer), `docs/exec-plans/tech-debt-tracker.md` TD-018 note (the enum value stays for stored records), `docs/generated/feature-map.md` (viewer row). Root `360-tours/README.md:5` (Splat Lab) is outside the lane: return it as a docs note.

### L0 — l10n base and language setting

`app/pubspec.yaml`: add `flutter_localizations: {sdk: flutter}` and `intl` (the version `flutter_localizations` pins; `flutter pub get` must resolve), and `flutter: generate: true`. New `app/l10n.yaml`: `arb-dir: lib/l10n`, `template-arb-file: app_en.arb`, `output-localization-file: app_localizations.dart`, `output-class: AppLocalizations`, `nullable-getter: false`. New `app/lib/l10n/app_en.arb`, `app_hi.arb`; generated `app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_hi.dart` (committed).
New `features/settings/domain/locale_preference.dart`: `enum AppLanguage { system, english, hindi }` with `Locale? get locale` (`null`, `Locale('en')`, `Locale('hi')`) and `String get wire` (`system|en|hi`); `localePreferenceProvider` (`AsyncNotifierProvider<LocalePreferenceNotifier, AppLanguage>`, key `app_language`, `set(AppLanguage)` persists then sets state). `main.dart` `ToursApp`: `localizationsDelegates: AppLocalizations.localizationsDelegates`, `supportedLocales: AppLocalizations.supportedLocales`, `locale: ref.watch(localePreferenceProvider).value?.locale`. `settings_screen.dart`: a "Language" section (System default / English / हिन्दी) and localized section titles.
Move `_ReviewSheet` and `_WarningChip` out of `capture_screen.dart` into `presentation/widgets/capture_review_sheet.dart` as `CaptureReviewSheet` (interface in "Interfaces"). Localize the strings of `capture_screen.dart`, `widgets/target_overlay.dart`, `widgets/property_picker.dart` and `capture_review_sheet.dart`. `capture_screen.dart` must end below 600 lines (target ≤ 420).
Property preselect (used by the deep link in `ws7-store-readiness.md`): `CaptureScreen({String? assetId, int? propertyId})` passes `propertyId` to `CaptureReviewSheet(initialPropertyId:)` for new tours; the router's `/capture` reads `propertyId` with `int.tryParse`. Rule: the sheet starts with `_propertyId = initialPropertyId`; while `myPropertiesProvider` loads, Save is disabled; when the list loads and contains the id, it stays selected; when the list lacks it, or loading fails, `_propertyId` becomes null and the sheet shows `captureReviewPropertyNotInList` ("This property is not in your list. The tour stays unlinked."). `PropertyPicker` gives the dropdown `initialValue: value` only when the list contains `value`, else null (no dropdown assertion).
`scripts/check_architecture.dart`: skip the size rule for `app/lib/l10n/app_localizations*.dart`; keep the import rules.
Test helper `app/test/support/l10n_app.dart`: `Widget localizedApp({required Widget home, Locale? locale, List overrides = const []})` (ProviderScope + MaterialApp with the delegates).

### P1 — `pano_capture` M1.1 native

Pigeon (`pigeons/messages.dart`, then `dart run pigeon --input pigeons/messages.dart`; commit both generated files): add `LockConfigMsg`, `LockResultMsg`; add `previewPath`, `previewWidth`, `previewHeight` to `FrameMsg`; change `lockExposureAndWhiteBalance(LockConfigMsg config) → LockResultMsg` and `captureFrame(int index, int previewLongSide)` (0 = no preview). Exact shapes in "Interfaces".
Swift:
- `PreviewViewFactory.swift`: `FlutterPlatformViewFactory` registered in `PanoCapturePlugin.register` with id `pano_capture/preview`; `PreviewHostView` (UIView container, black) inside a `FlutterPlatformView`. The plugin holds `weak var previewHost`. Lifetime rule: Decision Log.
- `CaptureSource` protocol: add `func attachPreview(to host: UIView)` and `func detachPreview()` (main thread).
- `ArkitCaptureSource`: attach an `ARSCNView` (`session = self.session`, empty `SCNScene`, `automaticallyUpdatesLighting = false`, flexible size). Do not change the session delegate or its queue.
- `MotionUltraWideCaptureSource`: attach a view whose layer is `AVCaptureVideoPreviewLayer(session:)`, `.resizeAspectFill`; portrait on the layer connection (`videoRotationAngle = 90` on iOS 17+, else `videoOrientation = .portrait`). The photo connection stays sensor-native.
- `DeviceSettings.swift`: `lockCurrentSettings(antibanding50Hz: Bool) throws -> LockResultMsg` with the snap rule in the Decision Log; WB and focus lock as now. Both sources return its result.
- `FrameWriter.swift`: `writePreview(_ image: CIImage, index: Int, longSide: Int) throws -> (URL, Int, Int)` to `preview/%04d.jpg` (Lanczos scale, JPEG 0.85, no orientation tag). Both sources call it when `previewLongSide > 0` and fill the new `FrameMsg` fields.
Dart facade `lib/pano_capture.dart`: export `LockConfigMsg`, `LockResultMsg`; `Future<LockResultMsg> lock({bool antibanding50Hz = true})`; `Future<FrameMsg> capture(int index, {int previewLongSide = 0})`; `const kPanoCapturePreviewViewType = 'pano_capture/preview'`; widget `PanoCapturePreview` (`UiKitView` on iOS, a black `ColoredBox` elsewhere).
App: the Capture lab calls the new `lock()` and `capture(index)`; update `test/capture_lab_test.dart`. New shared fake `app/test/support/fake_pano_capture.dart` (see "Interfaces"). Move `panoCaptureProvider` to `features/capture/data/pano_capture_provider.dart` and add `captureCapabilityProvider` there; the lab imports it.
Docs: `docs/references/native-plugins.md` pano_capture section (preview view, lock result, the antibanding finding, previews).

### D1 — capture domain (pure Dart)

New domain files under `features/capture/domain/` and one data file, as listed in "Interfaces": `camera_intrinsics.dart`, `capture_mode.dart`, `guided_plan.dart`, `pose_math.dart`, `aim_tracker.dart`, `pivot_monitor.dart`, `auto_shutter.dart`, `screen_projection.dart`, `coverage_grid.dart`, `guided_session.dart`; `data/capture_mode_store.dart`. Add `CameraProfile.fromIntrinsics` to `capture_targets.dart` and make `labCameraProfile` call it; add `intrinsicsFromMsg(IntrinsicsMsg)` to `pano_frame_mapping.dart`. Add `CaptureLog.fromJson` (and the nested `fromJson`s) and `decodeCaptureLog(String)` to `capture_log.dart`.
Pose replay: `app/test/support/pose_replay.dart` (generator + reader) and one committed fixture `app/test/fixtures/capture_replay/precise_pan_v1.json` (≤ 50 KB; format in "Interfaces"): a Precise pan over the first 6 plan targets with 0.6 s holds, a 3 cm drift segment and a 5 cm drift segment.

### S1 — M1.2 preview stitch

- `panorama_geometry.dart`: `CameraBasis basisFromLogQuat(Quat q)`: right = W·R·(1,0,0), up = W·R·(0,1,0), forward = W·R·(0,0,−1), with `W(x, y, z) = (x, −z, y)`.
- New `panorama_blending_k.dart`: `BlendFrameK`, `CameraProfile conservativeProfileOf(CameraIntrinsics k)` (symmetric half-angles = the larger side of `cx`/`cy`), `accumulateFrameK(...)`: source pixel `px = cx + fx·u`, `py = cy − fy·v` (u, v = tangent coords on the basis), skip outside `[0, w−1] × [0, h−1]`; weight `frameWeight(sx, sy)·f` with `sx, sy` normalised to the image half-size; rows culled with `frameLatitudeBand(basis, conservativeProfileOf(k))`; columns culled to the frame's longitude window (all columns when the band reaches a pole).
- New `preview_stitcher.dart`: `runPreviewStitch` in `Isolate.run`: decode each preview once, gains with `computeFrameGains(meanLumaOfRgb(...))`, accumulate at 4096×2048 into one `BlendAccumulator`, `finalizeBlend`, JPEG q 90 to `<outDir>/panorama.jpg`, 640 px thumbnail `<outDir>/thumb.jpg`, then `checkOverlaps`. Yaw origin: rotate every pose by `rotateYaw(q, −yawOriginDeg)` so target 0 sits at longitude 0.
- New `overlap_residual.dart`: render each frame's luma and a validity mask (frame weight > 0.05) at `residualWidth × residualWidth/2`; for each pair with overlap ≥ `minOverlapPx`, scale frame j so its overlap mean equals frame i's, then mean |Δ| in 0…255. Per frame: overlap-weighted mean of its pairs. Weak reasons: `residual` (> threshold), `isolated` (no pair ≥ `minOverlapPx`), `coverage` (uncovered solid angle assigned to the nearest target ≥ `kHoleTargetFraction` = 0.002 of the sphere). Coverage fraction is cos-latitude weighted.
- Calibration (test, Dart synthetic fixture `app/test/support/synthetic_capture.dart`: a seeded procedural equirect plus a renderer that uses K and log quaternions): true poses → no weak target; one frame rotated 4° → that frame `residual`; one horizon frame removed → its target `coverage`. Set `kResidualThreshold` between the measured values and record the numbers in Artifacts.
- Convention anchors (must not use the renderer): hand-checked `basisFromLogQuat` cases (identity → forward (0,1,0); `Quat.axisAngle([0,1,0], −90)` → forward (1,0,0), longitude +90°; `Quat.axisAngle([1,0,0], 30)` → latitude +30°) and an asymmetric marker: a frame held in portrait whose marker is at the sensor top (camera +y, the screen's right side) lands at a longitude greater than the frame centre.
- Timing: `app/test/preview_stitch_perf_test.dart` behind `--dart-define=PERF=true`: Precise plan (profile from 4032×3024, fx 2843.5; previews at `previewLongSideFor`) and Quick plan (ultra-wide K, f ≈ 1575); generated frames; prints decode, blend, residual and total ms; also times one 4032×3024 JPEG decode in Dart to support the preview decision. Record VM numbers in Artifacts and apply the Metal rule.
- Optional local evaluation (read-only use of the backend): `cd 360ghar-backend && uv run python scripts/make_synthetic_capture.py <seed equirect> --out <scratchpad dir> --camera main --landscape --roll-deg 90`; a PERF-gated test reads `--dart-define=CAPTURE_FIXTURE_DIR=<dir>` through `decodeCaptureLog`, writes previews in setup, stitches and prints coverage, residuals and time. Seed panoramas are git-ignored; when none exists, mark it NOT-RUN.

### C1 — guided capture controller

New `presentation/guided_capture_controller.dart` (`NotifierProvider.autoDispose<GuidedCaptureController, GuidedCaptureState>`) and `guided_capture_state.dart`; split helpers into `presentation/guided_frames.dart` (frame book-keeping, `CaptureLog` build, `session.json` write) and `presentation/guided_save.dart` (asset or room save) so that each file stays ≤ 400 lines. New core providers in `core/providers.dart`: `documentsDirProvider` (`Provider<Directory>`) and `localStoreProvider` (`Provider<LocalStore>`); both throw `UnimplementedError` by default and `main.dart` overrides them with the `docs` folder and the `store` it already creates. New `features/capture/data/capture_providers.dart`: `capturesRootProvider` (`Provider<Directory>`, `<docs>/captures`) and `captureSessionStoreProvider` (`Provider<CaptureSessionStore>` over `localStoreProvider`). Injection points (providers): `panoCaptureProvider`, `captureCapabilityProvider`, `capturesRootProvider`, `frameQualityEvaluatorProvider` (default `Isolate.run(() => const FrameQualityGate().evaluate(previewPath))`), `previewStitchRunnerProvider` (default `runPreviewStitch`), `captureSessionStoreProvider`, `assetRepositoryProvider`, `uploadQueueProvider`.
Flow: `start(mode, {intoAssetId, propertyId})` → session folder `<docs>/captures/<epochMs>/` → `PanoCapture.start` (precise: `arkit` + `wide`; quick: `coremotion` + `ultraWide`) → `CameraIntrinsics` → `CameraProfile.fromIntrinsics` → `GuidedPlan.forProfile` → record saved → phase `aiming`. Each pose: `logQuatOf` → yaw origin (first pose with |pitch| < 60°) → app-yaw quaternion → `AimTracker`, `PivotMonitor` (precise), `AutoShutter`. Shot: lock first when not locked (`lock(antibanding50Hz: true)`, keep the `LockResultMsg`), `capture(seq, previewLongSide: previewLongSideFor(k))`, quality on the preview (hysteresis with `FrameQualityGate.assess`); reject → delete both files and stay on the target; accept → `frameFromMsg`, paint `CoverageGrid`, anchor the pivot on the first accepted frame, write `session.json`, save the record, go to the next open target. Before the nadir target set `stepBackPending`; `confirmStepBack()` clears it. `skipTarget()`, `takePhotoNow()` (manual; blocked by pivot `block`, busy, or step-back). `finish()` (all targets done, or ≥ 4 frames) → phase `checking` → stitch runner → phase `results` with the `ResidualReport`. `reshootWeak()` queues weak targets; a re-shot target replaces its frame (delete old files) and the stitch runs again. `acceptResults()` → phase `naming`. `save(name, ownerId, {propertyId})`: new tour → `ScanAsset(status: stitching` (the status `StitchPipeline.stitchAndUpload` writes after a non-naive device stitch; `sweepStuckUploads` re-enqueues a `stitching` asset that has a panorama and no job), panoramaPath, thumbnailPath, framePaths (full-res, target order), frameOrientations (app yaw/pitch, roll 0; informational), frameTargetIndices, frameLowQuality, captureHFovDeg/VFovDeg (profile), captureCoveragePercent (×100), captureExposureScore, captureSharpnessScore, captureFrameCount, capturePlanTargetCount, captureSkippedCount, captureLowQualityCount, propertyId, captureLogDir)` → `saveAsset` → `enqueueUpload`; room → `Room(panoramaPath)` → `saveRoom` → `uploadQueue.enqueueRoom(asset, room)`. Clear the guided record. State carries enums (`GuidedPrompt`, `FrameRejectionReason`, `ShutterBlock`), never English text.
`models.dart`: add `ScanAsset.captureLogDir` (`String?`, JSON key `captureLogDir`, legacy records read null; copyWith with the null-reset sentinel). The file must stay ≤ 600 lines; if not, move `Room` to `core/models/room.dart` and re-export it from `models.dart`.

### C2 — recovery, lifecycle, retry and clean-up

`CaptureSessionStore`: `loadGuided()`, `saveGuided(GuidedSessionRecord)`, `clearGuided()` (id `active_guided`; `load()` of the legacy record is unchanged). Controller: `GuidedResumeOffer` when a record exists and its folder, `session.json` and all frame and preview files exist; otherwise clear it and set `resumeError`. `resume()` → start the stored mode (if it cannot run now → error with Discard) → phase `reanchor` → `confirmReanchor()` applies the Decision Log rule. `discard()` deletes the folder only when it is under `<docs>/captures/` and clears the record. `suspend()` runs on `AppLifecycleState.paused` only (the app is in the background): it stops the plugin and keeps the record; on `resumed` the screen calls `resume()` (re-anchor again). `inactive` (the camera permission alert, Control Centre, a notification pull) does nothing, so the plugin's own permission prompt does not stop the session.
`capture_recovery.dart` `retryStitch`: when `asset.captureLogDir != null`, call new `retryGuidedStitch` (decode `session.json`, previews, `runPreviewStitch`, save the panorama, status `stitching`, `enqueueUpload`). `upload_pipelines.dart` `publish`: `needsCloudStitch` is false when `asset.captureLogDir != null`. `local_asset_repository.dart` `deleteAsset`: delete `captureLogDir` recursively when it is under `<docs>/captures/`. `sweepOrphanedCaptures`: keep folders named by `captureLogDir` in asset records and the folder of the `active_guided` record.

### U1 — guided capture UI

Router `/capture` → `CaptureEntryScreen(assetId, propertyId)` (both from query parameters; `propertyId` via `int.tryParse`). The entry: `Env.guidedCapture` false, or not iOS, or capability null/error, or no runnable mode → legacy `CaptureScreen(assetId:, propertyId:)`. Else: guided resume offer (C2) first; then the mode rule (Decision Log) with `ModePickerSheet`; then `GuidedCaptureScreen(mode, assetId, propertyId)`.
`GuidedCaptureScreen` (≤ 400 lines; widgets in `presentation/widgets/`): full-bleed preview (`guidedPreviewBuilderProvider`, default `PanoCapturePreview()`; tests inject a placeholder), `WorldTargetOverlay` (uses `PreviewProjector`; open targets hollow, the current target filled with a hold ring, off-screen current target as an edge arrow), `CoverageSphere` (CustomPainter, ~96 px, lat/long cells of `CoverageGrid` turned so the current view faces the user), `PivotRing` (Precise only: green ok, amber warn, red block, arrow to P0), status line (tracking limited, hold still, move back, exposure locked, antibanding not applied), counter `k / N`, Skip, manual shutter, mode chip with "Change" before the first shot, step-back card before the nadir, re-anchor card on resume. `permission_denied` → message and "Open Settings" (`openAppSettings`). After `finish`: "Checking your photos…" → `GuidedResultsSheet` (coverage map from `ResidualReport.coverageMask`, coverage %, weak count, "Re-shoot N photos" / "Use anyway") → `CaptureReviewSheet` with `initialPropertyId` (new tours only). All strings in ARB en + hi.

### Z — docs and full gates

Shared with `ws7-store-readiness.md`. Update `docs/generated/feature-map.md` (capture: guided flow, entry, mode store, preview stitch; settings: language, account deletion; core: permissions, deep links), `docs/product-specs/capture-and-stitch.md` (guided flow, modes without a default, auto-shutter, pivot, nadir, preview stitch and re-shoot, legacy flow for Android), `docs/references/native-plugins.md` (check), `docs/RELIABILITY.md` (guided session recovery, `captureLogDir` rules), `docs/QUALITY_SCORE.md`, `docs/exec-plans/tech-debt-tracker.md` (new rows only for real deferred work, for example the Metal stitch if S1 trips the rule), `docs/FRONTEND.md` (l10n rule: every user-facing string in both ARB files), `ARCHITECTURE.md` (`lib/l10n`, `core/permissions`). Fill Progress, Outcomes & Retrospective and Artifacts in both plans. Keep both plans in `active/` (the M5 gate and the device checks are open). `mobile/AGENTS.md` does not change. Run the full lane gates and list every NOT-RUN check with its reason. Return root-doc notes (`docs/FEATURES_AND_USER_FLOWS.md`, `docs/VERIFICATION_LOG.md`, root `README.md` Splat Lab line) in the final report; do not edit root docs.

### Task map

The lane runs ten tasks in this order. Each task ends with its own gates and a commit of its own paths.

| Task | Content | Plan sections |
|------|---------|---------------|
| T1 | E4 + L0 | E4, L0 |
| T2 | P1 | P1 |
| T3 | D1 | D1 |
| T4 | S1 | S1 |
| T5 | C1 | C1 |
| T6 | C2 | C2 |
| T7 | U1 | U1 |
| T8 | W1 | `ws7-store-readiness.md` W1 |
| T9 | W2 | `ws7-store-readiness.md` W2 |
| T10 | Z | Z |

## Concrete Steps

Working directory `360-tours/mobile` unless stated. Flutter is `/Users/sakshammittal/development/flutter/bin/flutter`.

    cd app && flutter pub get && flutter gen-l10n
    cd app && flutter analyze && flutter test <changed test files> && flutter test
    cd app/packages/pano_capture && flutter pub get && dart run pigeon --input pigeons/messages.dart && flutter analyze && flutter test
    cd app && flutter build ios --simulator --debug          # when Swift, Pigeon or native config changes
    cd app && flutter build ios --debug --no-codesign        # P1 and Z
    ./scripts/check_docs_harness.sh && dart run scripts/check_architecture.dart
    cd app && flutter test --dart-define=PERF=true test/preview_stitch_perf_test.dart   # S1 timing

Git (per task): check `git config user.email` prints `saksham1991999@gmail.com`; `git add -- <new files>`; `git commit -m "<type>(mobile): …" -- <every path of the task>`. Never stage paths outside `360-tours/mobile/`. On `index.lock`, wait 5 s and retry (up to 10 times). `dart format` only the files you wrote (never `*.g.dart`, `messages.g.dart`, `app_localizations*.dart`).

## Validation and Acceptance

- E4: `test/viewer_screen_test.dart` has no `mode`; `test/asset_detail_screen_test.dart` shows no "3D world" action; `test/deep_links_test.dart` still maps `view3d` to the panorama viewer.
- L0: `test/l10n_test.dart` (every `app_en.arb` key is in `app_hi.arb` with the same placeholders; Hindi values contain Devanagari); `test/locale_preference_test.dart`; `test/settings_language_test.dart` (switching to हिन्दी renders Hindi settings text); `test/capture_review_sheet_test.dart` (en and hi; `onSave` gets name and property; preselect: id in the list stays selected, id not in the list → null and the note, loading → Save disabled, load error → null). `flutter gen-l10n` leaves `git status --porcelain lib/l10n` empty.
- P1: plugin `test/pano_capture_test.dart` (lock passes `antibanding50Hz` and returns the result; capture passes `previewLongSide`; errors become `PanoCaptureException`); app `test/capture_lab_test.dart` green with the new API; both iOS builds pass; the podspec still says `'15.0'`.
- D1: `test/camera_intrinsics_test.dart` (4032×3024, fx = fy = 2843.5 → hFov ≈ 56.0°, vFov ≈ 70.6°; `previewLongSideFor` → 960 for that K, ≈ 1669 for f = 1575), `test/guided_plan_test.dart` (nadir last, exactly once), `test/pose_math_test.dart` (`rotateYaw` adds yaw; angle at the nadir), `test/screen_projection_test.dart` (on target → view centre; turn right 5° → dot left of centre; tilt up → dot below centre; roll keeps the centre; behind → null; aspect-fill crop for 390×844 and 1920×1440), `test/aim_tracker_test.dart`, `test/pivot_monitor_test.dart` (replay: 5 mm jitter ok, 3 cm warn, 5 cm block, nadir horizontal only, < 10 samples unknown), `test/auto_shutter_test.dart` (replay: one fire per hold, none while turning), `test/coverage_grid_test.dart` (full plan + nadir ≥ 99 % for both profiles), `test/capture_mode_store_test.dart` (null first, then the saved mode), `test/capture_log_test.dart` (decode then encode equals the golden bytes).
- S1: `test/log_basis_test.dart`, `test/panorama_blending_k_test.dart`, `test/overlap_residual_test.dart`, `test/preview_stitch_test.dart` (small canvas, e.g. 512×256, to keep CI fast); legacy `panorama_*_test.dart` and `stitcher_test.dart` green; perf numbers in Artifacts.
- C1: `test/guided_capture_controller_test.dart` (precise replay → one frame per target, lock with antibanding before the first shot, `session.json` decodes after each frame, nadir waits for `confirmStepBack`, pivot `block` stops shots, reject then hysteresis, quick mode has no pivot), `test/guided_capture_save_test.dart` (results with a weak target → re-shoot replaces the frame and deletes the old files → save makes a `stitching` asset with `captureLogDir` and calls `enqueueUpload`; room save calls `enqueueRoom`).
- C2: `test/guided_capture_resume_test.dart` (a new controller loads the record; `confirmReanchor` stores new poses rotated by `o1 − o2`; a broken record gives `resumeError`; discard deletes only under `<docs>/captures`), `test/guided_retry_stitch_test.dart`, `test/upload_queue_test.dart` (no `uploadFrames` step for a `captureLogDir` asset), `test/upload_sweep_test.dart` or `test/capture_session_test.dart` (sweep keeps guided folders).
- U1: `test/capture_entry_screen_test.dart` (first run shows the picker with no preselection; a tap saves the mode; the second run skips the picker and shows the chip; a stored mode that cannot run shows the picker; no runnable mode → legacy screen; `GUIDED_CAPTURE=false` → legacy), `test/guided_capture_screen_test.dart` (fake plugin + replay: dots move with the pose, pivot block prompt, step-back card, results sheet → re-shoot; Hindi locale shows Hindi text).
- Z: full lane gates green (see the last task).

## NOT-RUN checks

These cannot run here. Report each one as NOT-RUN with this reason.

- Any live camera, ARKit, CoreMotion or preview behaviour: ARKit and the camera do not run in the simulator, and no device is attached.
- Dot alignment against the live preview, the coverage sphere and pivot ring on a real phone: device only.
- ARKit pivot thresholds and jitter in real hands, auto-shutter feel: device only.
- AE/AWB/focus lock and the 50 Hz snap result (`LockResultMsg`) on real hardware, banding under 50 Hz light: device only.
- On-device preview stitch time and memory (the Metal decision): device only; S1 records VM time.
- Resume re-anchor accuracy after a real kill: device only.
- `PERF` timing and the backend synthetic evaluation are local measurements, not gates; the seed-panorama evaluation is NOT-RUN when the git-ignored seeds are missing.
- Hindi copy review by a native speaker: no reviewer.
- The M5 default-mode gate: still open in `ws1-m1-0-capture-spike.md`; never fill it here.

## Idempotence and Recovery

Pigeon and gen-l10n are re-runnable; regenerate after any change to `pigeons/messages.dart` or an ARB file and commit the outputs. Each guided session writes only into its own `<docs>/captures/<epochMs>/` folder. A failed task leaves its paths reverted or committed (brief). The legacy capture flow, the Capture lab and the legacy stitch ladder keep working at every milestone.

## Artifacts and Notes

Docs note for the lead: `Env.guidedCapture` defaults to `true`, but no device has run the guided flow (NOT-RUN). Set `--dart-define=GUIDED_CAPTURE=false` for a release until the device checks pass, or flip the default.

(S1 fills: calibration residuals for true / 4° / missing-frame cases; VM timings for Precise and Quick; one 12 MP decode time; the chosen `kResidualThreshold`.)

## Interfaces and Dependencies

Pigeon delta (`app/packages/pano_capture/pigeons/messages.dart`):

    class LockConfigMsg { bool antibanding50Hz; }
    class LockResultMsg { bool exposureLocked; bool whiteBalanceLocked; bool focusLocked;
                          bool antibanding50Hz; double? exposureDurationS; double? iso; String? note; }
    class FrameMsg { …existing fields…; String? previewPath; int? previewWidth; int? previewHeight; }
    @HostApi() abstract class PanoCaptureHostApi {
      CapabilityMsg checkCapability();
      @async IntrinsicsMsg startSession(SessionConfigMsg config);
      @async LockResultMsg lockExposureAndWhiteBalance(LockConfigMsg config);
      @async FrameMsg captureFrame(int index, int previewLongSide);   // 0 = no preview
      @async void stopSession();
    }

Facade (`package:pano_capture/pano_capture.dart`): `PanoCapture.lock({bool antibanding50Hz = true}) → Future<LockResultMsg>`, `PanoCapture.capture(int index, {int previewLongSide = 0}) → Future<FrameMsg>`, `kPanoCapturePreviewViewType = 'pano_capture/preview'`, `PanoCapturePreview` widget. Test fake `app/test/support/fake_pano_capture.dart`: `FakePanoHostApi extends PanoCaptureHostApi` (configurable `CapabilityMsg` and K; writes small textured JPEGs to `frames/%04d.jpg` and, when asked, `preview/%04d.jpg` at the requested long side; records lock configs and capture calls; optional queued errors) and `FakePoseFeed` (a `StreamController<PoseMsg>` fed from a pose replay), plus `PanoCapture fakePanoCapture(FakePanoHostApi, FakePoseFeed)`.

Domain (`app/lib/features/capture/domain/`):

    class CameraIntrinsics { final double fx, fy, cx, cy; final int width, height;
      CameraIntrinsics scaledTo(int width, int height); }
    int previewLongSideFor(CameraIntrinsics k, {int equirectWidth = 4096, int min = 960, int max = 2048});
    factory CameraProfile.fromIntrinsics(CameraIntrinsics k, {required String name});  // portrait hold
    enum CaptureMode { precise, quick }  // wire 'precise'|'quick'; static CaptureMode? fromWire(String?);
                                         // CaptureLogMode get logMode; bool get hasPosition
    class GuidedTarget { final int index; final double yawDeg, pitchDeg; final bool isNadir; }
    class GuidedPlan { final CameraProfile profile; final List<GuidedTarget> targets;
      static GuidedPlan forProfile(CameraProfile p); Map<String, dynamic> toJson(); factory GuidedPlan.fromJson(...); }
    // pose_math.dart (vectors are List<double> of length 3, log world)
    List<double> logDirection(double yawDeg, double pitchDeg);   // (cos p·sin y, sin p, −cos p·cos y)
    List<double> forwardOf(Quat q); List<double> rotateVec(Quat q, List<double> v);
    double angleBetweenDeg(List<double> a, List<double> b);
    Quat rotateYaw(Quat q, double deltaYawDeg);                  // yaw(rotateYaw(q, d)) == yaw(q) + d
    List<double> rotateYawVec(List<double> v, double deltaYawDeg);
    class AimTracker { AimTracker({double windowS = 0.2}); void add(double tS, Quat q);
      double? get angularRateRadS; double? aimErrorDeg(List<double> targetDir); void reset(); }
    enum PivotState { unknown, ok, warn, block }
    class PivotMonitor { PivotMonitor({double windowS = 1.5, double warnM = 0.02, double blockM = 0.04, int minSamples = 10});
      void add(double tS, List<double> positionM, {required bool trackingGood});
      void anchorNow(); List<double>? anchor; double? offsetM({bool horizontalOnly = false});
      PivotState state({bool horizontalOnly = false}); List<double>? backDirection({bool horizontalOnly = false}); }
    enum ShutterBlock { none, aim, moving, pivot, tracking, busy, stepBack }
    class ShutterInputs { double? aimErrorDeg; double? rateRadS; PivotState pivot; String tracking; bool busy; bool stepBackPending; }
    class AutoShutter { AutoShutter({double maxAimErrorDeg = 3, double maxRateRadS = 0.1, int holdSamples = 2});
      ShutterBlock block(ShutterInputs i); bool shouldFire(ShutterInputs i); void rearm(); }
    class PreviewProjector { PreviewProjector({required CameraIntrinsics k, required Size viewSize});
      Offset? project(List<double> dirWorld, Quat camToWorld); bool isOnScreen(Offset p); }
    class CoverageGrid { CoverageGrid({double cellDeg = 5}); void paintFrame(Quat q, CameraIntrinsics k);
      double get fraction; int get rows; int get cols; bool isCovered(int row, int col); int get version; }
    class GuidedSessionRecord { int version = 1; String sessionId; String sessionDir; CaptureMode mode; DateTime createdAt;
      GuidedPlan plan; Map<int, int> frameByTarget; Set<int> lowQualityTargets; Set<int> skippedTargets;
      int nextFrameIndex; double? yawOriginRawDeg; List<double>? pivotAnchor; String? intoAssetId; int? propertyId;
      toJson / fromJson (legacy-safe) }
    CaptureLog.fromJson(Map<String, dynamic>); CaptureLog decodeCaptureLog(String json);
    // stitching/
    CameraBasis basisFromLogQuat(Quat q);
    class BlendFrameK { Uint8List rgb; int width, height; CameraIntrinsics k; CameraBasis basis; double gain; bool lowQuality; }
    CameraProfile conservativeProfileOf(CameraIntrinsics k);
    void accumulateFrameK(BlendAccumulator acc, BlendFrameK f, {required List<double> sinLon, cosLon, sinLat, cosLat});
    class PreviewFrameInput { int targetIndex; String imagePath; CameraIntrinsics k; Quat orientation; bool lowQuality; }
    class PreviewStitchOptions { int width = 4096; int height = 2048; double yawOriginDeg = 0; int residualWidth = 512;
      double residualThreshold = kResidualThreshold; int minOverlapPx = 150; }
    enum WeakReason { residual, isolated, coverage }
    class FrameResidual { int targetIndex; double meanAbsDiff; int overlapPx; int pairCount; WeakReason? weak; }
    class ResidualReport { List<FrameResidual> frames; double coverageFraction; Uint8List coverageMask;
      int maskWidth, maskHeight; List<int> weakTargets; }
    class PreviewStitchResult { String panoramaPath; String thumbnailPath; ResidualReport report;
      double exposureScore; double sharpnessScore; int elapsedMs; }
    typedef PreviewStitchRunner = Future<PreviewStitchResult> Function(
      List<PreviewFrameInput> frames, List<GuidedTarget> targets, String outDir, PreviewStitchOptions options);
    Future<PreviewStitchResult> runPreviewStitch(...);   // Isolate.run
    ResidualReport checkOverlaps(...); const double kResidualThreshold; const double kHoleTargetFraction = 0.002;

Core: `documentsDirProvider` (`Provider<Directory>`), `localStoreProvider` (`Provider<LocalStore>`), both overridden in `main.dart`. Capture data: `capturesRootProvider` (`Provider<Directory>`), `captureSessionStoreProvider` (`Provider<CaptureSessionStore>`) in `data/capture_providers.dart`. Data: `CaptureModeStore` (`Future<CaptureMode?> load()`, `Future<void> save(CaptureMode)`, key `capture_mode_last`); `CaptureSessionStore.loadGuided / saveGuided / clearGuided` (id `active_guided`); `panoCaptureProvider`, `captureCapabilityProvider` (`FutureProvider<CapabilityMsg?>`, null when not iOS or on error) in `data/pano_capture_provider.dart`; `intrinsicsFromMsg(IntrinsicsMsg) → CameraIntrinsics`.

Presentation: `guidedCaptureControllerProvider`; `enum GuidedPhase { idle, starting, aiming, shooting, checking, results, naming, saving, reanchor, suspended, error }`; `CaptureEntryScreen({String? assetId, int? propertyId})`; `GuidedCaptureScreen({required CaptureMode mode, String? assetId, int? propertyId})`; `guidedPreviewBuilderProvider`; `ModePickerSheet`; `WorldTargetOverlay`; `CoverageSphere`; `PivotRing`; `GuidedResultsSheet`; `CaptureReviewSheet({required List<String> framePaths, required int missingCount, required int lowQualityCount, String? intoAssetId, int? initialPropertyId, required Future<void> Function(String name, int? propertyId) onSave, VoidCallback? onRetakeMissing})`.

Models: `ScanAsset.captureLogDir` (`String?`). Env: `Env.guidedCapture` (`GUIDED_CAPTURE`, default `true`). Settings: `AppLanguage`, `localePreferenceProvider` (key `app_language`). Route: `/capture?assetId=<local asset id>&propertyId=<int>`.

Session folder: `<docs>/captures/<epochMs>/session.json` (capture log v1), `frames/%04d.jpg` (full resolution, sensor-native), `preview/%04d.jpg`, `stitch/panorama.jpg`, `stitch/thumb.jpg`.

Pose replay fixture format (`tours360.pose-replay/1`): `{"schema": "tours360.pose-replay/1", "mode": "precise"|"quick", "intrinsics": {fx, fy, cx, cy, width, height}, "samples": [{"t": s, "q": [w, x, y, z], "p": [x, y, z] | null, "tracking": "good"|"limited"|"unavailable", "frame": "arkitCamera"|"coremotionDevice"}]}`.

New dependencies: `flutter_localizations` (SDK), `intl` (pinned by `flutter_localizations`). No new pub packages otherwise.
