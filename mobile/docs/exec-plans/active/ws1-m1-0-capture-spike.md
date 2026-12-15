# Tours v2 WS1 M1.0 — native capture plugin, capture lab and device gate

This ExecPlan is a living document. Maintain Progress, Surprises & Discoveries,
Decision Log, and Outcomes & Retrospective per docs/PLANS.md.

Design: `../../../../docs/design/2026-12-15-tours-v2-design.md` (WS1 M1.0).
Backend half (replay harness, synthetic fixtures): `360ghar-backend/docs/superpowers/plans/2026-12-15-capture-replay-harness.md`.
Contract between the two: `../../../../docs/capture-log-v1.md` and `../../../../docs/capture-log-v1.example.json`.

## Purpose / Big Picture

After this change a developer with an iPhone opens a dev-only **Capture lab** in the 360 Tours app, captures one room in one of two modes, and AirDrops a capture-log zip to a Mac. On the Mac, `uv run python scripts/replay_capture.py <zip> --out <dir>` (backend) turns it into an 8192×4096 panorama and a `report.json` (pose error, seam residual, coverage, tracking, capture time).

- **Mode A** — ARKit world tracking + main (wide) lens + `captureHighResolutionFrame` (iOS 16+), about 26 shots.
- **Mode B** — ultra-wide lens via AVFoundation + CoreMotion `.xArbitraryZVertical` pose, about 14 shots.

Three captures per room (A, B, and A on a tripod with a nodal slider as the parallax-free reference) decide which mode becomes the default for M1.1. That is the M1.0 gate.

Out of scope here (M1.1+): live camera preview, world-fixed target dots, auto-shutter, coverage sphere, pivot ring, Hindi text, on-device preview stitch, upload to the backend, Android.

## Progress

- [x] (2026-12-15) Spike (backend, synthetic frames from seed panoramas): pose-seeded bundle adjustment per connected component reaches 0.13–0.15° mean error from 0.77° seed error. See Surprises.
- [x] (2026-12-15) Plans written: this file + backend plan.
- [x] (2026-12-15) Backend plan Tasks 1–7 (contract, geometry, synthetic, align, compose, replay, eval): `360ghar-backend/app/services/capture_stitch/`, 54 tests, seed-set evaluation and a full-size mode-A smoke in Artifacts.
- [x] (2026-12-16) M0 Capture-log model in Dart with golden parity test (`capture_log.dart`, `test/capture_log_test.dart`, 5 tests).
- [x] (2026-12-16) M0b Pose conversion (`pose_conversion.dart`, `test/pose_conversion_test.dart`, 11 tests; all ExecPlan cases pass as hand-checked).
- [x] (2026-12-16) M1 `pano_capture` plugin: Pigeon API, Dart facade + tests (3 tests).
- [x] (2026-12-16) M2 Swift: mode A (ARKit), mode B (ultra-wide + CoreMotion), frame writer; `flutter build ios --simulator --debug` passes (first build 444 s, incremental 15 s). Not run on a device yet (M5).
- [x] (2026-12-16) M3 Capture lab screen, controller, writer, boundary mapping, share (`capture_lab_test.dart` 6, `pano_frame_mapping_test.dart` 8, `capture_log_writer_test.dart` 3). App suite 434 pass after the review fixes; `flutter build ios --debug --no-codesign` also passes (device slice links).
- [x] (2026-12-16) M4 Docs: native-plugins.md, feature-map.md, root FEATURES_AND_USER_FLOWS.md and VERIFICATION_LOG.md (results, end-to-end check, empty M5 gate table).
- [ ] M5 Device gate on physical iPhones (human run) and default-mode decision.

## Surprises & Discoveries

- Observation: OpenCV's `BestOf2NearestMatcher` fits `H` on keypoints centred on the image centre; using the plain `K` to recover the relative rotation rejected every pair.
  Evidence: spike 2026-12-15 — "pairs kept 0 rejected 138" with `K`; 76 kept with centred `Kc`.
