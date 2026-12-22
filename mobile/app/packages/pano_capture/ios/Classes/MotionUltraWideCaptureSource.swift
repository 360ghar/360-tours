import AVFoundation
import CoreImage
import CoreMotion
import Foundation
import ImageIO
import UIKit

/// The app-wide motion manager for this plugin (Apple: one per app).
enum SharedMotion {
  static let manager = CMMotionManager()
}

/// Mode B: rear ultra-wide stills (AVFoundation) + CoreMotion attitude
/// (`.xArbitraryZVertical`, no compass).
///
/// Poses are raw `CMAttitude` quaternions (`frame = coremotionDevice`); Dart
/// converts them to the log convention. The photo connection is set to the
/// sensor-native rotation, and frames are re-encoded from
/// `cgImageRepresentation()` (pixels as stored, EXIF orientation not applied),
/// so the JPEG has no orientation tag. A frame that is not landscape fails
/// loudly: the pose conversion assumes the sensor-native grid.
final class MotionUltraWideCaptureSource: NSObject, CaptureSource, AVCapturePhotoCaptureDelegate {
  var onPose: ((PoseMsg) -> Void)?
  var onError: ((String, String) -> Void)?

  private struct Sample {
    let t: Double
    let q: CMQuaternion
  }

  private struct PendingShot {
    let index: Int
    let previewLongSide: Int
    let completion: (Result<FrameMsg, Error>) -> Void
    let fovDeg: Double
    let exposureLocked: Bool
    let wbLocked: Bool
    let device: AVCaptureDevice?
  }

  /// Motion samples kept for matching the shutter time (4 s at 60 Hz).
  private static let sampleCapacity = 240

  private let writer: FrameWriter
  private let session = AVCaptureSession()
  private let output = AVCapturePhotoOutput()
  private let sessionQueue = DispatchQueue(label: "pano_capture.avfoundation")
  private let motionQueue: OperationQueue = {
    let q = OperationQueue()
    q.name = "pano_capture.motion"
    q.maxConcurrentOperationCount = 1
    return q
  }()

  // `samples` and `pending` are shared with the motion and photo queues.
  private let stateLock = NSLock()
  private var samples: [Sample] = []
  private var pending: [Int64: PendingShot] = [:]

  // Owned by `motionQueue`.
  private var throttle = PoseThrottle()

  // Owned by `sessionQueue`.
  private var device: AVCaptureDevice?
  private var running = false
  private var exposureLocked = false
  private var wbLocked = false
  private var fovDeg = 0.0

  /// Main thread only.
  private var previewView: UIView?

  init(writer: FrameWriter) {
    self.writer = writer
    super.init()
  }

