import Flutter

/// Lists the files of an archive and unpacks one of them, or all.
class Archives {
  init(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "doc_viewer/archive", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        let arguments = call.arguments as? [String: Any] ?? [:]
        guard let path = arguments["archive"] as? String else {
          return result(FlutterMethodNotImplemented)
        }
        let archive = ArchiveReader(path: path, password: arguments["password"] as? String)
        switch (call.method, arguments["index"], arguments["target"] ?? arguments["folder"]) {
        case ("list", _, _): answer(result) { try Self.list(archive) }
        case ("unpack", let index as Int, let target as String):
          answer(result) { try Self.unpack(index, of: archive, to: URL(fileURLWithPath: target)) }
        case ("unpackAll", _, let folder as String):
          answer(result) {
            try archive.unpackAll(
              into: URL(fileURLWithPath: folder), onlyName: arguments["name"] as? String ?? "")
            return nil
          }
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private static func list(_ archive: ArchiveReader) throws -> Any? {
    var found: [[String: Any]] = []
    try archive.read { entry in
      if entry.isFile || entry.isFolder {
        found.append([
          "index": entry.index, "path": entry.name, "isFolder": entry.isFolder,
          "size": entry.size, "modified": entry.modified, "isLocked": entry.isLocked,
          "isProtected": entry.isProtected,
        ])
      }
      return true
    }
    return found
  }

  private static func unpack(_ index: Int, of archive: ArchiveReader, to file: URL) throws -> Any? {
    var isFound = false
    try archive.read { entry in
      guard entry.index == index else { return true }
      isFound = true
      try entry.write(to: file)
      return false
    }
    if !isFound { throw CocoaError(.fileNoSuchFile) }
    return nil
  }
}
