import ARKit
import AVFoundation
import CoreImage
import Foundation
import UIKit

/// Mode A: ARKit world tracking + main lens + `captureHighResolutionFrame`.
///
/// Poses are `ARCamera.transform` (camera-to-world, ARKit camera axes in the
/// sensor-native grid, world y up), which is already the capture log
/// convention. All state lives on `queue`, which is also the ARSession
/// delegate queue, except `previewView` (main thread only).
@available(iOS 16, *)
final class ArkitCaptureSource: NSObject, CaptureSource, ARSessionDelegate {
  var onPose: ((PoseMsg) -> Void)?
  var onError: ((String, String) -> Void)?

  private let writer: FrameWriter
  private let session = ARSession()
  private let queue = DispatchQueue(label: "pano_capture.arkit")
  private let writeQueue = DispatchQueue(label: "pano_capture.arkit.write", qos: .userInitiated)
  /// The lock waits up to 0.5 s for the camera; it must not block `queue`.
  private let configQueue = DispatchQueue(label: "pano_capture.arkit.config")
  private var throttle = PoseThrottle()
  private var pendingStart: ((Result<IntrinsicsMsg, Error>) -> Void)?
  private var running = false
  private var capturing = false
  private var exposureLocked = false
  private var wbLocked = false

  /// Main thread only.
  private var previewView: UIView?

  init(writer: FrameWriter) {
    self.writer = writer
    super.init()
    session.delegate = self
    session.delegateQueue = queue
  }

  func start(completion: @escaping (Result<IntrinsicsMsg, Error>) -> Void) {
    guard ARWorldTrackingConfiguration.isSupported else {
      completion(.failure(CaptureErrors.unsupported("ARKit world tracking is not supported")))
      return
    }
    let config = ARWorldTrackingConfiguration()
    config.worldAlignment = .gravity
    if let format = ARWorldTrackingConfiguration
      .recommendedVideoFormatForHighResolutionFrameCapturing
    {
      config.videoFormat = format
    }
    queue.async {
      self.pendingStart = completion
      self.session.run(config, options: [.resetTracking, .removeExistingAnchors])
      self.queue.asyncAfter(deadline: .now() + 5) { [weak self] in
        guard let self, let pending = self.pendingStart else { return }
        self.pendingStart = nil
        pending(.failure(CaptureErrors.captureFailed("no camera frame within 5 s")))
      }
    }
  }

  func lock(antibanding50Hz: Bool, completion: @escaping (Result<LockResultMsg, Error>) -> Void) {
    queue.async {
      guard self.running else {
        completion(.failure(CaptureErrors.notRunning()))
        return
      }
      guard let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera
      else {
        completion(.failure(CaptureErrors.unsupported("ARKit gives no configurable camera")))
        return
      }
      self.configQueue.async {
        let result: LockResultMsg
        do {
          result = try device.lockCurrentSettings(antibanding50Hz: antibanding50Hz)
        } catch {
          completion(.failure(CaptureErrors.captureFailed("cannot lock the camera: \(error)")))
          return
        }
        self.queue.async {
          // A stop during the lock: the restore runs after it, so report it.
          guard self.running else {
            completion(.failure(CaptureErrors.notRunning()))
            return
          }
          self.exposureLocked = result.exposureLocked
          self.wbLocked = result.whiteBalanceLocked
          completion(.success(result))
        }
      }
    }
  }