  func start(completion: @escaping (Result<IntrinsicsMsg, Error>) -> Void) {
    sessionQueue.async {
      guard
        let device = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
      else {
        completion(.failure(CaptureErrors.unsupported("this iPhone has no rear ultra-wide camera")))
        return
      }
      let motion = SharedMotion.manager
      guard motion.isDeviceMotionAvailable else {
        completion(.failure(CaptureErrors.unsupported("device motion is not available")))
        return
      }
      do {
        let input = try AVCaptureDeviceInput(device: device)
        self.session.beginConfiguration()
        self.session.sessionPreset = .photo
        guard self.session.canAddInput(input), self.session.canAddOutput(self.output) else {
          self.session.commitConfiguration()
          completion(.failure(CaptureErrors.unsupported("cannot attach the ultra-wide camera")))
          return
        }
        self.session.addInput(input)
        self.session.addOutput(self.output)
        self.configureOutput()
        self.session.commitConfiguration()
        // The .photo preset applies at commit; only now does activeFormat
        // list its photo sizes. Set before startRunning (AVFoundation docs).
        self.selectLargestPhotoSize(device)
      } catch {
        completion(.failure(CaptureErrors.captureFailed("cannot open the ultra-wide camera: \(error)")))
        return
      }
      self.session.startRunning()
      self.device = device
      self.fovDeg = Self.fieldOfView(device)
      self.running = true
      motion.deviceMotionUpdateInterval = 1.0 / 60
      motion.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: self.motionQueue) {
        [weak self] data, error in
        self?.handleMotion(data, error)
      }
      let size = self.maxPhotoSize(device)
      completion(.success(Self.intrinsics(fovDeg: self.fovDeg, width: size.w, height: size.h)))
    }
  }

  func lock(antibanding50Hz: Bool, completion: @escaping (Result<LockResultMsg, Error>) -> Void) {
    // On `sessionQueue`: a capture queued after the lock waits until the
    // camera has applied the locked values.
    sessionQueue.async {
      guard self.running, let device = self.device else {
        completion(.failure(CaptureErrors.notRunning()))
        return
      }
      do {
        let result = try device.lockCurrentSettings(antibanding50Hz: antibanding50Hz)
        self.exposureLocked = result.exposureLocked
        self.wbLocked = result.whiteBalanceLocked
        completion(.success(result))
      } catch {
        completion(.failure(CaptureErrors.captureFailed("cannot lock the camera: \(error)")))
      }
    }
  }

  func capture(
    index: Int, previewLongSide: Int, completion: @escaping (Result<FrameMsg, Error>) -> Void
  ) {
    sessionQueue.async {
      guard self.running else {
        completion(.failure(CaptureErrors.notRunning()))
        return
      }
      // An interrupted session (app in the background, phone call) has no
      // active connection, and capturePhoto would raise an exception.
      guard let connection = self.output.connection(with: .video), connection.isEnabled,
        connection.isActive
      else {
        completion(.failure(CaptureErrors.captureFailed("the camera is not active; try again")))
        return
      }
      let settings: AVCapturePhotoSettings
      if self.output.availablePhotoCodecTypes.contains(.jpeg) {
        settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
      } else {
        settings = AVCapturePhotoSettings()
      }
      if #available(iOS 16, *) {
        settings.maxPhotoDimensions = self.output.maxPhotoDimensions
      } else {
        settings.isHighResolutionPhotoEnabled = true
      }
      // AVFoundation: only `.speed` keeps the locked (or custom) exposure
      // for a photo; `.balanced` may override ISO and duration in a dark
      // scene (multi-image fusion). Before the lock, keep `.balanced`.
      settings.photoQualityPrioritization = self.exposureLocked ? .speed : .balanced
      if self.output.supportedFlashModes.contains(.off) {
        settings.flashMode = .off
      }
      let shot = PendingShot(
        index: index, previewLongSide: previewLongSide, completion: completion,
        fovDeg: self.fovDeg,
        exposureLocked: self.exposureLocked, wbLocked: self.wbLocked, device: self.device)
      self.stateLock.lock()
      self.pending[settings.uniqueID] = shot
      self.stateLock.unlock()
      self.output.capturePhoto(with: settings, delegate: self)
    }
  }

  func attachPreview(to host: UIView) {
    detachPreview()
    let view = CaptureVideoPreviewView(session: session, frame: host.bounds)
    host.addSubview(view)
    previewView = view
  }

  func detachPreview() {
    previewView?.removeFromSuperview()
    previewView = nil
  }

  func stop() {
    SharedMotion.manager.stopDeviceMotionUpdates()
    sessionQueue.async {
      self.device?.restoreAutoSettings()
      self.session.stopRunning()
      self.running = false
      self.stateLock.lock()
      let shots = Array(self.pending.values)
      self.pending.removeAll()
      self.stateLock.unlock()
      for shot in shots {
        shot.completion(.failure(CaptureErrors.captureFailed("session stopped")))
      }
    }
  }

  // MARK: AVCapturePhotoCaptureDelegate

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?
  ) {
    guard let shot = takePending(photo.resolvedSettings.uniqueID) else { return }
    if let error {
      shot.completion(.failure(CaptureErrors.captureFailed(error.localizedDescription)))
      return
    }
    guard let image = photo.cgImageRepresentation() else {
      shot.completion(.failure(CaptureErrors.captureFailed("the photo has no image data")))
      return
    }
    guard image.width >= image.height else {
      shot.completion(
        .failure(CaptureErrors.captureFailed("the photo is not in the sensor-native grid")))
      return
    }
    guard let match = nearestSample(to: CMTimeGetSeconds(photo.timestamp)) else {
      shot.completion(.failure(CaptureErrors.captureFailed("no motion sample yet")))
      return
    }
    let exif = photo.metadata[kCGImagePropertyExifDictionary as String] as? [String: Any]
    let exposureS =
      (exif?[kCGImagePropertyExifExposureTime as String] as? Double)
      ?? shot.device.map { CMTimeGetSeconds($0.exposureDuration) }
    let iso =
      (exif?[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue
      ?? shot.device.map { Double($0.iso) }
    do {
      let written = try writer.write(
        CIImage(cgImage: image), index: shot.index, previewLongSide: shot.previewLongSide)
      let frame = FrameMsg(
        index: Int64(shot.index), filePath: written.url.path,
        intrinsics: Self.intrinsics(fovDeg: shot.fovDeg, width: image.width, height: image.height),
        pose: Self.pose(match.sample.q, timestamp: match.sample.t, quality: match.quality),
        exposureDurationS: exposureS, iso: iso, exposureLocked: shot.exposureLocked,
        wbGainsRgb: shot.device?.currentGainsRgb, wbLocked: shot.wbLocked,
        previewPath: written.preview?.url.path,
        previewWidth: written.preview.map { Int64($0.width) },
        previewHeight: written.preview.map { Int64($0.height) })
      shot.completion(.success(frame))
    } catch {
      shot.completion(
        .failure(CaptureErrors.captureFailed("cannot write frame \(shot.index): \(error)")))
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
    error: Error?
  ) {
    // Reached without a photo only when the capture failed early.
    guard let shot = takePending(resolvedSettings.uniqueID) else { return }
    let message = error?.localizedDescription ?? "the capture ended without a photo"
    shot.completion(.failure(CaptureErrors.captureFailed(message)))
  }

  // MARK: Helpers

  private func takePending(_ id: Int64) -> PendingShot? {
    stateLock.lock()
    defer { stateLock.unlock() }
    return pending.removeValue(forKey: id)
  }

  private func handleMotion(_ data: CMDeviceMotion?, _ error: Error?) {
    guard let data else {
      if let error { onError?("capture_failed", error.localizedDescription) }
      return
    }
    let sample = Sample(t: data.timestamp, q: data.attitude.quaternion)
    stateLock.lock()
    samples.append(sample)
    if samples.count > Self.sampleCapacity {
      samples.removeFirst(samples.count - Self.sampleCapacity)
    }
    stateLock.unlock()
    if throttle.shouldSend(sample.t) {
      onPose?(Self.pose(sample.q, timestamp: sample.t, quality: "good"))
    }
  }

  /// The motion sample closest to the shutter time. Photo and motion
  /// timestamps both use the host clock (seconds since boot). A gap over
  /// 50 ms marks the pose `limited`; over 0.5 s means the clocks disagree,
  /// so the newest sample is used.
  private func nearestSample(to t: Double) -> (sample: Sample, quality: String)? {
    stateLock.lock()
    defer { stateLock.unlock() }
    guard let latest = samples.last,
      let best = samples.min(by: { abs($0.t - t) < abs($1.t - t) })
    else { return nil }
    let gap = abs(best.t - t)
    if gap > 0.5 { return (latest, "limited") }
    return (best, gap <= 0.05 ? "good" : "limited")
  }

  /// Inside the session configuration batch.
  private func configureOutput() {
    if #unavailable(iOS 16) {
      output.isHighResolutionCaptureEnabled = true
    }
    output.maxPhotoQualityPrioritization = .quality
    // Sensor-native orientation (Decision Log).
    if let connection = output.connection(with: .video) {
      if #available(iOS 17, *) {
        if connection.isVideoRotationAngleSupported(0) { connection.videoRotationAngle = 0 }
      } else if connection.isVideoOrientationSupported {
        connection.videoOrientation = .landscapeRight
      }
    }
  }

  /// After `commitConfiguration`, before `startRunning`.
  private func selectLargestPhotoSize(_ device: AVCaptureDevice) {
    guard #available(iOS 16, *) else { return }
    let largest = device.activeFormat.supportedMaxPhotoDimensions.max {
      Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
    }
    if let largest { output.maxPhotoDimensions = largest }
  }

  private func maxPhotoSize(_ device: AVCaptureDevice) -> (w: Int, h: Int) {
    let dims: CMVideoDimensions
    if #available(iOS 16, *) {
      dims = output.maxPhotoDimensions
    } else {
      dims = device.activeFormat.highResolutionStillImageDimensions
    }
    let a = Int(dims.width)
    let b = Int(dims.height)
    return (max(a, b), min(a, b))
  }

  /// Horizontal field of view in degrees across the long side.
  static func fieldOfView(_ device: AVCaptureDevice) -> Double {
    let format = device.activeFormat
    if device.isGeometricDistortionCorrectionSupported, device.isGeometricDistortionCorrectionEnabled,
      format.geometricDistortionCorrectedVideoFieldOfView > 0
    {
      return Double(format.geometricDistortionCorrectedVideoFieldOfView)
    }
    return Double(format.videoFieldOfView)
  }

  /// Pinhole intrinsics from the field of view; principal point at the centre.
  static func intrinsics(fovDeg: Double, width: Int, height: Int) -> IntrinsicsMsg {
    let f = Double(max(width, height)) / 2 / tan(fovDeg * .pi / 360)
    return IntrinsicsMsg(
      fx: f, fy: f, cx: Double(width) / 2, cy: Double(height) / 2,
      width: Int64(width), height: Int64(height))
  }

  static func pose(_ q: CMQuaternion, timestamp: Double, quality: String) -> PoseMsg {
    PoseMsg(
      qw: q.w, qx: q.x, qy: q.y, qz: q.z, frame: .coremotionDevice, trackingQuality: quality,
      timestampS: timestamp)
  }
}