- Observation: running `BundleAdjusterRay` over all frames moves frames that have no confident pair (plain ceilings) by 23–35° and skews the gauge for every other frame.
  Evidence: spike, seed pano 00102 living room — frames 12/13/14 at 34.6°/3.1°/23.3° error. Per-component bundle adjustment fixes it (max 0.57°).
- Observation: independent ±2° seed noise per frame breaks a 3° pair gate (relative error reaches 4°). Real gyro error is mostly slow drift; the synthetic noise model is ±1° jitter + 2° drift.
- Observation: seed panoramas are git-ignored and only 1774×887 — CI tests use a procedural panorama instead; seeds are a local evaluation set.
- Observation: existing plugins (`lidar_scanner`, `insta360_capture`) use hand-written MethodChannels and have no Dart tests.
- Observation: the `archive` package is already in `pubspec.lock` (via `image`); adding it as a direct dependency costs no new download.
- Observation: `BestOf2NearestMatcher` can return a pair with confidence > 1 and no homography (the refit on inliers fails after the confidence is set). The first gate skipped such pairs, so they reached the bundle adjustment unchecked.
  Evidence: seed set 2026-12-15 — pair (0, 10) of 00103 entrance (confidence 1.06, 23 inliers, `H` = None) froze a 22-frame adjustment at the seed poses (pose correction 0.0, seam residual 22.6 px); in 00101 bathroom one frame moved 12.2°. The gate now rejects a pair it cannot check.
- Observation: `BundleAdjusterRay` refines focal length even with a zero refinement mask (focal 468.7–471.1 after adjustment, logged 470). The composer uses the logged intrinsics, so the refined rotations did not match. `BundleAdjusterReproj` with a zero mask keeps the intrinsics fixed.
  Evidence: 20 seed panoramas, main lens, error in the main-component gauge — median `max_main` 0.102° (Ray) vs 0.078° (Reproj); median mean 0.117° vs 0.123°; worst case the same for both (about 0.9°, a weakly attached frame, see below). The fixed-intrinsics argument is the reason for the switch; the accuracy gain is small.
- Observation: on synthetic captures the ultra-wide plan (19 frames) forms one component in 20 of 20 seed panoramas; the main-lens plan (25 frames) does in 2 of 20, and 7 of 20 split into two multi-frame components (plain bathroom and bedroom walls). Frames outside the largest component keep seed-level error (0.5–0.9°). The gate is not the cause: on the procedural panorama and on 00102 bathroom and master bedroom, no rejected pair had a homography within 1° of the truth (rejected confident pairs were 2–10° off). The narrow main lens sees less texture per frame, so its homographies are worse. Synthetic frames have no parallax, so this is an early signal for M5, not a result.
- Observation: alignment was not repeatable. `BestOf2NearestMatcher` draws from OpenCV's global RNG, which `parallel_for_` passes to its workers, so the same capture kept different pairs on different runs.
  Evidence: 00103 living room, 16 RNG seeds — 8 attached frame 16 to the main component through one edge, (15, 16), whose 24 inliers sit in a small area. The edge cannot fix rotation about that area, so frame 16 kept its seed error (0.91°) inside the main component; in the other 8 runs it was isolated with the same error. `align_frames` now seeds the RNG; a repeatability test pins it. A per-frame constraint check (inlier spread) is M1.3 work.
- Observation: the first composer estimated block gains on full-resolution placements: 50 s and +3.3 GB for 25 frames of 12 MP at 4096 px wide, and the process was killed at 8192 px. Gains are now estimated on the 1024 px seam copy and applied at full resolution, as OpenCV's stitching pipeline does.
- Observation: seam residual only measures matched inliers, the same points the adjustment minimises, so it cannot see frames outside the match graph (00102 bathroom: components 10 + 8, seam residual below 1 px). The report now has `overlap_diff_gray`, the mean grey difference where two frames overlap after gain compensation. With true / aligned / seed poses: 2.82 / 3.74 / 14.17 (procedural panorama), 1.35 / 2.06 / 4.29 (00102 bathroom).

## Decision Log

- Decision: Pigeon (`pigeon: ^26.3.4`, dev dependency of the plugin) for the plugin API instead of hand-written channels.
  Rationale: typed messages on both sides; Kotlin output later (M1.5) from the same file. Generated files are committed.
  Date/Author: 2026-12-15 / Claude
