# Spec: capture and stitch

## Intent

User captures a room with the phone camera under guided targets, producing a 2:1 equirectangular panorama suitable for the 360 viewer.

There are two capture flows behind one route:

- **Guided capture** (iOS and Android, WS1 M1.5): the `pano_capture` plugin, a live camera preview, world-fixed target dots, an automatic shutter, an on-device preview stitch with a re-shoot offer. Device behaviour is NOT-RUN: no device has run this flow yet.
- **Legacy capture** (**Smart Capture V2**, `CaptureScreen`): the `camera` package, adaptive targets, quality gating, single-target retake, crash-safe session recovery and the stitch ladder. Phones with no runnable guided mode use it.

## Entry: `/capture`

1. Navigate to `/capture?assetId=&propertyId=` (a full-screen page). `assetId` adds a room to an existing tour. `propertyId` (an integer; any other value is ignored) preselects a property for a new tour. The "Create 360 tour" deep link opens this route (`share-and-viewer.md`).
2. Ask before capture. Explain photo rights, frame uploads, blur, credit use and public location from GPS or EXIF. An older record with no owner can be kept or explicitly removed. It cannot be opened. Declining consent or leaving after a storage error returns to the previous screen or the asset list if capture replaced the route.
3. `CaptureEntryScreen` opens the legacy `CaptureScreen` when one of these is true:
   - the kill switch is off (`GUIDED_CAPTURE=false`; read only through `guidedCaptureEnabledProvider`, default `Env.guidedCapture`, which is `true`);
   - `captureCapabilityProvider` is null (outside iOS and Android, or the capability check failed);
   - neither mode can run on this phone (`modeBlockReasons` is not empty for both modes).
4. If Android rejects the lens metadata at startup, offer the standard camera. Recheck capabilities and preserve the property, room parent and saved mode. Otherwise the guided flow starts. A stored unfinished guided session comes first (see "Recovery"). Then the mode rule.

## Capture modes (no default)

- **Precise** (mode A): main lens with ARKit world tracking, iOS 16+. More photos, and a pivot check that the phone stays in one spot.
- **Quick** (mode B): ultra-wide lens with CoreMotion on iOS or the Android game rotation vector. Android needs a verified ultra-wide zoom below 1, a 90° or 270° sensor and camera permission. Fewer photos, no pivot check.
- The capture mode is a user choice. No mode is the default, and the picker shows no preselection and no "recommended" label. The default-mode decision is the M5 device gate in `ws1-m1-0-capture-spike.md`, which has not run.
- On first use, the Android picker shows runnable modes only. The iOS picker also shows blocked modes and explains why. Even when just one mode can run, wait for the user to tap it.
- Later runs: the last tapped mode (`CaptureModeStore`, key `capture_mode_last`) starts at once, with a "Change" chip before the first photo. "Change" discards the empty session and shows the picker. When the stored mode cannot run now, the picker shows again. Only a tap in the picker writes the stored mode.

## Guided flow

Before starting the camera, the app asks once for optional foreground location. The app continues if the user declines, GPS times out or no compass is available. A tour can have coordinates without a heading. Only a recent attitude paired with the first stable camera poses can establish north. Resume never takes another reading. The private `map_anchor.json` holds the result. Only a new tour can send coordinates and accuracy. When a heading is available, target 0 also gets `compass_heading_deg`. Camera startup and recovery never depend on a location fix.

