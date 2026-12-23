# Reference: native plugins

Path packages under `app/packages/`.

## lidar_scanner

- iOS plugin wrapping Apple **RoomPlan** (USDZ + parametric JSON + measurements) and RealityKit photogrammetry (iOS 17+).
- Dart API: `app/packages/lidar_scanner/lib/lidar_scanner.dart`
- Native: `ios/Classes/LidarScannerPlugin.swift`
- UI entry: `app/lib/features/lidar/presentation/lidar_scan_screen.dart`
- Requires physical LiDAR-capable iPhone; degrade gracefully otherwise.

## insta360_capture

- iOS plugin for Insta360 camera discovery and panorama capture.
- Dart API: `app/packages/insta360_capture/lib/insta360_capture.dart`
- Native: `ios/Classes/Insta360CapturePlugin.swift`
- Full README: `app/packages/insta360_capture/README.md`

### What works without the NDA SDK

- `isSdkLinked()` checks for an installed provider
- `discoverCameras()` via WiFi SSID heuristics + TCP probe `192.168.42.1:6666`

### What throws until SDK is linked

- `connect()`, `capturePanorama()` → `SDK_NOT_LINKED` / `Insta360NotLinkedException`

### Linkage

- Official `INSCameraSDK` is NDA-gated — **never commit the framework**.
- Inject an Insta360CameraProvider in the licensed application target. Bundling a framework alone never reports readiness.
- Entitlements: local network, wifi-info as documented in plugin README.

## pano_capture

- iOS and Android plugin for pose-tagged stills and a live camera preview. Pigeon 26.3.4 reads `app/packages/pano_capture/pigeons/messages.dart` and generates `lib/src/messages.g.dart`, `ios/Classes/Messages.g.swift` and `android/src/main/kotlin/com/tours360/pano_capture/Messages.g.kt`. Commit all three files. Regenerate with `cd app/packages/pano_capture && dart run pigeon --input pigeons/messages.dart`, and do not run `dart format` on the generated files.
- Dart API: `PanoCapture` (`capability`, `readMapAnchor`, `start`, `lock({antibanding50Hz = true})`, `capture(index, {previewLongSide = 0})`, `stop`, `poses`), `PanoCapturePreview` and `kPanoCapturePreviewViewType` in `app/packages/pano_capture/lib/pano_capture.dart`. Platform errors become `PanoCaptureException` with code `unsupported`, `permission_denied`, `session_not_running` or `capture_failed`.
- App providers: `panoCaptureProvider` and `captureCapabilityProvider` in `app/lib/features/capture/data/pano_capture_provider.dart`. `captureCapabilityProvider` is null outside iOS and Android (`defaultTargetPlatform`) and when `checkCapability` fails; it never throws. `CapabilityMsg.reason` is one joined English string: the guided flow sends it to `debugPrint` only and never shows it; only the Capture lab (an English dev tool) shows it.
- Modes:
  - **A**: `poseSource: arkit`, `lens: wide`. ARKit world tracking (gravity) and `captureHighResolutionFrame`; iOS 16+. Poses are `ARCamera.transform`, already in the capture log convention.
  - **B**: `poseSource: coremotion`, `lens: ultraWide`. AVFoundation ultra-wide stills and the CoreMotion attitude (`.xArbitraryZVertical`) closest to the shutter time. Poses are raw device attitudes; `features/capture/data/pano_frame_mapping.dart` converts them (`pose_conversion.dart`).
  - **B on Android** uses `gameRotationVector` and `ultraWide`. The native session needs API 30 or later, a back camera with zoom below 1, a known active physical lens, a realtime clock, a 90° or 270° sensor and a game rotation vector. Camera capability queries run on a worker thread.
  - Other combinations return `unsupported`.