- Decision: native code writes JPEG files and returns typed metadata; Dart builds `session.json`.
  Rationale: 12 MP images never cross the platform channel; the JSON contract lives in testable Dart.
  Date/Author: 2026-12-15 / Claude
- Decision: host method `captureFrame(int index)` instead of the design's `captureTarget(id)`; the target plan stays in Dart.
  Rationale: native code needs no plan in M1.0. Date/Author: 2026-12-15 / Claude
- Decision: CoreMotion → log-convention conversion happens in Dart (`pose_conversion.dart`), not Swift.
  Rationale: the axis maths is the classic bug source; Dart has unit tests, Swift here has none. Native sends the raw `CMAttitude` quaternion with `frame = coremotionDevice`. Date/Author: 2026-12-15 / Claude
- Decision: frames are stored in sensor-native orientation (EXIF orientation 1). Mode B sets the photo connection to `videoRotationAngle = 0` (iOS 17+) / `videoOrientation = .landscapeRight` (iOS 15–16).
  Rationale: intrinsics and pose then refer to the stored pixel grid; no EXIF rotation bugs. Date/Author: 2026-12-15 / Claude
- Decision: no live preview and a manual shutter in M1.0; guidance is numeric (target vs current yaw/pitch).
  Rationale: the gate measures pose and stitch quality; preview is M1.1 work. Date/Author: 2026-12-15 / Claude
- Decision: Capture lab is reachable only when `kDebugMode` or `--dart-define=CAPTURE_LAB=true`.
  Rationale: dev tool; TestFlight builds for the gate pass the define. Date/Author: 2026-12-15 / Claude
- Decision: bundle adjustment runs per connected component; isolated frames keep the seed pose (backend plan Task 4).
  Rationale: spike evidence above. Date/Author: 2026-12-15 / Claude
- Decision: `BundleAdjusterReproj` with a zero refinement mask replaces `BundleAdjusterRay`; the gate rejects a pair without a homography and decides both directions of a pair together.
  Rationale: Surprises above. M1.3 inherits both. Date/Author: 2026-12-15 / Claude
- Decision: one quaternion type, `Quat` in `pose_conversion.dart`; the capture log uses it for `orientation_quat` (no separate `CaptureLogQuat`). The capture log has no distortion class: M1.0 always writes `distortion: null`.
  Rationale: one type for the conversion and the log; YAGNI for distortion until M1.3. Date/Author: 2026-12-16 / Claude
- Decision: `checkCapability` also returns `DeviceMsg` (`platform`, `model` = machine identifier such as `iPhone16,1`, `osVersion`, `appVersion` = `<short>+<build>`), an addition to the pinned Pigeon definitions.
  Rationale: the capture log needs the exact phone for the device matrix; the app has no device-info package and Dart cannot read the machine identifier. Date/Author: 2026-12-16 / Claude
- Decision: mode A `startSession` returns the streaming frame's intrinsics at the streaming resolution, not values scaled to the still size; every `FrameMsg` carries the intrinsics of the stored image, scaled from `camera.imageResolution` to the captured buffer.
  Rationale: no API reports the high-resolution still size before the first shot; both formats are 4:3 from the same sensor, so the field of view for planning is the same. Date/Author: 2026-12-16 / Claude
- Decision: mode B re-encodes each photo from `cgImageRepresentation()` (sensor-native grid) and takes the CoreMotion sample closest to `photo.timestamp` (host clock). A gap over 50 ms marks the pose `limited`; over 0.5 s the newest sample is used.
  Rationale: guarantees EXIF orientation 1 whatever the connection rotation does, and ties the pose to the shutter, not to the button press. Date/Author: 2026-12-16 / Claude
- Decision: Lock also locks focus when the device supports it; stop returns exposure, white balance and focus to continuous auto.
  Rationale: focus breathing changes the field of view between frames, and mode B uses one field of view for all frames. Date/Author: 2026-12-16 / Claude
