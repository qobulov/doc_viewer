import Flutter
import UIKit

/// Opens the share sheet with files of the app, or with a text.
class FileSharing {
  init(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "doc_viewer/share", binaryMessenger: messenger)
      .setMethodCallHandler { [unowned self] call, result in
        if let text = call.arguments as? String { return show([text], result) }
        do {
          let files = call.arguments as? [[String: String]] ?? []
          show(
            try files.map {
              try namedCopy(of: $0["path"] ?? "", as: $0["name"] ?? "File", in: "shared")
            }, result)
        } catch {
          result(FlutterError(code: "share", message: error.localizedDescription, details: nil))
        }
      }
  }

  private func show(_ items: [Any], _ result: @escaping FlutterResult) {
    guard let screen = topScreen() else { return result(FlutterError.noScreen) }
    let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
    // An iPad shows it as a bubble, which needs a place to point at.
    if let bubble = sheet.popoverPresentationController {
      let view = screen.view!
      bubble.sourceView = view
      bubble.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
      bubble.permittedArrowDirections = []
    }
    screen.present(sheet, animated: true) { result(nil) }
  }
}