- Before camera startup, `MapAnchorReader.kt` and `MapAnchorReader.swift` read an optional location and then one north attitude within a shared three-second budget. Stop, replacement and detach cancel the read. Android uses GPS with a network fallback, `GeomagneticField` and `TYPE_ROTATION_VECTOR`. iOS uses CoreLocation and the shared CoreMotion manager. Magnetic iOS readings are converted from north/west/up to east/north/up. A magnetic attitude without declination cannot supply a true heading. `attitudeTimestampS` uses the camera pose clock, independent of location time. The Dart side validates the first stable poses.
- Android runs CameraX 1.6.2 with Camera2 metadata. `CameraSession.kt` requests the largest available 4:3 JPEG. The startup result and each exposure must confirm the minimum zoom and widest physical lens. `CameraProfile.kt` scales the physical calibration to the stored grid or calculates K from the sensor size and focal length. `PoseSource.kt` keeps three seconds of readings. `CameraMath.kt` interpolates at the matched camera timestamp and rejects gaps over 60 ms. `ExposureLock.kt` requests focus, AE and AWB locks and 50 Hz antibanding where available. It reports the camera result.
- The Dart pose mapper reads `sensorOrientationDeg` with each Android
  calibration and converts the raw game rotation vector to capture log
  v1 axes. The upload loader rotates the logged quaternion and position
  into the app yaw frame. It uses `readMapAnchor` results only if the
  optional fix or heading passed the session checks. The camera plugin
  has no network client. Android main-lens capture and a distortion
  field require future log contract work.