- Decision (advisor review, 2026-12-16): `logQuatOf` normalises every plugin quaternion (ARKit sends float32); the lab's clock starts at the first pose or, without one, at the first frame; the yaw origin is the first pose with |pitch| < 60°; the done state can share the zip again; mode B refuses a capture without an active connection.
  Rationale: each removes a way to lose or corrupt a device session. Date/Author: 2026-12-16 / Claude
- Decision: mode B photos use `photoQualityPrioritization = .balanced` (output maximum `.quality`).
  Rationale: avoids multi-frame fusion delay per shot; M5 measures capture time. Date/Author: 2026-12-16 / Claude
- Decision: the lab writes `exposure: null` unless both duration and ISO are > 0, and frame times count from the first pose after start (clamped at 0).
  Rationale: the backend contract requires both values > 0; the first pose marks the session start, so `capture_duration_s` includes the time to the first shot. Date/Author: 2026-12-16 / Claude
- Decision: `align_frames` seeds OpenCV's RNG (`RNG_SEED = 0`) so one capture always gives one result.
  Rationale: Surprises above; a gate decision needs repeatable numbers. Date/Author: 2026-12-16 / Claude
- Decision: the M5 default-mode rule compares `overlap_diff_gray` within each room, and `main_component_fraction` is a target; seam residual is a secondary check.
  Rationale: seam residual cannot see frames outside the match graph, and its pixel size differs per lens. The overlap difference depends on scene texture, so it is compared only between captures of the same room. Date/Author: 2026-12-16 / Claude
- Decision: truth error fits the global rotation on the largest component and reports `mean` (all frames) and `max_main` (largest component); the report lists component sizes.
  Rationale: a fit over all frames let isolated seed poses skew the main component by up to 1.5°; the composer places every frame relative to the largest component. Date/Author: 2026-12-15 / Claude

## Outcomes & Retrospective

At M3 (2026-12-16): everything an agent can verify without a phone is done. The Dart side (log model, pose conversion, boundary mapping, writer, lab controller) has 33 unit tests, and the Swift side compiles for the simulator. A synthetic capture sent through the lab controller and replayed from its zip gives the same report as the source folder, so the phone-to-replay contract holds. Not known yet: whether ARKit keeps `normal` tracking under pure rotation, the real CoreMotion sign convention (`kCoreMotionQuatIsDeviceToReference`), and the real lens behaviour (focus lock, ultra-wide distortion correction). Next: a TestFlight or debug build with `--dart-define=CAPTURE_LAB=true` on physical iPhones (M5; WS7 step 1 for TestFlight).

(Fill again at the gate.)

## Context and Orientation

- Capture feature: `app/lib/features/capture/` — `domain/capture_targets.dart` (`CameraProfile`, `CaptureTargetPlanner.createPlan`, `kHFovDeg = 55`, `kVFovDeg = 69` guess), `domain/orientation_engine.dart` (`flutter_rotation_sensor`, `ReferenceFrame.arbitrary`), `presentation/capture_screen.dart` (current capture flow; not changed here).
- Native plugin pattern: `app/packages/lidar_scanner/` (`pubspec.yaml` with `flutter.plugin.platforms.ios.pluginClass`, `ios/<name>.podspec`, `ios/Classes/*.swift`), referenced from `app/pubspec.yaml` by `path:`.
- Router: `app/lib/core/router.dart` (`GoRoute` list). Settings: `app/lib/features/settings/presentation/settings_screen.dart`. Env flags: `app/lib/core/env.dart` (`_resolve(define, envKey, default)` pattern, e.g. `spatialAiEnabled`).
- iOS target 15.0 (`app/ios/Podfile:2`); keep it. Team `HMWGCVU4SV`. `Info.plist` already has `NSCameraUsageDescription` and `NSMotionUsageDescription`.
- Terms: **pose** = camera-to-world rotation (+ optional position). **Log convention** = ARKit camera axes (x right, y up, looks along −z), world y up, unit quaternion `{w,x,y,z}`. **Sensor-native grid** = the landscape pixel grid the sensor delivers.

## Plan of Work

