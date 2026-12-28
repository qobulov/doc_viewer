import Flutter
import UIKit
import UniformTypeIdentifiers

/// The folder of this app in Files, and folders of other places that the user
/// has picked. iOS remembers the permission in a bookmark. While the app runs,
/// the folders can be read and changed by their paths.
class PickedFolders: NSObject, UIDocumentPickerDelegate {
  private static let key = "folders"

  private var waiting: FlutterResult?
  /// One at a time, so that no bookmark is lost.
  private let queue = DispatchQueue(label: "folders")
  /// Those the app has opened, by their paths. Only used on the queue.
  private var opened: [String: URL] = [:]

  init(_ messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "doc_viewer/folders", binaryMessenger: messenger)
      .setMethodCallHandler { [unowned self] call, result in
        switch call.method {
        case "own": result(Self.own())
        case "saved": work(result) { self.saved() }
        case "add": pick(result)
        case "forget": work(result) { self.forget(call.arguments as? String ?? "") }
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private func work(_ result: @escaping FlutterResult, _ work: @escaping () -> Any?) {
    queue.async {
      let value = work()
      DispatchQueue.main.async { result(value) }
    }
  }

  private static func own() -> [String: String] {
    ["path": FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path]
  }

  private var bookmarks: [Data] {
    get { UserDefaults.standard.array(forKey: Self.key) as? [Data] ?? [] }
    set { UserDefaults.standard.set(newValue, forKey: Self.key) }
  }

  /// Those that are not there now stay remembered: a disk may come back.
  private func saved() -> [[String: String]] {
    var found: [[String: String]] = []
    bookmarks = bookmarks.map { bookmark in
      var isOld = false
      guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isOld),
        open(url)
      else { return bookmark }
      found.append(Self.described(url))
      return isOld ? (try? url.bookmarkData()) ?? bookmark : bookmark
    }
    return found
  }

  private func open(_ url: URL) -> Bool {
    if opened[url.path] == nil, url.startAccessingSecurityScopedResource() {
      opened[url.path] = url
    }
    return opened[url.path] != nil && FileManager.default.fileExists(atPath: url.path)
  }

  /// "iCloud Drive" has another name on the disk.
  private static func described(_ url: URL) -> [String: String] {
    let shown = try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName
    return ["path": url.path, "name": shown ?? url.lastPathComponent]
  }

  private func forget(_ path: String) -> Any? {
    bookmarks.removeAll { Self.path(of: $0) == path }
    opened.removeValue(forKey: path)?.stopAccessingSecurityScopedResource()
    return nil
  }

  private static func path(of bookmark: Data) -> String? {
    var isOld = false
    return try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isOld).path
  }

  private func pick(_ result: @escaping FlutterResult) {
    guard waiting == nil, let screen = topScreen() else { return result(FlutterError.noScreen) }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
    picker.delegate = self
    waiting = result
    screen.present(picker, animated: true)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    guard let result = waiting else { return }
    waiting = nil
    guard let url = urls.first else { return result(nil) }
    work(result) { self.add(url) }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    waiting?(nil)
    waiting = nil
  }

  private func add(_ url: URL) -> Any? {
    guard open(url), let bookmark = try? url.bookmarkData() else {
      return FlutterError(code: "folder", message: "No access to the folder", details: nil)
    }
    bookmarks = bookmarks.filter { Self.path(of: $0) != url.path } + [bookmark]
    return Self.described(url)
  }
}
