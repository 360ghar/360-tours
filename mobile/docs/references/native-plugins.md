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

- `isSdkLinked()` runtime detection
- `discoverCameras()` via WiFi SSID heuristics + TCP probe `192.168.42.1:6666`

### What throws until SDK is linked

- `connect()`, `capturePanorama()` → `SDK_NOT_LINKED` / `Insta360NotLinkedException`

### Linkage

- Official `INSCameraSDK` is NDA-gated — **never commit the framework**.
- Three `// SDK LINKAGE POINT` comments in the Swift plugin document exact swap-ins.
- Entitlements: local network, wifi-info as documented in plugin README.

## pano_capture

- iOS plugin for pose-tagged stills (tours v2 WS1 M1.0). Pigeon API: definitions in `app/packages/pano_capture/pigeons/messages.dart`; generated `lib/src/messages.g.dart` and `ios/Classes/Messages.g.swift` are committed. Regenerate with `cd app/packages/pano_capture && dart run pigeon --input pigeons/messages.dart`, and do not run `dart format` on the generated files.
- Dart API: `PanoCapture` (`capability`, `start`, `lock`, `capture`, `stop`, `poses`) in `app/packages/pano_capture/lib/pano_capture.dart`. Platform errors become `PanoCaptureException` with code `unsupported`, `permission_denied`, `session_not_running` or `capture_failed`.
- Modes:
  - **A**: `poseSource: arkit`, `lens: wide`. ARKit world tracking (gravity) and `captureHighResolutionFrame`; iOS 16+. Poses are `ARCamera.transform`, already in the capture log convention.
  - **B**: `poseSource: coremotion`, `lens: ultraWide`. AVFoundation ultra-wide stills and the CoreMotion attitude (`.xArbitraryZVertical`) closest to the shutter time. Poses are raw device attitudes; `features/capture/data/pano_frame_mapping.dart` converts them (`pose_conversion.dart`).
  - Other combinations return `unsupported`.
- Native code writes `<outputDir>/frames/%04d.jpg` (JPEG 0.92, sensor-native grid, EXIF orientation 1) and returns typed metadata; Dart writes `session.json` (capture log v1, `docs/capture-log-v1.md` at the repo root). `checkCapability` also returns the device fields of the log.
- Native files: `ios/Classes/PanoCapturePlugin.swift`, `CaptureSource.swift`, `ArkitCaptureSource.swift`, `MotionUltraWideCaptureSource.swift`, `FrameWriter.swift`, `DeviceSettings.swift`.
- UI entry: the Capture lab (`/capture-lab`, debug builds or `--dart-define=CAPTURE_LAB=true`).
- Device-only: ARKit and the cameras do not run in the simulator. Tests inject a fake `PanoCaptureHostApi` and pose stream. `flutter build ios --simulator --debug` checks that the Swift compiles. Real-device behaviour is the M5 gate in `docs/exec-plans/active/ws1-m1-0-capture-spike.md`.

## Rule

App feature code talks only to the Dart package APIs, never to private native symbols.