- Android uses `AndroidView` and CameraX `PreviewView` with a centre crop. The platform view can attach after startup. A temporary surface receives frames until it attaches. `FrameWriter.kt` checks the JPEG grid and EXIF orientation, keeps the sensor pixels and writes a scaled preview on a worker. Run `./gradlew :pano_capture:testDebugUnitTest` in `app/android` for JVM tests. Preview alignment, lens changes, shutter timing and image quality on a phone remain NOT-RUN.
- iOS native code writes `<outputDir>/frames/%04d.jpg` (JPEG 0.92, sensor-native grid, EXIF orientation 1) and returns typed metadata; Dart writes `session.json` (capture log v1, `docs/capture-log-v1.md` at the repo root). `checkCapability` also returns the device fields of the log.
- iOS previews: when `previewLongSide` > 0, `captureFrame` also writes `<outputDir>/preview/%04d.jpg` (Lanczos downscale to that long side, never an upscale; JPEG 0.85; same sensor-native grid, no orientation tag) and fills `FrameMsg.previewPath`, `previewWidth`, `previewHeight` with the size of the file. Scale K by `previewWidth / intrinsics.width` to use it on the preview. When the preview write fails, the frame file is deleted and the call fails with `capture_failed`. Dart reads only previews; it never decodes a 12 MP frame.
- iOS live preview: the platform view `pano_capture/preview` (`PreviewViewFactory.swift`; Dart `PanoCapturePreview`, a `UiKitView` on iOS). Mode A shows an `ARSCNView` on the source's own `ARSession`; mode B shows an `AVCaptureVideoPreviewLayer` on the source's `AVCaptureSession`. Both use aspect fill; mode B turns only the preview connection to portrait, and the photo connection stays sensor-native. The plugin keeps a weak reference to the last host view: a new host attaches when a session runs, a started session attaches when a host exists, and `stopSession` or the disposal of the current host detaches. The view is black before a session starts and after it stops.
- Lock: `lockExposureAndWhiteBalance(LockConfigMsg)` returns `LockResultMsg` (`exposureLocked`, `whiteBalanceLocked`, `focusLocked`, `antibanding50Hz`, `exposureDurationS`, `iso`, `note`). A stop during a mode A lock gives `session_not_running`; the stop restores the auto settings on the lock's queue, after the lock.
- Start and stop: a `startSession` that a stop or a newer start overtakes fails with `capture_failed` ("session stopped"); it never reports success for a source that is no longer the session. A newer start stops the source it replaces, also when both starts waited for the permission prompt.
- 50 Hz antibanding: iOS has no public antibanding frequency setting. With `antibanding50Hz`, the lock snaps the exposure duration to a whole multiple of 10 ms (the flicker period of 50 Hz mains light): `d' = max(10 ms, round(d / 10 ms) · 10 ms)`, rounded down instead when `d'` is longer than `activeVideoMaxFrameDuration` (a custom exposure longer than the frame can lower the frame rate). ISO is scaled to keep the brightness (`ISO' = ISO · d / d'`), and the device goes to `.custom` exposure; the lock waits at most 0.5 s for the camera to apply it. When `custom` is not supported, or `d'` or `ISO'` is outside the active format's ranges, the plugin locks the current values, `antibanding50Hz` is false, and `note` says why. On iOS 27+ `note` also says whether `supportedExposureSignals` contains `flicker` (an auto-exposure input that can move the aperture, not a 50/60 Hz choice); the plugin never sets `enabledExposureSignals`. `exposureDurationS` and `iso` are the snapped targets when the snap applied. The result on real hardware is NOT-RUN.
- Mode B photo settings: once exposure is locked, photos use `photoQualityPrioritization = .speed`. AVFoundation documents that `.balanced` may override the locked ISO and duration in a dark scene (multi-image fusion); `.speed` keeps them, and also turns off image stabilization. Before the lock, photos use `.balanced`.
- Native files: `ios/Classes/PanoCapturePlugin.swift`, `CaptureSource.swift`, `ArkitCaptureSource.swift`, `MotionUltraWideCaptureSource.swift`, `FrameWriter.swift`, `DeviceSettings.swift` (`AntibandingSnap`, `lockCurrentSettings(antibanding50Hz:)`), `PreviewViewFactory.swift`.
- UI entry: the guided capture flow at `/capture` on iOS and Android (`CaptureEntryScreen` → `GuidedCaptureScreen`; ExecPlan `docs/exec-plans/active/ws1-m1-1-capture-ux.md`; spec `docs/product-specs/capture-and-stitch.md`). It uses the preview view, the lock result (the status line keys on `exposureLocked` and `antibanding50Hz`, never on `note`), the previews (`previewLongSideFor(K)`, 960–2048 px) and the poses. It runs only when `captureCapabilityProvider` is not null and at least one mode can run (`modeBlocksOf`). Also the Capture lab (`/capture-lab`, debug builds or `--dart-define=CAPTURE_LAB=true`; it shows the lock result).
- Device-only: ARKit and the cameras do not run in the simulator. Tests use the shared fake `app/test/support/fake_pano_capture.dart` (`FakePanoHostApi`, `FakePoseFeed`, `fakePanoCapture`). `flutter build ios --simulator --debug` and `flutter build ios --debug --no-codesign` check that the Swift compiles. Real-device behaviour (preview, lock, snap, previews) is NOT-RUN; the default-mode decision is the M5 gate in `docs/exec-plans/active/ws1-m1-0-capture-spike.md`.

## Rule

App feature code talks only to the Dart package APIs, never to private native symbols.

## World capture

WalkthroughRecorder uses an inline camera preview, ARKit world tracking and
an AVAssetWriter silent MP4. Capture requires a separate opt-in. Verify the
sidecar against video timestamps on hardware and test interruption, cancel,
short tracking loss, storage exhaustion and retry before enabling release.
ARCore is optional. ARCORE_ALLOWLIST is empty by default. On an allowed
Android model the Settings check runs a short session with camera permission,
measures tracking stability and rotation and leaves Quick available.
This diagnostic does not enable positional stitching.

The Android walkthrough uses the same in-session startup gate before
recording. Set ARCORE_ALLOWLIST to a comma-separated list of exact
manufacturer:model pairs only after validation. Verify tracking for three
seconds, 30 frames and 45° with at most 10 cm drift. Loss of tracking
during a walk aborts. The recorder gives a grayscale framing preview, uses
MediaCodec for silent color H.264 and timestamps poses from the same frames.
Never upload an ARCore dataset. Test camera contention, cancellation, app
pause, model allowlist changes, encoder compatibility, frame timing and
orientation on each eligible device. Guided stills continue to use Quick.