1. The plugin session starts in `<docs>/captures/<epochMs>/`. Precise uses ARKit + the main lens; Quick uses the ultra-wide lens with CoreMotion on iOS or the game rotation vector on Android. The camera profile comes from the returned intrinsics (K), not from a field-of-view guess. The guided plan (`GuidedPlan.forProfile`) puts the floor (nadir) photo last.
2. The screen shows the live preview (`PanoCapturePreview`), target dots that stay fixed on the room (`WorldTargetOverlay`; the current target has a hold ring, or an edge arrow when it is off screen), a coverage sphere that fills as photos are accepted, the counter `k / N`, Skip, a manual shutter and Finish (from 4 photos). Precise also shows the pivot ring.
3. Target 0 is where the phone first faces (the first pose with a pitch below 60°).
4. Auto-shutter: a photo is taken when the aim error is at most 3° and the phone turns slower than 0.1 rad/s on two pose updates in a row, with no shot in flight, no step-back card open, tracking available and no pivot block. The first photo of a session waits 1.5 s after the first pose (`kFirstShotSettleS`), so auto-exposure settles and the "Change" chip can be tapped.
5. Before the first photo the app locks exposure, white balance and focus, and asks for 50 Hz antibanding (an exposure time that is a whole multiple of 10 ms). The status line says "Exposure locked", or that the 50 Hz flicker guard is not applied, or that exposure is not locked. A failed lock does not stop the capture.
6. Pivot (Precise only): the mean ARKit position over the last 1.5 s (at least 10 good samples) is compared with the capture point (set at an accepted photo). More than 2 cm shows "Keep the phone in the same spot"; more than 4 cm shows "Move the phone back to the capture point" and blocks the automatic and the manual shutter. For the floor photo only the horizontal offset counts.
7. Each photo has a preview JPEG next to it. The quality gate reads only the preview. A rejected photo is deleted and the same target stays; after 3 rejections in a row the photo is accepted with a low-quality flag. `session.json` (capture log v1) is written after each accepted photo.
8. Nadir: before the floor photo a "Floor photo" card asks the user to take one step back and to hold the phone over the capture point. "Ready" arms the shutter.
9. Finish (all targets, or at least 4 photos): "Checking your photos…" runs the preview stitch (see below). The results show the covered percent, the number of weak photos (a gap or no overlap), the number of skipped photos, and "Re-shoot N photos" with "Use anyway" (or "Continue" when nothing needs a re-shoot). A photo that only the residual flags is advice: the text says it "may not line up exactly", "Continue" is the main action and "Re-shoot N photos" is optional. When a weak or skipped photo is also in the list, "Re-shoot" stays the main action and re-shoots the advice photos too. The report scrolls; the actions stay at the bottom. A re-shoot runs in the same plugin session and replaces the old files.
10. Name the tour or room in the review sheet. A new tour can also name a property. Keep the local guided preview private. Enqueue the approved capture session and show the preview immediately. The legacy pipeline cannot send, publish or share that preview.
11. All guided text is in English and Hindi (ARB files). The controllers hold enums only.

## On-device preview stitch (M1.2)

- `runPreviewStitch` (`domain/stitching/preview_stitcher.dart`) runs in an isolate. It blends the previews with their own K and the full log quaternion at 4096×2048 (`panorama_blending_k.dart`), with per-frame exposure gains. It writes `stitch/panorama.jpg` and `stitch/thumb.jpg` (at most 640 px wide).
- `checkOverlaps` (`overlap_residual.dart`) makes a coverage map and a per-photo residual at 512×256. A target is weak when its residual is above `kResidualThreshold` (18), when it overlaps no other photo, or when an uncovered area near it is at least 0.2 % of the sphere. The controller also offers every skipped target. The residual is advice: it can miss one photo that is 4° off and can flag a good photo in a high-contrast room (TD-024). The results sheet shows a `residual` target as advice (`residualAdviceTargets`), never as a weak photo.
- Time in the test VM: Precise 1.8 s (25 previews of 960×720), Quick 2.6 s (19 previews of 1669×1252). The "Metal only above 30 s" rule did not trip. On-device time and memory are NOT-RUN.

## Cloud refinement

Saving writes `cloud_meta.json` with the selected mode, pose source and
yaw origin. `cloud_owner.json` binds the owner, session, optional parent
and link approval to this save. These files leave capture log v1 unchanged.
Read the accepted frames, rotate orientation and position into app yaw,
and send intrinsics, exposure and the target with each private original.

The asset card shows preparation, registered frame count, stitching and
image checks. The local preview stays on this phone. For approved new
tours, verify the processed scene and publish an unlisted link. Existing
tours and replacement rooms retain their visibility. **View** opens the
published scene, including a non-main scene.

A failure keeps the local result. **Use current panorama** dismisses the
failure without publishing. **Retry refinement** checks the existing job
first. A new stitch costs five credits per attempt and requires confirmation.
After a successful stitch, `csRetryImage` can retry privacy and delivery
work for free. A changed remote image blocks replacement. The signed-in
owner can still inspect the local preview.

## Recovery (guided)

