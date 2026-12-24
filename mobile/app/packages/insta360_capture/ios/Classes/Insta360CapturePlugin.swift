import Flutter
import UIKit
import Network

#if canImport(NetworkExtension)
import NetworkExtension
#endif

/// Implement in the licensed application target. Resolve once on the main queue.
/// Connection completes only after the camera reports ready. Capture returns
/// the path to an app-private, fully downloaded equirectangular JPEG.
public protocol Insta360CameraProvider: AnyObject {
  func discover(result: @escaping FlutterResult)
  func connect(cameraId: String, result: @escaping FlutterResult)
  func capturePanorama(result: @escaping FlutterResult)
}

public class Insta360CapturePlugin: NSObject, FlutterPlugin {
  public static var provider: Insta360CameraProvider?

  /// The documented fixed IP + control port of an Insta360 camera hotspot.
  private static let cameraHost = "192.168.42.1"
  private static let cameraPort: UInt16 = 6666

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "tours360/insta360", binaryMessenger: registrar.messenger())
    let instance = Insta360CapturePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isSdkLinked":
      result(Self.provider != nil)
    case "discoverCameras":
      discoverCameras(result: result)
    case "connect":
      let args = call.arguments as? [String: Any]
      guard let provider = Self.provider else { return result(Self.sdkNotLinkedError()) }
      provider.connect(cameraId: args?["cameraId"] as? String ?? "", result: result)
    case "capturePanorama":
      guard let provider = Self.provider else { return result(Self.sdkNotLinkedError()) }
      provider.capturePanorama(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func sdkNotLinkedError() -> FlutterError {
    FlutterError(code: "SDK_NOT_LINKED",
      message: "This build has no licensed Insta360 camera provider.",
      details: nil)
  }

  private func discoverCameras(result: @escaping FlutterResult) {
    if let provider = Self.provider {
      provider.discover(result: result)
      return
    }

    // No SDK: detect the camera over WiFi.
    // 1) Preferred: current SSID matches the Insta360 hotspot naming pattern.
    //    Requires the "Access WiFi Information" entitlement + location
    //    permission; when unavailable fetchCurrent returns nil and we fall
    //    back to the TCP probe.
    if #available(iOS 14.0, *) {
      NEHotspotNetwork.fetchCurrent { [weak self] network in
        if let ssid = network?.ssid, Self.looksLikeInsta360(ssid: ssid) {
          DispatchQueue.main.async {
            result([[
              "id": Self.cameraHost,
              "name": ssid,
              "model": Self.modelHint(fromSsid: ssid),
            ]])
          }
        } else {
          self?.probeCamera(result: result)
        }
      }
    } else {
      probeCamera(result: result)
    }
  }

  private static func looksLikeInsta360(ssid: String) -> Bool {
    let s = ssid.uppercased()
    return s.hasPrefix("X3") || s.hasPrefix("X4") || s.hasPrefix("X5")
      || s.hasPrefix("ONE") || s.hasPrefix("INSTA360")
  }

  private static func modelHint(fromSsid ssid: String) -> String {
    let s = ssid.uppercased()
    if s.hasPrefix("X5") { return "Insta360 X5" }
    if s.hasPrefix("X4") { return "Insta360 X4" }
    if s.hasPrefix("X3") { return "Insta360 X3" }
    if s.hasPrefix("ONE") { return "Insta360 ONE series" }
    return "Insta360"
  }

  /// 2) Fallback: 1-second TCP reachability probe of the camera's documented
  /// control endpoint 192.168.42.1:6666 using Network.framework.
  private func probeCamera(result: @escaping FlutterResult) {
    let connection = NWConnection(
      host: NWEndpoint.Host(Self.cameraHost),
      port: NWEndpoint.Port(rawValue: Self.cameraPort)!,
      using: .tcp)

    var finished = false
    let finish: ([[String: String]]) -> Void = { cameras in
      DispatchQueue.main.async {
        guard !finished else { return }
        finished = true
        connection.cancel()
        result(cameras)
      }
    }

    connection.stateUpdateHandler = { state in
      switch state {
      case .ready:
        finish([[
          "id": Self.cameraHost,
          "name": "Insta360 (WiFi)",
          "model": "detected",
        ]])
      case .failed, .cancelled:
        finish([])
      default:
        break
      }
    }
    connection.start(queue: .global(qos: .userInitiated))
    DispatchQueue.global().asyncAfter(deadline: .now() + 1.0) {
      finish([])
    }
  }

}