**M0 — Capture-log model (Dart).** New `app/lib/features/capture/domain/capture_log.dart`: immutable classes mirroring capture log v1 (`CaptureLog`, `CaptureLogFrame`, `CaptureLogPose`, `CaptureLogIntrinsics`, `CaptureLogTarget`, `CaptureLogExposure`, `CaptureLogWhiteBalance`, `CaptureLogDevice`) with `toJson()` in contract field order, and `String encodeCaptureLog(CaptureLog log)` = `JsonEncoder.withIndent('  ').convert(log.toJson()) + '\n'`. Copy the golden to `app/test/fixtures/capture_log_v1_example.json`. Test `app/test/capture_log_test.dart`: build the same two-frame session in code → `encodeCaptureLog` equals the fixture byte for byte; the fixture equals `../../docs/capture-log-v1.example.json` (path relative to `app/`). Keep the example free of exponent-format numbers (Dart `1e-7` vs Python `1e-07`).

**M0b — Pose conversion (Dart).** New `app/lib/features/capture/domain/pose_conversion.dart`:
- `Quat` value type (`w,x,y,z`), `Mat3` helpers (or `List<double>` row-major) — no new package.
- `Quat logPoseFromArkit(Quat q)` → identity.
- `Quat logPoseFromCoreMotion(Quat deviceAttitude)` → `W · R(q) · M` where `M` (camera axes in device frame, columns) = `[[0,1,0],[-1,0,0],[0,0,1]]` and `W` (CoreMotion Z-up world → log Y-up world) = `[[1,0,0],[0,0,1],[0,-1,0]]`. `R(q)` is the device-to-reference rotation. A single constant `kCoreMotionQuatIsDeviceToReference = true` documents the assumption; M5 step 1 checks it on device (yaw increases turning right, pitch increases tilting up) and flips to the conjugate if not.
- `(double yawDeg, double pitchDeg) yawPitchFromLogPose(Quat q)`: forward `f = −R(q)[:,2]`; `yaw = atan2(f.x, −f.z)`, `pitch = asin(f.y)` (degrees). Matches backend `yaw_pitch_from_rotation` after `arkit_to_cv`.
Tests `app/test/pose_conversion_test.dart` (hand-checked 2026-12-15):
- ARKit: identity → (yaw 0, pitch 0); `axisAngle(+y, −90°)` → yaw +90; `axisAngle(+x, +30°)` → pitch +30.
- CoreMotion (`R(q)` = device-to-reference): `Rx(90°)` (portrait upright, back camera at the horizon) → (0, 0); `Rx(120°)` → pitch +30; `Rz(−90°)·Rx(90°)` → yaw +90; identity (phone flat, screen up) → pitch −90.

**M1 — Plugin package `app/packages/pano_capture/`.** Files: `pubspec.yaml` (iOS `pluginClass: PanoCapturePlugin`; dev deps `pigeon: ^26.3.4`, `flutter_test`, `flutter_lints`), `pigeons/messages.dart`, generated `lib/src/messages.g.dart` + `ios/Classes/Messages.g.swift`, facade `lib/pano_capture.dart`, `ios/pano_capture.podspec` (`s.platform = :ios, '15.0'`, `s.frameworks = 'ARKit', 'AVFoundation', 'CoreMotion', 'CoreImage'`), `test/pano_capture_test.dart`. Add `pano_capture: path: packages/pano_capture` and `archive` (constraint matching the lock) to `app/pubspec.yaml`.