- A guided session keeps a progress record (`CaptureSessionStore`, key `active_guided:<owner>` or the matching earlier device-wide record) next to its own folder. On the next `/capture`, the current owner can resume or discard a record with accepted photos. The app checks the folder before reading the log. Resume starts the stored mode (never another mode) and shows a "Line up again" card: the user points at the spot of a stored photo, holds still and taps Continue; new poses are then mapped into the first session's world. A broken record shows "cannot resume" and is cleared.
- A terminal camera failure shows Retry. Allow an in-flight exposure to finish before stopping. Re-anchor when saved photos exist.
- When the app goes to the background while the camera runs, the capture pauses ("Capture paused") and continues with the same re-anchor step. Details: `RELIABILITY.md`, "Guided capture recovery".

## Legacy flow

1. `/capture` opens `CaptureScreen` in the cases listed under "Entry".
2. Permissions: camera + motion sensors. On Android a rationale dialog shows before the system camera prompt (`requestCameraWithRationale`).
3. `CaptureController` + `OrientationEngine` fuse sensor data. A `CaptureTargetPlanner` builds the adaptive target plan from the documented camera-FOV profile (see `capture_targets.dart` — no fixed 16-shot layout; ring spacing derives from FOV × (1−overlap), pole rings snap to 90−vFov/2).
4. On an interrupted session the user gets Resume/Discard (persisted via `CaptureSessionStore`, id `active`); a corrupted session shows "Unable to resume capture".
5. Each frame is quality-gated on device (sharpness, brightness, stability, duplicate-angle) before it counts. A rejected frame retakes the SAME target; after 3 consecutive rejections the frame is accepted with a low-quality flag (hysteresis — never trap the user).
6. Frames saved to disk with orientations; the session is persisted after every state change.
7. Completion gate: all angles captured → review. Skipped angles keep the user in aiming with "Capture incomplete. N angles need to be retaken"; the review sheet lists gaps and offers "Retake missing angles".
8. `StitcherService.stitch` combines the frames locally with optional OpenCV refinement.
9. The saved panorama goes to private storage. Publication waits for privacy processing and a matching web image.

The legacy screen text is in English and Hindi too.

## Processing preference

`features/settings` stores whether to try OpenCV refinement or use the faster orientation blend. This setting applies only to the standard camera.

## Acceptance

- `capture_upload_loader_test.dart` checks pose conversion, owner and path guards, and optional map fields. `capture_session_queue_test.dart` checks restart, registration, replacement, image verification, retries and consent. `cloud_cards_test.dart` checks the actions and messages in English and Hindi.

- Guided entry and screen: `capture_entry_screen_test.dart` (picker with no preselection, a tap saves the mode, the stored mode with "Change", the one-runnable case in en and hi, legacy fallbacks), `guided_capture_screen_test.dart` (dots follow the pose, pivot block, step-back card, results and re-shoot, review and save, lifecycle, Hindi), `guided_results_sheet_test.dart` (residual targets are advice; weak and skipped targets keep "Re-shoot" as the main action; large text scrolls; Hindi).
- Guided controller with the fake plugin and pose replay: `guided_capture_controller_test.dart`, `guided_capture_save_test.dart`, `guided_capture_resume_test.dart` (resume and re-anchor, kill window, lifecycle groups).
- Guided domain: `camera_intrinsics_test.dart`, `guided_plan_test.dart` (nadir last, once), `pose_math_test.dart`, `screen_projection_test.dart`, `aim_tracker_test.dart`, `pivot_monitor_test.dart`, `auto_shutter_test.dart`, `coverage_grid_test.dart`, `capture_mode_test.dart`, `capture_mode_store_test.dart` (null on first run), `guided_session_test.dart` (a missing or unknown mode reads as null, never a default).
- Preview stitch: `log_basis_test.dart`, `panorama_blending_k_test.dart`, `overlap_residual_test.dart` (threshold calibration), `preview_stitch_test.dart`.
- Planner invariants (360° azimuth coverage per ring, no elevation holes, overlap ≥ configured fraction, unique in-bounds targets) covered by `capture_plan_test.dart`.
- Quality gate decides accept/reject deterministically (`frame_quality_test.dart`); borderline frames accepted; hysteresis accept-after-3.
- Session persist → kill → resume keeps frames and resumes the correct target (`capture_session_test.dart`).
- Stitching geometry/blend/quality are pure and deterministically tested (`panorama_geometry_test.dart`, `panorama_blending_test.dart`, `panorama_quality_test.dart`): roll-correct alignment (incl. the top-center-pixel invariant and the flipped-roll failure mode), coverage bands, seam agreement/clash, exposure gains, malformed-output rejection.
- `stitcher_test.dart`: the 24-target Phase 1 layout blends to ≥98% coverage with the poles covered; legacy 16-frame captures still stitch (partial, honestly reported); custom profiles work; low-quality flags reduce weight without breaking coverage.
- `upload_queue_test.dart` and `private_panorama_test.dart` exercise private ticket recovery, image verification, polling, retry and migration of legacy jobs.
- Capture UI fails clearly when camera unavailable (simulator message).
- NOT-RUN on a device: live preview, dot alignment, pivot thresholds in real hands, auto-shutter feel, the lock and 50 Hz result, on-device stitch time and memory, re-anchor accuracy after a real kill.

