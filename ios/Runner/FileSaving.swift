import Flutter
import UIKit

/// Writes a file of the app to the place the user picks, or over a file they opened.
class FileSaving: NSObject, UIDocumentPickerDelegate {
  private var waiting: FlutterResult?

  init(_ messenger: FlutterBinaryMessenger) {
    super.init()
    FlutterMethodChannel(name: "doc_viewer/save", binaryMessenger: messenger)
      .setMethodCallHandler { [unowned self] in handle($0, $1) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let values = call.arguments as? [String: String] ?? [:]
    let path = values["path"] ?? ""
    let target = URL(string: values["uri"] ?? "")
    switch (call.method, target) {
    case ("saveAs", _): askPlace(path, values["name"] ?? "File", result)
    case ("replace", let target?):
      answer(result) {
        try replaceFile(at: target, with: URL(fileURLWithPath: path))
        return true
      }
    case ("modified", let target?): answer(result) { modified(target) }
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func askPlace(_ path: String, _ name: String, _ result: @escaping FlutterResult) {
    guard waiting == nil, let screen = topScreen() else { return result(FlutterError.noScreen) }
    do {
      let copy = try namedCopy(of: path, as: name, in: "saved")
      let picker = UIDocumentPickerViewController(forExporting: [copy], asCopy: true)
      picker.delegate = self
      waiting = result
      screen.present(picker, animated: true)
    } catch {
      result(FlutterError(code: "save", message: error.localizedDescription, details: nil))
    }
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) { finish(true) }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(false) }

  private func finish(_ isSaved: Bool) {
    waiting?(isSaved)
    waiting = nil
  }
}

/// In milliseconds; nil when the file is not there.
private func modified(_ file: URL) -> Int? {
  let values = try? FileManager.default.attributesOfItem(atPath: file.path)
  return (values?[.modificationDate] as? Date).map { Int($0.timeIntervalSince1970 * 1000) }
}

/// The old file is there until the new one is complete, also when the app is closed.
func replaceFile(at target: URL, with source: URL) throws {
  let files = FileManager.default
  let place = try files.url(
    for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
  defer { try? files.removeItem(at: place) }
  let draft = place.appendingPathComponent(target.lastPathComponent)
  try files.copyItem(at: source, to: draft)
  // Otherwise the document would seem to be as old as the copy in the app.
  try files.setAttributes([.modificationDate: Date()], ofItemAtPath: draft.path)

  var refusal: NSError?
  var outcome: Result<URL?, Error>?
  NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &refusal) {
    place in
    outcome = Result { try files.replaceItemAt(place, withItemAt: draft) }
  }
  if let refusal { throw refusal }
  _ = try outcome?.get()
}
