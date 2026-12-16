import CoreImage
import CoreImage.CIFilterBuiltins
import CoreVideo
import Foundation

/// Writes frames as `<outputDir>/frames/%04d.jpg` (JPEG 0.92) and, on
/// request, previews as `<outputDir>/preview/%04d.jpg` (JPEG 0.85). Both have
/// no rotation (EXIF orientation 1): pixels stay in the sensor-native grid
/// that the intrinsics and the pose refer to.
final class FrameWriter {
  static let quality = 0.92
  static let previewQuality = 0.85

  /// Paths and pixel size of one written frame.
  struct Written {
    let url: URL
    let preview: (url: URL, width: Int, height: Int)?
  }

  let framesDir: URL
  let previewDir: URL
  private let context = CIContext(options: [.cacheIntermediates: false])
  private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

  init(outputDir: String) throws {
    let root = URL(fileURLWithPath: outputDir, isDirectory: true)
    framesDir = root.appendingPathComponent("frames", isDirectory: true)
    previewDir = root.appendingPathComponent("preview", isDirectory: true)
    try FileManager.default.createDirectory(at: framesDir, withIntermediateDirectories: true)
  }

  func url(for index: Int) -> URL {
    framesDir.appendingPathComponent(String(format: "%04d.jpg", index))
  }

  func previewURL(for index: Int) -> URL {
    previewDir.appendingPathComponent(String(format: "%04d.jpg", index))
  }

  /// Writes the frame, then the preview when `previewLongSide` > 0. Dart
  /// reads only previews, so a frame without its preview is no use: when the
  /// preview write fails, the frame file is deleted and the error is thrown.
  func write(_ image: CIImage, index: Int, previewLongSide: Int) throws -> Written {
    let frame = url(for: index)
    try writeJPEG(image, to: frame, quality: FrameWriter.quality)
    guard previewLongSide > 0 else { return Written(url: frame, preview: nil) }
    do {
      let preview = try writePreview(image, index: index, longSide: previewLongSide)
      return Written(url: frame, preview: preview)
    } catch {
      try? FileManager.default.removeItem(at: frame)
      throw error
    }
  }

  /// Lanczos downscale to `longSide` on the long side (never an upscale).
  /// The returned width and height are the pixel size of the file.
  func writePreview(_ image: CIImage, index: Int, longSide: Int) throws -> (
    url: URL, width: Int, height: Int
  ) {
    let extent = image.extent
    let srcW = extent.width
    let srcH = extent.height
    guard srcW.isFinite, srcH.isFinite, srcW >= 1, srcH >= 1, longSide > 0 else {
      throw FrameWriterError.emptyImage
    }
    let scale = min(1, CGFloat(longSide) / max(srcW, srcH))
    let width = max(1, Int((srcW * scale).rounded()))
    let height = max(1, Int((srcH * scale).rounded()))
    var output = image.transformed(
      by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
    if width != Int(srcW.rounded()) || height != Int(srcH.rounded()) {
      // Clamp first, so the kernel does not blend clear pixels into the
      // border; Lanczos scales the height by `scale` and the width by
      // `scale * aspectRatio`.
      let sy = CGFloat(height) / srcH
      let sx = CGFloat(width) / srcW
      let filter = CIFilter.lanczosScaleTransform()
      filter.inputImage = output.clampedToExtent()
      filter.scale = Float(sy)
      filter.aspectRatio = Float(sx / sy)
      guard let scaled = filter.outputImage else { throw FrameWriterError.scaleFailed }
      output = scaled
    }
    output = output.cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
    // Created on the first preview only, so a session without previews (the
    // Capture lab) has no empty folder.
    try FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let target = previewURL(for: index)
    try writeJPEG(output, to: target, quality: FrameWriter.previewQuality)
    return (target, width, height)
  }

  private func writeJPEG(_ image: CIImage, to target: URL, quality: Double) throws {
    let key = CIImageRepresentationOption(
      rawValue: kCGImageDestinationLossyCompressionQuality as String)
    try context.writeJPEGRepresentation(
      of: image, to: target, colorSpace: colorSpace, options: [key: quality])
  }
}

enum FrameWriterError: Error {
  case emptyImage
  case scaleFailed
}