## Stitching (V2, legacy flow)

- **Metadata blend** (primary, always): roll-correct rays through the complete yaw/pitch/roll pose, bilinear sampling, coverage-aware weighted blending (`center × edge × quality`), per-frame exposure gains (median target, clamped 0.85–1.25). Output is a true 2:1 equirect; uncovered pixels stay black (honestly uncovered). Every stitch carries `PanoramaMetrics` (coverage %, horizontal/vertical coverage, seam, exposure, sharpness, overall, warnings). Blend performance: ~200ms/frame at production resolution in the test VM (see `stitcher_perf_test.dart`).
- **OpenCV rung** (`preferDevice`): frames yaw-ordered and downscaled; its letterboxed result is only shipped when it measurably beats the blend on both coverage and sharpness — a successful OpenCV stitch is never trusted on status alone, and a non-full-sphere result is marked `partial`.
- Standard camera frames stay on the phone because the private stitch endpoint requires calibrated frames. Only the private panorama is uploaded.
- Guided captures use the private session workflow above. Full-resolution frames and `session.json` stay on the phone until the asset is deleted (TD-030).

## Key files

- Entry and guided UI: `app/lib/features/capture/presentation/capture_entry_screen.dart`, `guided_capture_screen.dart`, `widgets/mode_picker_sheet.dart`, `widgets/world_target_overlay.dart`, `widgets/coverage_sphere.dart`, `widgets/pivot_ring.dart`, `widgets/guided_results_sheet.dart`, `widgets/guided_text.dart`
- Guided controller: `presentation/guided_capture_controller.dart`, `guided_capture_core.dart`, `guided_run.dart`, `guided_aim.dart`, `guided_frames.dart`, `guided_save.dart`, `guided_resume.dart`, `guided_run_resume.dart`, `guided_capture_state.dart`
- Guided domain: `domain/camera_intrinsics.dart`, `capture_mode.dart`, `guided_plan.dart`, `pose_math.dart`, `aim_tracker.dart`, `pivot_monitor.dart`, `auto_shutter.dart`, `screen_projection.dart`, `coverage_grid.dart`, `guided_session.dart`, `pose_alignment.dart`, `stitching/preview_stitcher.dart`, `stitching/panorama_blending_k.dart`, `stitching/overlap_residual.dart`
- Guided data: `data/pano_capture_provider.dart`, `capture_providers.dart`, `capture_mode_store.dart`, `capture_references.dart`
- `app/lib/features/capture/presentation/capture_screen.dart`
- `app/lib/features/capture/presentation/capture_controller.dart`
- `app/lib/features/capture/presentation/capture_state.dart`
- `app/lib/features/capture/domain/capture_targets.dart` (profile, planner, plan)
- `app/lib/features/capture/domain/frame_quality.dart`
- `app/lib/features/capture/domain/capture_session.dart` + `app/lib/features/capture/data/capture_session_store.dart`
- `app/lib/features/capture/domain/stitching/panorama_geometry.dart`
- `app/lib/features/capture/domain/stitching/panorama_blending.dart`
- `app/lib/features/capture/domain/stitching/panorama_quality.dart`
- `app/lib/features/capture/domain/stitching/stitcher_service.dart`
- `app/lib/features/capture/domain/orientation_engine.dart`
