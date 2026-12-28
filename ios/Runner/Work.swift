import Flutter
import UIKit

/// Does `work` away from the screen and gives its value, or its error, to Dart.
func answer(
  _ result: @escaping FlutterResult, on queue: DispatchQueue = .global(qos: .userInitiated),
  _ work: @escaping () throws -> Any?
) {
  queue.async {
    let outcome = Result(catching: work)
    DispatchQueue.main.async { result(valueForDart(outcome)) }
  }
}

private func valueForDart(_ outcome: Result<Any?, Error>) -> Any? {
  switch outcome {
  case .success(let value): return value
  case .failure(let error):
    return FlutterError(code: codeOf(error), message: error.localizedDescription, details: nil)
  }
}

private func codeOf(_ error: Error) -> String {
  switch error {
  case ArchiveError.password: return "password"
  case ArchiveError.protected: return "protected"
  default: return "failed"
  }
}

extension FlutterError {
  static let noScreen = FlutterError(
    code: "busy", message: "Nothing can be shown now", details: nil)
}

/// Emptied when the app starts: another app may still read a file that was shared.
func newTemporaryFolder(in kind: String) throws -> URL {
  let folder = temporaryFolder(kind).appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

func temporaryFolder(_ kind: String) -> URL {
  let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
  return caches.appendingPathComponent(kind, isDirectory: true)
}

/// The app keeps its copies under numbers; other apps need the name. On this
/// storage a copy shares its content with the original, so it takes no time.
func namedCopy(of path: String, as name: String, in kind: String) throws -> URL {
  let safe = name.replacingOccurrences(of: "/", with: "_")
  let copy = try newTemporaryFolder(in: kind)
    .appendingPathComponent(safe.isEmpty || safe.hasPrefix("..") ? "File" : safe)
  try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: copy)
  return copy
}

/// The screen on top, unless it is on its way out.
func topScreen() -> UIViewController? {
  let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
  let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
  var top = window?.rootViewController
  while let next = top?.presentedViewController { top = next }
  return top?.isBeingDismissed == true ? nil : top
}