Pigeon definitions (exact):

    enum PoseFrameMsg { arkitCamera, coremotionDevice }
    enum PoseSourceMsg { arkit, coremotion }
    enum LensMsg { wide, ultraWide }
    class DeviceMsg { String platform; String model; String osVersion; String appVersion; }   // added 2026-12-16
    class CapabilityMsg { bool arkitHighRes; bool ultraWideAvailable; bool motionAvailable; String? reason; DeviceMsg device; }
    class SessionConfigMsg { PoseSourceMsg poseSource; LensMsg lens; String outputDir; }
    class IntrinsicsMsg { double fx; double fy; double cx; double cy; int width; int height; }
    class PoseMsg { double qw; double qx; double qy; double qz; double? px; double? py; double? pz;
                    PoseFrameMsg frame; String trackingQuality; double timestampS; }
    class FrameMsg { int index; String filePath; IntrinsicsMsg intrinsics; PoseMsg pose;
                     double? exposureDurationS; double? iso; bool exposureLocked;
                     List<double>? wbGainsRgb; bool wbLocked; }
    @HostApi() abstract class PanoCaptureHostApi {
      CapabilityMsg checkCapability();
      @async IntrinsicsMsg startSession(SessionConfigMsg config);   // intrinsics of the frames captureFrame will return
      @async void lockExposureAndWhiteBalance();
      @async FrameMsg captureFrame(int index);                        // writes <outputDir>/frames/%04d.jpg
      @async void stopSession();
    }
    @EventChannelApi() abstract class PanoCaptureEventApi { PoseMsg poseUpdates(); }   // ≤ 30 Hz

`trackingQuality` ∈ `good | limited | unavailable`. Errors are `PlatformException` codes `unsupported`, `permission_denied`, `session_not_running`, `capture_failed`; the facade `PanoCapture` (constructor takes an optional `PanoCaptureHostApi` and an optional pose `Stream<PoseMsg>` for tests) rethrows them as `PanoCaptureException(code, message)`. Facade methods: `capability()`, `start(config)`, `lock()`, `capture(index)`, `stop()`, getter `poses`.

**M2 — Swift.** `ios/Classes/PanoCapturePlugin.swift` (registers both APIs, owns one `CaptureSource?`), `CaptureSource.swift` (protocol: `start`, `lock`, `capture(index:)`, `stop`, `onPose`), `ArkitCaptureSource.swift` (`@available(iOS 16, *)`), `MotionUltraWideCaptureSource.swift`, `FrameWriter.swift` (CVPixelBuffer/`Data` → `frames/%04d.jpg`, JPEG quality 0.92, creates the folder).
- Mode A: `ARWorldTrackingConfiguration`, `worldAlignment = .gravity`, `videoFormat = recommendedVideoFormatForHighResolutionFrameCapturing ?? default`. Capture: `session.captureHighResolutionFrame` → `frame.capturedImage`; intrinsics `frame.camera.intrinsics` (fx `[0][0]`, fy `[1][1]`, cx `[2][0]`, cy `[2][1]`) with `frame.camera.imageResolution`; pose `frame.camera.transform` (rotation → quaternion, translation → position), `frame = arkitCamera`; tracking `.normal → good`, `.limited → limited`, `.notAvailable → unavailable`; exposure `frame.camera.exposureDuration`; ISO and WB gains from `configurableCaptureDeviceForPrimaryCamera`. Lock: that device, `exposureMode = .locked`, `setWhiteBalanceModeLocked(with: deviceWhiteBalanceGains)`. Pose stream from `session(_:didUpdate:)`, throttled to 30 Hz. `startSession` returns the streaming frame's intrinsics at the streaming resolution (same field of view; see Decision Log); each `FrameMsg` carries intrinsics scaled to the stored image.
- Mode B: `AVCaptureSession` (`.photo`), `.builtInUltraWideCamera` (else `unsupported`), `AVCapturePhotoOutput` JPEG; connection rotation as in the Decision Log; intrinsics `fx = fy = (W/2)/tan(fov/2)` with `fov = geometricDistortionCorrectedVideoFieldOfView` when distortion correction is on (default), else `videoFieldOfView`, `cx = W/2`, `cy = H/2`, `W×H` = size of `cgImageRepresentation()` (a frame that is not landscape fails); `maxPhotoDimensions` is set after `commitConfiguration` (the `.photo` preset applies there); pose = the `CMDeviceMotion.attitude.quaternion` sample (60 Hz, `.xArbitraryZVertical`) closest to `photo.timestamp`, `frame = coremotionDevice`, `trackingQuality = good` (≤ 50 ms gap) or `limited`; exposure/ISO from the photo EXIF, falling back to the device; WB gains from the device. `capturePhoto` needs an active connection (else `capture_failed`).
- Both: `checkCapability` (ARKit `ARWorldTrackingConfiguration.isSupported` and iOS ≥ 16 → `arkitHighRes`; ultra-wide device exists; `CMMotionManager.isDeviceMotionAvailable`), camera permission request in `startSession` (`permission_denied` when refused).

