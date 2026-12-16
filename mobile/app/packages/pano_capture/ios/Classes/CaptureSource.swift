import Foundation
import UIKit

/// One capture mode. The plugin owns at most one running source.
///
/// Completions may run on any thread; the plugin moves them to the main
/// thread before it replies to Dart. `attachPreview` and `detachPreview` run
/// on the main thread only.
protocol CaptureSource: AnyObject {
  /// Live pose callback. The source throttles it to at most 30 Hz.
  var onPose: ((PoseMsg) -> Void)? { get set }
  /// Fatal session error for the pose stream (code, message).
  var onError: ((String, String) -> Void)? { get set }

  /// Starts the session; returns the intrinsics to plan targets with.
  func start(completion: @escaping (Result<IntrinsicsMsg, Error>) -> Void)
  /// Locks exposure, white balance and focus
  /// (`AVCaptureDevice.lockCurrentSettings(antibanding50Hz:)`).
  func lock(antibanding50Hz: Bool, completion: @escaping (Result<LockResultMsg, Error>) -> Void)
  /// Takes one still and writes `frames/%04d.jpg` for `index`; when
  /// `previewLongSide` > 0 also `preview/%04d.jpg` (`FrameWriter`).
  func capture(
    index: Int, previewLongSide: Int, completion: @escaping (Result<FrameMsg, Error>) -> Void)
  func stop()
  /// Shows the live camera of this source in `host`, aspect fill. Replaces
  /// an earlier preview of this source.
  func attachPreview(to host: UIView)
  /// Removes the live camera view. Safe to call when none is attached.
  func detachPreview()
}

/// Error codes shared with Dart (`PanoCaptureException`).
enum CaptureErrors {
  static func unsupported(_ message: String) -> PigeonError {
    PigeonError(code: "unsupported", message: message, details: nil)
  }

  static func permissionDenied(_ message: String) -> PigeonError {
    PigeonError(code: "permission_denied", message: message, details: nil)
  }

  static func notRunning() -> PigeonError {
    PigeonError(code: "session_not_running", message: "start a session first", details: nil)
  }

  static func captureFailed(_ message: String) -> PigeonError {
    PigeonError(code: "capture_failed", message: message, details: nil)
  }
}

/// Passes at most one pose per `interval` seconds.
struct PoseThrottle {
  let interval: Double
  private var last: Double = -.infinity

  init(hz: Double = 30) { interval = 1.0 / hz }

  mutating func shouldSend(_ timestamp: Double) -> Bool {
    // 2 ms slack so a 60 Hz source reliably yields 30 Hz.
    guard timestamp - last >= interval - 0.002 else { return false }
    last = timestamp
    return true
  }
}
