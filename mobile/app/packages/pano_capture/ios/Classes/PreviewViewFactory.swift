import ARKit
import AVFoundation
import Flutter
import SceneKit
import UIKit

/// Platform view `pano_capture/preview` (Dart `PanoCapturePreview`).
///
/// Lifetime rule (Decision Log of `ws1-m1-1-capture-ux.md`): the plugin
/// keeps a weak reference to the last host view that was created. When a
/// host is created while a source runs, the source attaches its preview to
/// it. When a source starts and a host exists, it attaches. `stopSession` and
/// the disposal of the current host detach. Flutter can create the view
/// before or after `startSession`. All calls run on the main thread.
final class PreviewViewFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "pano_capture/preview"

  private weak var plugin: PanoCapturePlugin?

  init(plugin: PanoCapturePlugin) {
    self.plugin = plugin
    super.init()
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    let view = PreviewPlatformView(frame: frame, plugin: plugin)
    plugin?.previewHostCreated(view.host)
    return view
  }
}

/// Holds the host view. Flutter releases this object when the Dart widget
/// is disposed; `deinit` then tells the plugin.
final class PreviewPlatformView: NSObject, FlutterPlatformView {
  let host: PreviewHostView
  private weak var plugin: PanoCapturePlugin?

  init(frame: CGRect, plugin: PanoCapturePlugin?) {
    host = PreviewHostView(frame: frame)
    self.plugin = plugin
    super.init()
  }

  func view() -> UIView { host }

  deinit {
    let host = self.host
    let plugin = self.plugin
    if Thread.isMainThread {
      plugin?.previewHostDisposed(host)
    } else {
      DispatchQueue.main.async { plugin?.previewHostDisposed(host) }
    }
  }
}

/// Black container; a source adds its camera view as a full-size subview.
final class PreviewHostView: UIView {
  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .black
    clipsToBounds = true
  }

  required init?(coder: NSCoder) {
    return nil
  }
}

/// Mode A preview: an `ARSCNView` that renders the camera image of the
/// source's own `ARSession` (aspect fill). It does not change the session
/// delegate or its queue.
@available(iOS 16, *)
func makeArkitPreview(session: ARSession, frame: CGRect) -> UIView {
  let view = ARSCNView(frame: frame)
  view.session = session
  view.scene = SCNScene()
  view.automaticallyUpdatesLighting = false
  view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
  return view
}

/// Mode B preview: a view whose layer is an `AVCaptureVideoPreviewLayer` on
/// the source's `AVCaptureSession`, aspect fill, so it resizes with the
/// host. Only the preview connection turns to portrait; the photo connection
/// stays sensor-native.
final class CaptureVideoPreviewView: UIView {
  override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

  private var previewLayer: AVCaptureVideoPreviewLayer {
    // Safe: `layerClass` makes the backing layer this type.
    layer as! AVCaptureVideoPreviewLayer
  }

  init(session: AVCaptureSession, frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .black
    autoresizingMask = [.flexibleWidth, .flexibleHeight]
    previewLayer.videoGravity = .resizeAspectFill
    previewLayer.session = session
    if let connection = previewLayer.connection {
      if #available(iOS 17, *) {
        if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
      } else if connection.isVideoOrientationSupported {
        connection.videoOrientation = .portrait
      }
    }
  }

  required init?(coder: NSCoder) {
    return nil
  }
}