**M3 — Capture lab.** `app/lib/features/capture/presentation/capture_lab_screen.dart` + `capture_lab_controller.dart` (Riverpod `Notifier`), `app/lib/features/capture/data/capture_log_writer.dart` (`Future<File> writeSessionJson(CaptureLog, Directory)`, `Future<File> zipSession(Directory)` with `archive`), `Env.captureLab` (`CAPTURE_LAB`, default `false`) in `core/env.dart`, route `/capture-lab` in `core/router.dart` and a Settings tile, both shown only when `kDebugMode || Env.captureLab`.
Screen flow: pick mode (disabled with reason from `capability()`), Start → `start()` returns intrinsics → portrait `CameraProfile(hFovDeg: 2·atan(H/2/fy), vFovDeg: 2·atan(W/2/fx), name: 'lab-a'|'lab-b')` → `CaptureTargetPlanner().createPlan(profile)` + nadir target `(0, −90)` → shows "Target k/N yaw/pitch", "You yaw/pitch (Δ)", tracking quality, buttons Lock (once), Capture, Skip, Finish & share. Finish writes `session.json` (mode `arkit_main` or `motion_ultrawide`; `tripod_reference` via a toggle), zips, and opens the share sheet (`share_plus`, injectable for tests).
Test `app/test/capture_lab_test.dart` with a fake `PanoCapture`: start → capture 3 frames → Finish → the written `session.json` parses, has 3 frames with targets 0..2, `mode = "arkit_main"`, and the share callback got the zip path.

**M4 — Docs.** `docs/references/native-plugins.md` (pano_capture section: API, modes, device-only), `docs/generated/feature-map.md` (capture lab, plugin, new tests), root `../docs/VERIFICATION_LOG.md` (gate table).

**M5 — Device gate (human, physical iPhones).**
1. Pose sanity (10 s): in each mode, turn right → yaw rises; tilt up → pitch rises. Fix `kCoreMotionQuatIsDeviceToReference` if mode B fails.
2. Three rooms (small bedroom, living room, bathroom). Per room: mode A handheld, mode B handheld, mode A on tripod + nodal slider. AirDrop each zip.
3. On the Mac: `cd 360ghar-backend && uv run python scripts/replay_capture.py <zip> --out <dir>`.
4. Table per capture: mode, frames, `capture_duration_s`, `tracking_good_fraction`, `pose_correction_deg.mean/max`, `main_component_fraction`, `overlap_diff_gray`, `seam_residual_px_at_8192.mean/p95`, isolated, coverage.
5. Starting targets: pose correction mean < 1°; tracking good ≥ 95 % (A); median time ≤ 90 s (A) / ≤ 50 s (B); `main_component_fraction` ≥ 0.9. Default mode = lower `overlap_diff_gray` in most rooms (compare within a room only; the tripod capture of the same room is the floor). If the other mode's overlap difference is within 20 % and its median time is ≤ 2/3, pick the faster one. Seam residual is a secondary check. Record in the Decision Log.

## Concrete Steps

Working directory `360-tours/mobile` unless stated.

    cd app/packages/pano_capture && flutter pub get && dart run pigeon --input pigeons/messages.dart
    cd app && flutter pub get && flutter analyze && flutter test
    cd app/packages/pano_capture && flutter test
    cd app && flutter build ios --simulator --debug
    ./scripts/check_docs_harness.sh && dart run scripts/check_architecture.dart

Commit after each milestone (`feat(mobile): …`, `docs(mobile): …`), on the current branch.

## Validation and Acceptance

- `flutter analyze` clean; `flutter test` all green in `app/` and in `app/packages/pano_capture/`.
- `capture_log_test.dart` proves byte parity with the golden; the backend proves the same from its side (backend plan Task 1).
- `flutter build ios --simulator --debug` compiles the Swift (ARKit does not run in the simulator; the plugin reports `arkitHighRes = false` there).
- Harness scripts pass.
- Gate: M5 table filled, default mode chosen.

