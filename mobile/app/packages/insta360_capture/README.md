# insta360_capture

Flutter plugin (iOS) for connecting to Insta360 cameras and triggering 360°
panorama captures from the Tours360 app.

The channel exposes the following operations.

- `isSdkLinked()` — checks for an installed provider.
- `discoverCameras()` — detects a camera without the SDK: checks whether the
  phone's current WiFi SSID matches the Insta360 hotspot naming pattern
  (`X3…` / `X4…` / `X5…` / `ONE…` / `Insta360…`, via `NEHotspotNetwork`), and
  falls back to a 1-second TCP reachability probe of the camera's documented
  control endpoint `192.168.42.1:6666`.
- `connect()` / `capturePanorama()` — throw `SDK_NOT_LINKED`
  (surfaced Dart-side as `Insta360NotLinkedException`) until a provider is installed.

## Obtaining INSCameraSDK

The official iOS SDK is NDA-gated and cannot be vendored in this repo.

1. Go to <https://developer.insta360.com> and create a developer account.
2. Apply for **SDK access** (choose the mobile/iOS "Camera SDK"). You describe
   your app and use case; Insta360 reviews and emails approval — typically a
   few business days.
3. Once approved, download the iOS package from the developer console. It
   contains `INSCameraSDK.framework` (and usually `INSCoreMedia.framework`)
   plus headers and sample code.

## Linking the framework

1. Drop both frameworks into the app:
   `app/ios/Frameworks/INSCameraSDK.framework` and
   `app/ios/Frameworks/INSCoreMedia.framework`.
2. In Xcode (`app/ios/Runner.xcworkspace`), select the **Runner** target →
   *General* → *Frameworks, Libraries, and Embedded Content* → add both,
   set **Embed & Sign**.
3. Add to `Runner`'s Info.plist if the SDK docs require it:
   `NSLocalNetworkUsageDescription` (already added by this repo) and the
   `com.apple.developer.networking.wifi-info` entitlement so
   `NEHotspotNetwork.fetchCurrent` can read the SSID.
4. Implement `Insta360CameraProvider` in the licensed app target. Set
   `Insta360CapturePlugin.provider` on the main thread before the first use.
   Return each Flutter result once on the main queue. Discover returns a list
   of dictionaries with id, name and model. Connect returns nil only after
   readiness. Capture returns a local JPEG path after download. Return a
   FlutterError on timeout, disconnect or failure. Keep all SDK code,
   binaries and camera credentials out of this repository.
