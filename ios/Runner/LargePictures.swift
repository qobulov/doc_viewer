import Flutter
import ImageIO
import UniformTypeIdentifiers

/// Makes small copies of pictures that have too many pixels for the memory.
class LargePictures {
  /// They take 160 MB.
  private static let maxPixels = 40_000_000
  private static let maxSide = 4096

  /// One at a time: a folder may have many of them.
  private let queue = DispatchQueue(label: "pictures", qos: .userInitiated)

  init(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "doc_viewer/picture", binaryMessenger: messenger)
      .setMethodCallHandler { [unowned self] call, result in
        guard call.method == "shrink", let path = call.arguments as? String else {
          return result(FlutterMethodNotImplemented)
        }
        queue.async {
          let copy = Self.shrink(URL(fileURLWithPath: path))
          DispatchQueue.main.async { result(copy) }
        }
      }
  }

  /// Nil when the picture can be used as it is.
  static func shrink(_ picture: URL) -> String? {
    guard let source = CGImageSourceCreateWithURL(picture as CFURL, nil),
      let size = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = size[kCGImagePropertyPixelWidth] as? Int,
      let height = size[kCGImagePropertyPixelHeight] as? Int,
      width * height > maxPixels,
      // Flutter reads a JPEG in a smaller size by itself.
      CGImageSourceGetType(source) as String? != UTType.jpeg.identifier
    else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxSide,
      kCGImageSourceShouldCache: false,
    ]
    guard let folder = try? newTemporaryFolder(in: "small_pictures"),
      let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    let copy = folder.appendingPathComponent("small.png") as CFURL
    guard
      let target = CGImageDestinationCreateWithURL(copy, UTType.png.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(target, small, nil)
    return CGImageDestinationFinalize(target) ? (copy as URL).path : nil
  }
}