  func capture(
    index: Int, previewLongSide: Int, completion: @escaping (Result<FrameMsg, Error>) -> Void
  ) {
    queue.async {
      guard self.running else {
        completion(.failure(CaptureErrors.notRunning()))
        return
      }
      guard !self.capturing else {
        completion(.failure(CaptureErrors.captureFailed("a capture is already running")))
        return
      }
      self.capturing = true
      let exposureLocked = self.exposureLocked
      let wbLocked = self.wbLocked
      self.session.captureHighResolutionFrame { [weak self] frame, error in
        guard let self else { return }
        guard let frame else {
          self.queue.async { self.capturing = false }
          let message = error?.localizedDescription ?? "ARKit returned no frame"
          completion(.failure(CaptureErrors.captureFailed(message)))
          return
        }
        // Read everything now; do not keep the ARFrame longer than the write.
        let camera = frame.camera
        let buffer = frame.capturedImage
        let intrinsics = Self.intrinsics(
          camera, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let pose = Self.pose(camera, timestamp: frame.timestamp)
        let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera
        let exposureS = camera.exposureDuration
        let iso = device.map { Double($0.iso) }
        let gains = device?.currentGainsRgb
        self.writeQueue.async {
          defer { self.queue.async { self.capturing = false } }
          do {
            let written = try self.writer.write(
              CIImage(cvPixelBuffer: buffer), index: index, previewLongSide: previewLongSide)
            completion(
              .success(
                FrameMsg(
                  index: Int64(index), filePath: written.url.path, intrinsics: intrinsics,
                  pose: pose, exposureDurationS: exposureS, iso: iso,
                  exposureLocked: exposureLocked, wbGainsRgb: gains, wbLocked: wbLocked,
                  previewPath: written.preview?.url.path,
                  previewWidth: written.preview.map { Int64($0.width) },
                  previewHeight: written.preview.map { Int64($0.height) })))
          } catch {
            completion(.failure(CaptureErrors.captureFailed("cannot write frame \(index): \(error)")))
          }
        }
      }
    }
  }

  func attachPreview(to host: UIView) {
    detachPreview()
    let view = makeArkitPreview(session: session, frame: host.bounds)
    host.addSubview(view)
    previewView = view
  }

  func detachPreview() {
    previewView?.removeFromSuperview()
    previewView = nil
  }

  func stop() {
    queue.async {
      // On `configQueue`, so the restore runs after a lock in flight.
      self.configQueue.async {
        ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera?
          .restoreAutoSettings()
      }
      self.session.pause()
      self.running = false
      if let pending = self.pendingStart {
        self.pendingStart = nil
        pending(.failure(CaptureErrors.captureFailed("session stopped")))
      }
    }
  }

  // MARK: ARSessionDelegate (on `queue`)

  func session(_ session: ARSession, didUpdate frame: ARFrame) {
    let camera = frame.camera
    if let pending = pendingStart {
      // Planning intrinsics: the streaming frame at its own resolution. The
      // high-resolution still has the same field of view; each FrameMsg
      // carries the intrinsics of the stored image.
      pendingStart = nil
      running = true
      let size = camera.imageResolution
      pending(.success(Self.intrinsics(camera, width: Int(size.width), height: Int(size.height))))
    }
    if throttle.shouldSend(frame.timestamp) {
      onPose?(Self.pose(camera, timestamp: frame.timestamp))
    }
  }

  func session(_ session: ARSession, didFailWithError error: Error) {
    running = false
    if let pending = pendingStart {
      pendingStart = nil
      pending(.failure(CaptureErrors.captureFailed(error.localizedDescription)))
      return
    }
    onError?("capture_failed", error.localizedDescription)
  }

  // MARK: Conversions

  /// `ARCamera.intrinsics` (column-major) refers to `imageResolution`; scale
  /// it to the stored image size.
  static func intrinsics(_ camera: ARCamera, width: Int, height: Int) -> IntrinsicsMsg {
    let k = camera.intrinsics
    let sx = Double(width) / Double(camera.imageResolution.width)
    let sy = Double(height) / Double(camera.imageResolution.height)
    return IntrinsicsMsg(
      fx: Double(k[0][0]) * sx, fy: Double(k[1][1]) * sy,
      cx: Double(k[2][0]) * sx, cy: Double(k[2][1]) * sy,
      width: Int64(width), height: Int64(height))
  }

  static func pose(_ camera: ARCamera, timestamp: TimeInterval) -> PoseMsg {
    let t = camera.transform
    let rotation = simd_float3x3(
      SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
      SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
      SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z))
    var q = simd_quatf(rotation)
    if q.real < 0 { q = simd_quatf(vector: -q.vector) }
    return PoseMsg(
      qw: Double(q.real), qx: Double(q.imag.x), qy: Double(q.imag.y), qz: Double(q.imag.z),
      px: Double(t.columns.3.x), py: Double(t.columns.3.y), pz: Double(t.columns.3.z),
      frame: .arkitCamera, trackingQuality: trackingQuality(camera.trackingState),
      timestampS: timestamp)
  }

  static func trackingQuality(_ state: ARCamera.TrackingState) -> String {
    switch state {
    case .normal: return "good"
    case .limited: return "limited"
    case .notAvailable: return "unavailable"
    }
  }
}
