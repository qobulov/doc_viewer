import Flutter

/// Reads the text of a picture for Dart.
class TextRecognition {
  /// One picture at a time: each needs much memory.
  private let queue = DispatchQueue(label: "text", qos: .userInitiated)
  private var last: PictureReader?

  init(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "doc_viewer/text", binaryMessenger: messenger)
      .setMethodCallHandler { [unowned self] call, result in
        switch call.method {
        case "read": read(call.arguments as? [String: Any] ?? [:], result)
        case "stop":
          last?.stop()
          result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private func read(_ picture: [String: Any], _ result: @escaping FlutterResult) {
    guard let pixels = picture["pixels"] as? FlutterStandardTypedData,
      let width = picture["width"] as? Int, let height = picture["height"] as? Int
    else { return result(FlutterMethodNotImplemented) }
    let reader = PictureReader()
    last = reader
    answer(result, on: queue) {
      let found = try reader.read(pixels.data, width: width, height: height)
      return [
        "texts": found.texts,
        "places": FlutterStandardTypedData(
          int32: found.places.withUnsafeBufferPointer { Data(buffer: $0) }),
        "confidence": found.confidence, "width": width, "height": height, "angle": found.angle,
      ]
    }
  }
}
