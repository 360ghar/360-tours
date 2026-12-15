import CoreImage
import CoreVideo
import Foundation

/// Writes frames as `<outputDir>/frames/%04d.jpg`, JPEG quality 0.92, with
/// no rotation (EXIF orientation 1): pixels stay in the sensor-native grid
/// that the intrinsics and the pose refer to.
final class FrameWriter {
  static let quality = 0.92

  let framesDir: URL
  private let context = CIContext(options: [.cacheIntermediates: false])
  private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

  init(outputDir: String) throws {
    framesDir = URL(fileURLWithPath: outputDir, isDirectory: true)
      .appendingPathComponent("frames", isDirectory: true)
    try FileManager.default.createDirectory(at: framesDir, withIntermediateDirectories: true)
  }

  func url(for index: Int) -> URL {
    framesDir.appendingPathComponent(String(format: "%04d.jpg", index))
  }

  func write(_ pixelBuffer: CVPixelBuffer, index: Int) throws -> URL {
    try write(CIImage(cvPixelBuffer: pixelBuffer), index: index)
  }

  func write(_ image: CGImage, index: Int) throws -> URL {
    try write(CIImage(cgImage: image), index: index)
  }

  private func write(_ image: CIImage, index: Int) throws -> URL {
    let target = url(for: index)
    let key = CIImageRepresentationOption(
      rawValue: kCGImageDestinationLossyCompressionQuality as String)
    try context.writeJPEGRepresentation(
      of: image, to: target, colorSpace: colorSpace, options: [key: FrameWriter.quality])
    return target
  }
}
