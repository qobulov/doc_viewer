import Flutter
import UIKit

/// Copies files from other apps into the cache, because access to the original
/// ends soon. The copies are removed when the app starts.
class IncomingFiles {
  static let shared = IncomingFiles()

  private let folder = "incoming"
  private var channel: FlutterMethodChannel?
  private var waiting: URL?

  var hasFile: Bool { waiting != nil }

  private init() {
    // "unlocked" is left when the app was closed over a protected document.
    for kind in [folder, "unlocked", "shared", "saved"] {
      try? FileManager.default.removeItem(at: temporaryFolder(kind))
    }
  }

  func listen(on messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "doc_viewer/incoming", binaryMessenger: messenger)
    channel?.setMethodCallHandler { [unowned self] call, result in
      switch call.method {
      case "take": take(result)
      // iOS has its own way back, at the top of the screen.
      case "returnToSender": result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  func add(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first?.url, url.isFileURL else { return }
    waiting = url
    channel?.invokeMethod("arrived", arguments: nil)
  }

  private func take(_ result: @escaping FlutterResult) {
    guard let url = waiting else { return result(nil) }
    waiting = nil
    answer(result) { [folder] in
      let isOutside = url.startAccessingSecurityScopedResource()
      defer { if isOutside { url.stopAccessingSecurityScopedResource() } }
      // The name comes from another app, so only its ending is used in the path:
      // iOS plays no film without one.
      let copy = try newTemporaryFolder(in: folder)
        .appendingPathComponent("file").appendingPathExtension(url.pathExtension)
      try coordinatedRead(url) { try FileManager.default.copyItem(at: $0, to: copy) }
      let size = try copy.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
      return ["name": url.lastPathComponent, "path": copy.path, "size": size]
    }
  }
}

/// Waits until a file in the cloud is on the device.
func coordinatedRead(_ url: URL, _ read: (URL) throws -> Void) throws {
  var refusal: NSError?
  var outcome: Result<Void, Error>?
  NSFileCoordinator().coordinate(readingItemAt: url, error: &refusal) { place in
    outcome = Result { try read(place) }
  }
  if let refusal { throw refusal }
  try outcome?.get()
}
