import ARKit
import AVFoundation
import Flutter
import UIKit
import simd

/// Silent H.264 in the AR camera's native grid. A pose is emitted only after
/// its corresponding pixel buffer was accepted by the writer. Presentation
/// times and camera-to-world transforms share the same ARFrame.
final class WalkthroughRecorder: UIViewController, ARSessionDelegate {
  private let preview = ARSCNView(frame: .zero)
  private let label = UILabel()
  private let finish = UIButton(type: .system)
  private var writer: AVAssetWriter?
  private var input: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var poses = [[String: Double]]()
  private var origin: SIMD3<Float>?
  private var moved = false
  private var canFinish: Bool { last >= 2 && poses.count >= 3 && moved }
  private var startTime: TimeInterval?
  private var last: TimeInterval = -1
  private var closing = false
  private let output = FileManager.default.temporaryDirectory
    .appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
  var completion: ((Any?) -> Void)?

  override func viewDidLoad() {
    super.viewDidLoad()
    preview.frame = view.bounds
    preview.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(preview)
    let cancel = UIButton(type: .system)
    cancel.setTitle("Cancel", for: .normal)
    cancel.addTarget(self, action: #selector(discard), for: .touchUpInside)
    finish.setTitle("Finish", for: .normal)
    finish.addTarget(self, action: #selector(save), for: .touchUpInside)
    finish.isEnabled = false
    label.text = "Move slowly to start"
    label.textColor = .white
    label.textAlignment = .center
    let bar = UIStackView(arrangedSubviews: [cancel, label, finish])
    bar.backgroundColor = .black
    bar.spacing = 10
    bar.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(bar)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      bar.heightAnchor.constraint(equalToConstant: 56)
    ])
    NotificationCenter.default.addObserver(self, selector: #selector(discard),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    preview.session.delegate = self
    preview.session.delegateQueue = .main
    let config = ARWorldTrackingConfiguration()
    config.worldAlignment = .gravity
    preview.session.run(config)
  }

  private func begin(_ image: CVPixelBuffer) throws {
    let file = try AVAssetWriter(outputURL: output, fileType: .mp4)
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: CVPixelBufferGetWidth(image),
      AVVideoHeightKey: CVPixelBufferGetHeight(image)
    ])
    video.expectsMediaDataInRealTime = true
    guard file.canAdd(video) else { throw CameraError.encoder }
    file.add(video)
    adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video,
      sourcePixelBufferAttributes: nil)
    guard file.startWriting() else { throw CameraError.encoder }
    file.startSession(atSourceTime: .zero)
    writer = file
    input = video
  }

  private enum CameraError: Error { case encoder }

  func session(_ session: ARSession, didUpdate frame: ARFrame) {
    guard !closing else { return }
    let elapsed = frame.timestamp - (startTime ?? frame.timestamp)
    if elapsed >= 600 { save(); return }
    guard case .normal = frame.camera.trackingState else {
      label.text = "Tracking paused"
      return
    }
    guard elapsed - last >= 1.0 / 15.0 else { return }
    if writer == nil {
      do { try begin(frame.capturedImage) } catch { fail(); return }
    }
    if writer?.status == .failed { fail(); return }
    guard input?.isReadyForMoreMediaData == true else { return }
    let time = CMTime(seconds: elapsed, preferredTimescale: 60000)
    guard adaptor?.append(frame.capturedImage, withPresentationTime: time) == true else {
      fail(); return
    }
    if startTime == nil { startTime = frame.timestamp }
    let transform = frame.camera.transform
    let q = simd_quatf(transform).normalized.vector
    let p = transform.columns.3
    poses.append(["time_s": time.seconds, "x": Double(p.x), "y": Double(p.y),
                  "z": Double(p.z), "qx": Double(q.x), "qy": Double(q.y),
                  "qz": Double(q.z), "qw": Double(q.w)])
    let position = SIMD3<Float>(p.x, p.y, p.z)
    if let origin {
      moved = moved || simd_distance(position, origin) >= 0.10
    } else {
      origin = position
    }
    last = time.seconds
    label.text = !moved ? "Walk forward slowly" : "Recording \(Int(last)) s"
    finish.isEnabled = canFinish
  }

  func sessionWasInterrupted(_ session: ARSession) { fail() }
  func session(_ session: ARSession, didFailWithError error: Error) { fail() }

  @objc private func save() {
    guard !closing else { return }
    guard let file = writer, canFinish else { fail(); return }
    closing = true
    preview.session.pause()
    input?.markAsFinished()
    file.finishWriting { [weak self] in
      DispatchQueue.main.async {
        guard let self, self.completion != nil else { return }
        guard file.status == .completed else { self.fail(); return }
        self.resolve(["path": self.output.path, "duration_s": self.last, "poses": self.poses],
                     keep: true)
      }
    }
  }

  @objc func discard() { resolve(nil, keep: false) }

  private func fail() {
    resolve(FlutterError(code: "capture_failed", message: "Walkthrough stopped", details: nil),
            keep: false)
  }

  private func resolve(_ value: Any?, keep: Bool) {
    guard let callback = completion else { return }
    completion = nil
    closing = true
    preview.session.pause()
    if !keep {
      if writer?.status == .writing { writer?.cancelWriting() }
      try? FileManager.default.removeItem(at: output)
    }
    dismiss(animated: true) { callback(value) }
  }
}
