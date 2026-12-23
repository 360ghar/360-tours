import ARKit
import AVFoundation
import CoreMotion
import Flutter
import UIKit

/// Flutter entry point: registers the Pigeon host API, the pose event
/// channel and the preview platform view, and owns at most one running
/// `CaptureSource`. All replies to Dart, and all preview calls, happen on
/// the main thread.
public class PanoCapturePlugin: NSObject, FlutterPlugin, PanoCaptureHostApi {
  private var source: CaptureSource?
  private var anchor: MapAnchorReader?
  /// True after `source` started successfully; only then can it attach a
  /// preview.
  private var sourceStarted = false
  /// The last preview host view created (lifetime rule in
  /// `PreviewViewFactory.swift`).
  private weak var previewHost: PreviewHostView?
  private var recorder: WalkthroughRecorder?
  private var recordingID: String?
  private let poseHandler = PoseStreamHandler()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = PanoCapturePlugin()
    PanoCaptureHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
    PoseUpdatesStreamHandler.register(
      with: registrar.messenger(), streamHandler: instance.poseHandler)
    registrar.register(
      PreviewViewFactory(plugin: instance), withId: PreviewViewFactory.viewType)
    let channel = FlutterMethodChannel(name: "tours360/walkthrough", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak instance] call, reply in
      if call.method == "cancel" {
        if let token = call.arguments as? String, instance?.recordingID == token {
          instance?.recorder?.discard()
        }
        reply(nil)
        return
      }
      guard call.method == "record", let token = call.arguments as? String, !token.isEmpty
        else { reply(FlutterMethodNotImplemented); return }
      guard let plugin = instance, plugin.source == nil, plugin.recorder == nil,
            ARWorldTrackingConfiguration.isSupported, AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
            let host = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .first(where: { $0.activationState == .foregroundActive })?.windows
              .first(where: { $0.isKeyWindow })?.rootViewController,
            host.presentedViewController == nil else {
        reply(FlutterError(code: "unsupported", message: "Camera unavailable", details: nil))
        return
      }
      let recorder = WalkthroughRecorder()
      plugin.recorder = recorder
      plugin.recordingID = token
      recorder.completion = { [weak plugin] result in
        plugin?.recorder = nil
        plugin?.recordingID = nil
        reply(result)
      }
      recorder.modalPresentationStyle = .fullScreen
      host.present(recorder, animated: true)
    }
    registrar.publish(instance)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    recorder?.discard()
    endSource()
  }

  // MARK: Preview host (main thread)

  func previewHostCreated(_ host: PreviewHostView) {
    previewHost = host
    if sourceStarted, let source { source.attachPreview(to: host) }
  }

  func previewHostDisposed(_ host: PreviewHostView) {
    // A newer host may exist already (Flutter can create view B before it
    // disposes view A); then keep the preview on the newer host.
    guard previewHost === host else { return }
    source?.detachPreview()
    previewHost = nil
  }

  /// Detaches the preview, then stops and drops the current source.
  private func endSource() {
    anchor?.cancel()
    anchor = nil
    guard let current = source else { return }
    current.detachPreview()
    current.stop()
    source = nil
    sourceStarted = false
  }

  // MARK: PanoCaptureHostApi

  func readMapAnchor(
    request: MapAnchorRequestMsg, completion: @escaping (Result<MapAnchorMsg, Error>) -> Void
  ) {
    anchor?.cancel()
    guard source == nil else {
      completion(.success(MapAnchorMsg()))
      return
    }
    let reader = MapAnchorReader()
    anchor = reader
    reader.read(request) { [weak self, weak reader] result in
      if self?.anchor === reader { self?.anchor = nil }
      completion(.success(result))
    }
  }

  func checkCapability(completion: @escaping (Result<CapabilityMsg, Error>) -> Void) {
    var reasons: [String] = []
    var arkit = false
    if #available(iOS 16, *) {
      arkit =
        ARWorldTrackingConfiguration.isSupported
        && ARWorldTrackingConfiguration.recommendedVideoFormatForHighResolutionFrameCapturing != nil
      if !arkit { reasons.append("ARKit high-resolution capture is not available") }
    } else {
      reasons.append("ARKit high-resolution capture needs iOS 16")
    }
    let ultraWide =
      AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
    if !ultraWide { reasons.append("no rear ultra-wide camera") }
    let motion = SharedMotion.manager.isDeviceMotionAvailable
    if !motion { reasons.append("device motion is not available") }
    completion(.success(CapabilityMsg(
      arkitHighRes: arkit, ultraWideAvailable: ultraWide, motionAvailable: motion,
      reason: reasons.isEmpty ? nil : reasons.joined(separator: "; "), device: Self.deviceInfo())))
  }

  func startSession(
    config: SessionConfigMsg, completion: @escaping (Result<IntrinsicsMsg, Error>) -> Void
  ) {
    endSource()
    Self.requestCameraAccess { [weak self] granted in
      guard let self else { return }
      guard granted else {
        completion(.failure(CaptureErrors.permissionDenied("camera access was refused")))
        return
      }
      let created: CaptureSource
      do {
        created = try Self.makeSource(config)
      } catch {
        completion(.failure(error))
        return
      }
      created.onPose = { [weak self] pose in
        DispatchQueue.main.async { self?.poseHandler.send(pose) }
      }
      created.onError = { [weak self] code, message in
        DispatchQueue.main.async { self?.poseHandler.fail(code: code, message: message) }
      }
      // A start that overlapped this one (both waited for the permission
      // prompt) may have set a source: stop it before it is replaced. The
      // older start's completion then fails ("session stopped") and stops
      // nothing: a second stop there would stop the shared motion manager
      // that the new source uses.
      self.endSource()
      self.source = created
      self.sourceStarted = false
      created.start { result in
        DispatchQueue.main.async {
          // A stop or a new start during the start: this source is no longer
          // the session, so the caller must not use it.
          guard self.source === created else {
            completion(.failure(CaptureErrors.captureFailed("session stopped")))
            return
          }
          switch result {
          case .success:
            self.sourceStarted = true
            if let host = self.previewHost { created.attachPreview(to: host) }
          case .failure:
            self.endSource()
          }
          completion(result)
        }
      }
    }
  }

  func lockExposureAndWhiteBalance(
    config: LockConfigMsg, completion: @escaping (Result<LockResultMsg, Error>) -> Void
  ) {
    guard let source else {
      completion(.failure(CaptureErrors.notRunning()))
      return
    }
    source.lock(antibanding50Hz: config.antibanding50Hz) { result in
      DispatchQueue.main.async { completion(result) }
    }
  }

  func captureFrame(
    index: Int64, previewLongSide: Int64,
    completion: @escaping (Result<FrameMsg, Error>) -> Void
  ) {
    guard let source else {
      completion(.failure(CaptureErrors.notRunning()))
      return
    }
    source.capture(index: Int(index), previewLongSide: Int(max(0, previewLongSide))) { result in
      DispatchQueue.main.async { completion(result) }
    }
  }

  func stopSession(completion: @escaping (Result<Void, Error>) -> Void) {
    endSource()
    completion(.success(()))
  }

  // MARK: Helpers

  private static func makeSource(_ config: SessionConfigMsg) throws -> CaptureSource {
    let writer: FrameWriter
    do {
      writer = try FrameWriter(outputDir: config.outputDir)
    } catch {
      throw CaptureErrors.captureFailed("cannot create the frames folder: \(error)")
    }
    switch (config.poseSource, config.lens) {
    case (.arkit, .wide):
      if #available(iOS 16, *) { return ArkitCaptureSource(writer: writer) }
      throw CaptureErrors.unsupported("ARKit high-resolution capture needs iOS 16")
    case (.coremotion, .ultraWide):
      return MotionUltraWideCaptureSource(writer: writer)
    case (.arkit, .ultraWide):
      throw CaptureErrors.unsupported("ARKit cannot use the ultra-wide camera")
    case (.gameRotationVector, _):
      throw CaptureErrors.unsupported("Game rotation vector requires Android")
    case (.coremotion, .wide):
      throw CaptureErrors.unsupported("CoreMotion with the main lens is not a capture mode")
    }
  }

  /// Capture log `device` fields. `model` is the machine identifier
  /// (`iPhone16,1`), which names the exact phone; `UIDevice.model` does not.
  private static func deviceInfo() -> DeviceMsg {
    var info = utsname()
    uname(&info)
    let model = withUnsafeBytes(of: &info.machine) { raw in
      String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
    let bundle = Bundle.main.infoDictionary ?? [:]
    let short = bundle["CFBundleShortVersionString"] as? String ?? "0.0.0"
    let build = bundle["CFBundleVersion"] as? String ?? "0"
    return DeviceMsg(
      platform: "ios", model: model, osVersion: UIDevice.current.systemVersion,
      appVersion: "\(short)+\(build)")
  }

  private static func requestCameraAccess(_ done: @escaping (Bool) -> Void) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      done(true)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        DispatchQueue.main.async { done(granted) }
      }
    default:
      done(false)
    }
  }
}

/// Holds the Dart listener of `poseUpdates`. Main thread only.
final class PoseStreamHandler: PoseUpdatesStreamHandler {
  private var sink: PigeonEventSink<PoseMsg>?

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<PoseMsg>) {
    self.sink = sink
  }

  override func onCancel(withArguments arguments: Any?) {
    sink = nil
  }

  func send(_ pose: PoseMsg) {
    sink?.success(pose)
  }

  func fail(code: String, message: String) {
    sink?.error(code: code, message: message, details: nil)
  }
}