## LiDAR capture and import

An owner must grant capture consent before each scan. A new account gets a
new screen with no measurements, results or consent. Sharing the local USDZ
through the system sheet and choosing a private cloud build are separate
actions. Cloud processing requires a second consent on the import screen.

RoomPlan capability alone does not prove a scan can be converted. Some exports
have measurements but omit floor outlines or links between openings and walls.
The app checks the actual JSON, projects floor corners into the horizontal
plane and rejects missing or degenerate geometry before offering a build.
A failed preflight keeps the USDZ export available and asks for a new scan.
The file is checked again before submission. The server checks the final
geometry, including polygon intersections and opening bounds. Validate a
real export on each supported iOS version before releasing this workflow.

## Walkthrough safeguards

Both recorders enable Finish only after two seconds, at least three accepted
poses and 10 cm of displacement from the first recorded position. This
minimum motion check runs after calibration and is separate from the ARCore
drift limit. The worker still needs sharp images and overlapping views.
Keep walking slowly. A short clip or a stationary rotation cannot establish
a useful trajectory. The mobile preflight rechecks the samples before upload.

An iOS session has a random local token. A change of owner or leaving the
capture screen cancels only the matching camera session. A failed local
import leaves a valid recording available for retry while its owner remains
on the screen. A successful import, explicit discard, account change or
leaving the screen removes the temporary recording. Input files selected
through the system picker are never deleted by this workflow.

### Before a tracked build

Walk several steps while turning gently. Keep nearby objects in overlapping
views. Blank walls and straight motion can prevent camera calibration even
when recording succeeds. The app rejects tracked phone clips with fewer
than four poses (six distinct pairs are required), a position box diagonal
under 25 cm, or a rotation box too small for a 5° turn. The bounds consider
every measured pose, including frames the encoder or worker might drop.
Passing this conservative check does not guarantee reconstruction.
Untracked MP4 and MOV imports do not use these checks.

A clip blocked by the motion check stays on this screen for the recording
owner. Export requires an explicit tap and opens the system share sheet
with the unredacted silent MP4 only. No camera track is shared. Discard
and record again to try another walk. Verify local export on iPhone, iPad
and allowlisted Android hardware before enabling release.

### iPhone walkthrough timing

The ARKit shortcut in the empty library opens the consent screen. A tap on
record starts the native recorder after permission checks. The camera
preview can rotate independently. The silent H.264 track uses the raw
ARFrame pixel orientation and the camera-to-world transform from that same
frame. WalkthroughRecorder timestamps accepted frames relative to the
first one at a 60,000 Hz timescale. It appends each pose after the image
append succeeds. Limited tracking and writer backpressure leave real
time gaps. An interrupted AR session ends the recording.

Before release, check a low-light recording with dropped frames on physical
hardware. Compare decoded presentation timestamps against the submitted
poses, confirm no display rotation metadata, and test interruption and
account change. A synthetic video test cannot validate AVAssetWriter output.

### Phone video from Files

For an existing iPhone video, choose **Share → Save to Files** in Photos.
In My Assets, select **Create a private model → Phone video**, enter the
duration in seconds and read the consent notice before choosing the file.
Round a fractional duration up to avoid understating the clip length.
The system document picker accepts MOV and MP4 (2–600 seconds, up to 4 GiB).
The private upload contains the original file including any audio or
metadata. No additional Photos permission is needed. An imported clip has
no measured camera track. Reconstruction and metric dimensions are not
guaranteed. For measured camera poses, select **Record an ARKit walkthrough**
and record in the app.

Use real device checks for iCloud download, free space during copying,
portrait orientation and the codecs in the intended release. The file
extension alone cannot establish that a video is decodable.