## Idempotence and Recovery

Pigeon generation is re-runnable; regenerate after any change to `pigeons/messages.dart` and commit both outputs. The capture lab writes each session to a new folder under the app's temporary directory; a failed session leaves only that folder. Nothing here touches the backend API or user data.

## Artifacts and Notes

Spike (2026-12-15, backend venv, OpenCV 5.0.0; 25 frames 480×640, f = 470; jitter 1°, drift 2°):

    00101 living: seed mean 0.769° max 1.734° → final mean 0.126° max 0.573° (isolated 11, 12)
    00102 living: seed mean 0.769° max 1.734° → final mean 0.152° max 0.573° (isolated 12, 13, 14)
    00103 living: seed mean 0.769° max 1.734° → final mean 0.137° max 0.739° (isolated 10–14)
    00102 + 5° outliers on 3, 20: both isolated, keep seed pose

Seed-set evaluation (2026-12-16, OpenCV 5.0.0, deterministic alignment, first 20 seed panoramas in sorted order, default noise jitter 1° + drift 2°, replay at 2048 px wide; `uv run python scripts/eval_capture_stitch.py --limit 20 --camera <main|ultrawide> --out <dir>` in `360ghar-backend`):

    camera     frames  failed  truth mean (median / max)  max_main (median / worst)  main-comp fraction (median)  coverage (median / min)  overlap diff (median / max)  seam mean / worst p95 (px @8192)  median s
    main       25      0       0.122° / 0.320°            0.063° / 0.206°            0.82                         1.0 / 0.9993             3.28 / 5.47                  0.60 / 2.53                       1.9
    ultrawide  19      0       0.050° / 0.067°            0.071° / 0.189°            1.0                          1.0 / 0.9997             2.35 / 3.41                  1.64 / 6.52                       3.4

    worst 3 by truth mean, main:      00102 bathroom 0.320° (components 10+8), 00102 master bedroom 0.267° (13+5), 00104 bathroom 0.223° (16+5)
    worst 3 by truth mean, ultrawide: 00102 living room 0.067°, 00102 bathroom 0.065°, 00101 bathroom 0.057° (all one component)

Full-size mode-A smoke (2026-12-16, local): 25 frames of 4032×3024 (fx 2843.5, cx 2016.25, cy 1511.75 as in the contract golden), 90° roll (portrait hold), rendered from an 8192 px procedural panorama, replayed at 8192 px wide with `replay_capture`: 14.5 s (align 6.5 s, compose 7.4 s), peak RSS 4.5 GB, one component of 25, coverage 0.9999, truth mean 0.005° / max_main 0.010°, seam residual 0.31 px. A worker for M1.3 needs at least 6 GB of memory per job at this frame size.

End-to-end lab check (2026-12-16, local): synthetic `00101` kids bedroom (main camera, portrait, 33 frames) → Capture lab controller with a fake plugin → zip → `replay_capture --width 2048`. Every report field except `mode` equals the replay of the source folder (components [29, 1, 1, 1, 1], pose correction 0.7456° / 1.5853°, seam residual 0.7197 / 2.2927 px, overlap diff 2.943). Table in the root `docs/VERIFICATION_LOG.md`.

Seam residual is in pixels of an 8192 px wide equirect. One frame pixel is about 2.8 px there for the main lens (f = 470) and about 5.2 px for the ultra-wide (f = 250), so the ultra-wide residual is the larger number at the same keypoint noise.

## Interfaces and Dependencies

- `package:pano_capture/pano_capture.dart`: `PanoCapture`, `PanoCaptureException`, and the Pigeon message types above.
- `features/capture/domain/capture_log.dart`: `encodeCaptureLog(CaptureLog) → String`.
- `features/capture/domain/pose_conversion.dart`: `logPoseFromArkit`, `logPoseFromCoreMotion`, `yawPitchFromLogPose`.
- New dependencies: `archive` (direct), `pigeon ^26.3.4` (dev, plugin only).
